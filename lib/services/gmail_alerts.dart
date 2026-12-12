import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'auth_service.dart';
import 'sms_parser.dart';

typedef BankDebit =
    ({String id, DateTime date, double amount, String category, String bank});
const bankDomains = [
  'bank.in',
  'hdfcbank.net',
  'hdfcbank.com',
  'icicibank.com',
  'sbi.co.in',
  'axisbank.com',
  'kotak.com',
];

String _body(Map part) {
  final type = part['mimeType'];
  if ((part['filename'] ?? '') != '') return '';
  if (type == 'text/plain' || type == 'text/html') {
    final encoded = part['body']?['data'] as String?;
    if (encoded == null) return '';
    final text = utf8.decode(
      base64Url.decode(base64Url.normalize(encoded)),
      allowMalformed: true,
    );
    return text
        .replaceAll(RegExp('<[^>]*>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&#8377;', '₹');
  }
  for (final child in (part['parts'] as List? ?? []).whereType<Map>()) {
    final text = _body(child);
    if (text.trim().isNotEmpty) return text;
  }
  return '';
}

BankDebit? parseBankAlert(Map message) {
  final payload = message['payload'] as Map;
  final headers = (payload['headers'] as List).whereType<Map>();
  String header(String name) =>
      headers
          .where((h) => h['name'].toString().toLowerCase() == name)
          .map((h) => h['value'].toString().toLowerCase())
          .firstOrNull ??
      '';
  final auth = header('authentication-results');
  final domain = RegExp(
    r'@([a-z0-9.-]+)>?\s*$',
  ).firstMatch(header('from'))?.group(1);
  if (domain == null ||
      !RegExp(
        r'^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)+$',
      ).hasMatch(domain) ||
      !bankDomains.any(
        (bank) =>
            (bank != 'bank.in' && domain == bank) || domain.endsWith('.$bank'),
      )) {
    return null;
  }
  if (!auth.startsWith('mx.google.com;') ||
      !RegExp(
        r'\bdmarc=pass\b[^;]*header\.from=([a-z0-9.-]+)',
      ).allMatches(auth).any((m) => m[1] == domain)) {
    return null;
  }
  final body = _body(
    payload,
  ).replaceAll(RegExp(r'\s+'), ' ').replaceAll('₹', 'INR ');
  final subject = header('subject');
  if (RegExp(
    r'\b(otp|pending|failed|declined|unsuccessful|refund|reversed|reversal|scheduled|request|mandate)\b|will be debited',
    caseSensitive: false,
  ).hasMatch('$subject $body')) {
    return null;
  }
  if (!RegExp(
    r'\b(debited|spent|paid|sent)\b',
    caseSensitive: false,
  ).hasMatch(body)) {
    return null;
  }
  final parsed = SmsParser.parse(body);
  if (parsed == null ||
      !parsed.isExpense ||
      !parsed.amount.isFinite ||
      parsed.amount <= 0) {
    return null;
  }
  return (
    id: message['id'] as String,
    date: DateTime.fromMillisecondsSinceEpoch(
      int.parse(message['internalDate']),
    ),
    amount: parsed.amount,
    category: parsed.category,
    bank: domain,
  );
}

class GmailAlerts extends ChangeNotifier {
  static final instance = GmailAlerts();
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static const channel = MethodChannel('expencircle/gmail');
  String? get user => AuthService.instance.currentUser?.id;
  String? _owner;
  bool busy = false;
  bool _enabled = false;
  bool get enabled => _enabled && user == _owner;
  String? error;
  List<BankDebit> _items = [];
  List<BankDebit> get items => enabled ? _items : [];
  DateTime? lastCheck;

  // The old "offered" flag also covered dismissals and failed sign-ins.
  static Future<bool> shouldOffer(String owner) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('gmail.enabled.$owner') != true &&
        prefs.getBool('gmail.declined.$owner') != true;
  }

  static Future<void> recordChoice(String owner, bool? choice) async {
    if (choice == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('gmail.declined.$owner', !choice);
  }

  Future<void> stop({bool declined = false}) async {
    final owner = _owner;
    _owner = null;
    _enabled = false;
    _items = [];
    error = null;
    lastCheck = null;
    notifyListeners();
    if (owner != null) {
      if (declined) await recordChoice(owner, false);
      await (await SharedPreferences.getInstance()).remove(
        'gmail.enabled.$owner',
      );
    }
  }

  Future<void> dismiss(BankDebit debit) async {
    final owner = _owner;
    if (!enabled || owner == null) return;
    final prefs = await SharedPreferences.getInstance();
    final key = 'gmail.seen.$owner';
    final ids = prefs.getStringList(key) ?? [];
    ids.add(debit.id);
    await prefs.setStringList(
      key,
      ids.length > 2000 ? ids.sublist(ids.length - 2000) : ids,
    );
    if (owner == _owner) {
      _items.removeWhere((e) => e.id == debit.id);
      notifyListeners();
    }
  }

  Future<void> check({bool connect = false, bool force = false}) async {
    if (!supported || busy) return;
    final owner = user;
    final email = AuthService.instance.currentUser?.email;
    if (owner == null || email == null) return;
    if (_owner != owner) {
      _owner = owner;
      _items = [];
      lastCheck = null;
      _enabled = false;
    }
    if (!force &&
        !connect &&
        lastCheck != null &&
        DateTime.now().difference(lastCheck!) < const Duration(minutes: 5)) {
      return;
    }
    busy = true;
    error = null;
    final client = http.Client();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (owner != user || owner != _owner) return;
      final key = 'gmail.enabled.$owner';
      _enabled = prefs.getBool(key) ?? false;
      if (!connect && !enabled) return;
      notifyListeners();
      final token = await channel.invokeMethod<String>('authorize', {
        'email': email,
        'interactive': connect,
      });
      if (owner != user || owner != _owner) return;
      if (token == null) {
        error =
            'Connect Gmail using the Google account matching your ExpenCircle email.';
        return;
      }
      Future<Map> get(String path, Map<String, String> query) async {
        final response = await client
            .get(
              Uri.https(
                'gmail.googleapis.com',
                '/gmail/v1/users/me/$path',
                query,
              ),
              headers: {'Authorization': 'Bearer $token'},
            )
            .timeout(const Duration(seconds: 15));
        if (response.statusCode != 200) throw StateError('Gmail unavailable');
        return jsonDecode(utf8.decode(response.bodyBytes)) as Map;
      }

      if (connect) {
        await prefs.setBool(key, true);
        _enabled = true;
      }
      final seen = (prefs.getStringList('gmail.seen.$owner') ?? []).toSet();
      final senders = bankDomains.map((domain) => 'from:$domain').join(' ');
      final result = await get('messages', {
        'q':
            'newer_than:7d {$senders} {debited spent paid sent transaction UPI}',
        'maxResults': '50',
      });
      final found = <BankDebit>[];
      for (final row in result['messages'] as List? ?? []) {
        if (owner != user || owner != _owner) return;
        final id = row['id'];
        if (seen.contains(id)) continue;
        final existing = _items.where((e) => e.id == id).firstOrNull;
        if (existing != null) {
          found.add(existing);
          continue;
        }
        final message = await get('messages/$id', {'format': 'full'});
        final debit = parseBankAlert(message);
        if (debit != null) found.add(debit);
      }
      if (owner == user && owner == _owner) {
        _items = found;
        lastCheck = DateTime.now();
      }
    } catch (_) {
      if (owner == user && owner == _owner) {
        error =
            'Could not check Gmail. Check your connection or reconnect Gmail.';
      }
    } finally {
      client.close();
      busy = false;
      notifyListeners();
    }
  }
}
