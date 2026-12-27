import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../core/config/app_config.dart';

String mailboxAddress(String email) => email.trim().toLowerCase();

class GmailMailbox {
  GmailMailbox(
    this.email,
    this.scope, {
    this.paused = false,
    this.lastSync,
    this.historyStart,
  });
  final DateTime? historyStart;
  final _sms = <String, int>{};
  final _logs = <String, int>{};
  int pending = 0;

  // Store only opaque transaction keys and detection times for repeat scans.
  void record(String key, {required bool sms}) {
    final digest = sha256.convert(utf8.encode(key)).toString();
    if (_sms.containsKey(digest) || _logs.containsKey(digest)) return;
    (sms ? _sms : _logs)[digest] = DateTime.now().millisecondsSinceEpoch;
  }

  void prune() {
    final cutoff =
        DateTime.now().subtract(const Duration(days: 7)).millisecondsSinceEpoch;
    for (final entries in [_sms, _logs]) {
      entries.removeWhere((_, time) => time < cutoff);
    }
  }

  int get smsCount => _sms.length;
  int get loggedCount => _logs.length;

  final String email, scope;
  bool paused;
  DateTime? lastSync;
  String? issue;
  static String key(String owner, String email) =>
      '$owner.${sha256.convert(utf8.encode(mailboxAddress(email)))}';

  static List<GmailMailbox> read(
    SharedPreferences prefs,
    String owner,
    String primary,
  ) {
    final rows = prefs.getStringList('gmail.accounts.$owner');
    if (rows == null) {
      // The original mailbox keeps its seen IDs and import cutoff.
      return prefs.getBool('gmail.enabled.$owner') == true
          ? [GmailMailbox(mailboxAddress(primary), owner)]
          : [];
    }
    return rows.map((entry) {
      final row = jsonDecode(entry) as Map;
      final email = mailboxAddress(row['email']);
      return GmailMailbox(
          email,
          row['legacy'] == true ? owner : key(owner, email),
          historyStart: DateTime.tryParse(row['start'] ?? ''),
          paused: row['paused'] == true,
          lastSync: DateTime.tryParse(row['last'] ?? ''),
        )
        .._sms.addAll(Map<String, int>.from(row['sms'] ?? {}))
        .._logs.addAll(Map<String, int>.from(row['logs'] ?? {}))
        ..pending = row['pending'] ?? 0
        ..prune();
    }).toList();
  }

  static Future<void> write(
    SharedPreferences prefs,
    String owner,
    List<GmailMailbox> accounts,
  ) async {
    await prefs.setStringList('gmail.accounts.$owner', [
      for (final item in accounts)
        jsonEncode({
          'email': item.email,
          'start': item.historyStart?.toIso8601String(),
          'sms': item._sms,
          'logs': item._logs,
          'pending': item.pending,
          'legacy': item.scope == owner,
          'paused': item.paused,
          'last': item.lastSync?.toIso8601String(),
        }),
    ]);
    await prefs.setBool('gmail.enabled.$owner', accounts.isNotEmpty);
  }
}

/// iOS mailbox grants use a separate browser session and Keychain item.
/// This never changes the GoogleSignIn SDK's current user or Supabase.
class MailboxOAuth {
  static const channel = MethodChannel('expencircle/mailbox');
  static const clientId = AppConfig.googleIosClientId;
  static String get scheme => clientId.split('.').reversed.join('.');
  static String get redirect => '$scheme:/oauthredirect';
  static String encode(List<int> bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');
  static String nonce() {
    final random = Random.secure();
    return encode(List.generate(32, (_) => random.nextInt(256)));
  }

  static Future<void> forget(String scope) =>
      channel.invokeMethod<void>('delete', {'key': scope});

  static Future<String?> token(
    http.Client client,
    GmailMailbox box,
    bool interactive,
    bool Function() active,
  ) async {
    final params = {'client_id': clientId};
    if (interactive) {
      final state = nonce(), verifier = nonce();
      final url = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
        ...params,
        'response_type': 'code',
        'redirect_uri': redirect,
        'scope': 'https://www.googleapis.com/auth/gmail.readonly',
        'login_hint': box.email,
        'prompt': 'select_account consent',
        'state': state,
        'code_challenge_method': 'S256',
        'code_challenge': encode(sha256.convert(ascii.encode(verifier)).bytes),
      });
      final result = await channel.invokeMethod<String>('authorize', {
        'url': url.toString(),
        'scheme': scheme,
      });
      if (!active() || result == null) return null;
      final uri = Uri.parse(result);
      final code = uri.queryParameters['code'];
      if (uri.scheme != scheme ||
          uri.path != '/oauthredirect' ||
          uri.queryParameters['state'] != state ||
          code == null) {
        return null;
      }
      params.addAll({
        'grant_type': 'authorization_code',
        'code': code,
        'redirect_uri': redirect,
        'code_verifier': verifier,
      });
    } else {
      final saved = await channel.invokeMethod<String>('read', {
        'key': box.scope,
      });
      if (saved == null || !active()) return null;
      params.addAll({'grant_type': 'refresh_token', 'refresh_token': saved});
    }
    final response = await client
        .post(Uri.https('oauth2.googleapis.com', '/token'), body: params)
        .timeout(const Duration(seconds: 15));
    if (!active() || response.statusCode != 200) return null;
    final data = jsonDecode(response.body) as Map;
    final token = data['access_token'] as String?;
    if (token == null ||
        !await matches(client, token, box.email) ||
        !active()) {
      return null;
    }
    final refresh = data['refresh_token'];
    if (interactive && refresh == null) return null;
    if (refresh != null) {
      await channel.invokeMethod<void>('write', {
        'key': box.scope,
        'value': refresh,
      });
      if (!active()) {
        await forget(box.scope);
        return null;
      }
    }
    return token;
  }

  static Future<http.Response> profile(http.Client client, String token) =>
      client
          .get(
            Uri.https('gmail.googleapis.com', '/gmail/v1/users/me/profile', {
              'fields': 'emailAddress',
            }),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(const Duration(seconds: 15));
  static Future<bool> matches(
    http.Client client,
    String token,
    String email,
  ) async {
    final response = await profile(client, token);
    return response.statusCode == 200 &&
        mailboxAddress(jsonDecode(response.body)['emailAddress']) ==
            mailboxAddress(email);
  }
}
