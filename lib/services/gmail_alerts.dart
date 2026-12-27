import 'package:expense_tracker/services/usage_metrics.dart';
import 'bank_alert_index.dart';
import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/config/app_config.dart';
import '../models/expense.dart';
import '../providers/expense_provider.dart';
import 'auth_service.dart';
import 'database_service.dart';
import 'family_finance.dart';
import 'sms_parser.dart';
import 'gmail_mailbox.dart';

typedef BankDebit =
    ({
      String id,
      DateTime date,
      double amount,
      String category,
      String bank,
      String paymentMethod,
      String payee,
      String? referenceDigest,
    });
const bankDomains = [
  'bank.in',
  'hdfcbank.net',
  'hdfcbank.com',
  'icicibank.com',
  'sbi.co.in',
  'sbicard.com',
  'axisbank.com',
  'kotak.com',
  'indusind.com',
  'yesbank.in',
];

Iterable<String> _bodies(Map part) sync* {
  final type = part['mimeType'];
  if ((part['filename'] ?? '') != '') return;
  if (type == 'text/plain' || type == 'text/html') {
    final encoded = part['body']?['data'] as String?;
    if (encoded == null) return;
    final text = utf8.decode(
      base64Url.decode(base64Url.normalize(encoded)),
      allowMalformed: true,
    );
    yield text
        .replaceAll(
          RegExp(
            r'<(style|script)\b[^>]*>.*?</\1\s*>',
            caseSensitive: false,
            dotAll: true,
          ),
          ' ',
        )
        .replaceAll(RegExp('<[^>]*>'), ' ')
        .replaceAll(RegExp(r'&(?:nbsp|#160|#xa0);', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'&#(?:8377|x20b9);', caseSensitive: false), '₹')
        .replaceAll('&amp;', '&');
    return;
  }
  if (type is! String || !type.startsWith('multipart/')) return;
  for (final child in (part['parts'] as List? ?? []).whereType<Map>()) {
    yield* _bodies(child);
  }
}

const _debitWords = 'debited spent paid sent charged';
final _debitVerb = RegExp(
  r'\b(' + _debitWords.replaceAll(' ', '|') + r')\b',
  caseSensitive: false,
);

BankDebit? parseBankAlert(Map message) {
  try {
    return _parseBankAlert(message);
  } on FormatException {
    // A malformed body or date must not interrupt the rest of the mailbox.
    return null;
  }
}

BankDebit? _parseBankAlert(Map message) {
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
  final subject = header('subject');
  BankDebit? result;
  for (final part in _bodies(payload).toSet()) {
    final body = _withoutSafetyTip(
      part.replaceAll(RegExp(r'\s+'), ' ').replaceAll('₹', 'INR '),
    );
    if (_blockedAlert.hasMatch('$subject $body')) return null;
    if (!_debitVerb.hasMatch(body)) continue;
    final candidate = _readDebit(message, domain, body);
    if (candidate == null) continue;
    if (result != null &&
        (result.amount != candidate.amount ||
            (result.referenceDigest != null &&
                candidate.referenceDigest != null &&
                result.referenceDigest != candidate.referenceDigest))) {
      return null;
    }
    if (result == null || candidate.referenceDigest != null) result = candidate;
  }
  return result;
}

String _withoutSafetyTip(String body) {
  // Remove only the known warning sentence. Keep all other text for
  // OTP, failure and reversal checks, including anything after the tip.
  if (RegExp(
    r'\bspent on your SBI Credit Card ending \d{4}\b',
    caseSensitive: false,
  ).hasMatch(body)) {
    body = body.replaceFirst(
      RegExp(
        r'Safe Banking Tip:\s*Never share your Card Number, CVV, PIN, OTP, '
        r'Internet Banking User ID, Password or URN with anyone, '
        r'even if the caller claims to be a bank employee\.',
        caseSensitive: false,
      ),
      ' ',
    );
  }
  return body;
}

final _blockedAlert = RegExp(
  r'\b(otp|pending|failed|declined|unsuccessful|refund|refunded|reversed|reversal|scheduled|request|mandate|credited|cancelled|rejected)\b'
  r'|(?:will be|not|never)\s+(?:be\s+)?(?:debited|spent|paid|sent|withdrawn|charged)\b'
  r'|one.time password|verification code|\b(?:may|would|could|to)\s+be\s+charged\b'
  r'|\b(?:cash withdrawal|withdrawn)\b',
  caseSensitive: false,
);

BankDebit? _readDebit(Map message, String domain, String body) {
  // A single ledger row cannot safely represent a multi-payment digest.
  if (RegExp(
        r'(?:rs\.?|inr)\s*[\d,.]+\s*(?:(?:is|was|has been)\s+)?(?:debited|spent|paid|sent|withdrawn|charged)\b',
        caseSensitive: false,
      ).allMatches(body).length >
      1) {
    return null;
  }
  final recipient =
      RegExp(
        r'\bVPA\s+\S+\s*\(([^()]{1,100})\)\s+on\b',
        caseSensitive: false,
      ).firstMatch(body)?.group(1)?.trim();
  // Require an explicit currency amount for the additional card wording.
  if (RegExp(r'\bcharged\b', caseSensitive: false).hasMatch(body) &&
      !RegExp(
        r'(?:rs\.?|inr)\s*[\d,.]+\s+(?:(?:was|has been)\s+)?charged\b|\bcharged\s+(?:rs\.?|inr)\s*\d',
        caseSensitive: false,
      ).hasMatch(body) &&
      !RegExp(
        r'\b(?:debited|spent|paid|sent)\b',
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
  final ref = RegExp(
    r'\b(?:utr|rrn|ref(?:erence)?|upi)[\s.:/#-]*(?:no|number|id)?[\s.:/#-]*([0-9]{12})\b',
    caseSensitive: false,
  ).firstMatch(body)?.group(1);
  return (
    referenceDigest:
        ref == null ? null : sha256.convert(utf8.encode(ref)).toString(),
    id: message['id'] as String,
    date: DateTime.fromMillisecondsSinceEpoch(
      int.parse(message['internalDate']),
    ),
    amount: parsed.amount,
    category: parsed.category,
    bank: domain,
    paymentMethod: recipient != null ? 'UPI' : parsed.paymentMethod,
    payee: recipient?.isNotEmpty == true ? recipient! : parsed.payee,
  );
}

// Incremental authorization: normal app sign-in never requests mailbox access.
Future<String?> authorizeIosGmail(
  GoogleSignIn google,
  String email, {
  required bool interactive,
}) async {
  bool matches(GoogleSignInAccount? account) =>
      account != null &&
      account.email.trim().toLowerCase() == email.trim().toLowerCase();
  var account = await google.signInSilently(reAuthenticate: true);
  if (!matches(account) && interactive) {
    account = await google.signIn();
  }
  if (account == null || !matches(account)) return null;
  if (interactive &&
      !await google.requestScopes(const [
        'https://www.googleapis.com/auth/gmail.readonly',
      ])) {
    return null;
  }
  // On resume the SDK refreshes tokens without displaying a consent screen.
  final token = (await account.authentication).accessToken;
  return token == null || token.isEmpty ? null : token;
}

class GmailAccessRequired implements Exception {
  GmailAccessRequired([
    this.message =
        'Check the Google account and reconnect to allow read-only access.',
  ]);
  final String message;
}

// One recovery attempt per check, shared by list and message requests.
class GmailSession {
  GmailSession(this._token, this.clear, this.authorize, this.active);
  String _token;
  final Future<void> Function(String) clear;
  final Future<String?> Function() authorize;
  final bool Function() active;
  bool _retried = false;

  // Check the identity before reading mail, including after a token refresh.
  Future<String> verifiedToken(http.Client client, String email) async {
    final response = await request(
      (token) => MailboxOAuth.profile(client, token),
    );
    if (!active()) throw GmailAccessRequired();
    if (response.statusCode != 200) {
      throw GmailAccessRequired(
        'Gmail could not verify the mailbox (HTTP ${response.statusCode}). Try again later.',
      );
    }
    final address = jsonDecode(response.body)['emailAddress'];
    if (address is! String ||
        mailboxAddress(address) != mailboxAddress(email)) {
      throw GmailAccessRequired(
        'Google returned a different mailbox. Choose the intended account again.',
      );
    }
    return _token;
  }

  Future<http.Response> request(
    Future<http.Response> Function(String) send,
  ) async {
    while (active()) {
      final response = await send(_token);
      final denied =
          response.statusCode == 401 ||
          (response.statusCode == 403 &&
              RegExp(
                r'"reason"\s*:\s*"(insufficientPermissions|ACCESS_TOKEN_SCOPE_INSUFFICIENT)"',
              ).hasMatch(response.body));
      if (!denied) return response;
      if (!active()) break;
      await clear(_token);
      if (_retried || !active()) break;
      _retried = true;
      final fresh = await authorize();
      if (fresh == null || fresh.isEmpty) break;
      _token = fresh;
    }
    throw GmailAccessRequired();
  }
}

class GmailAlerts extends ChangeNotifier {
  static final instance = GmailAlerts();
  GmailAlerts() {
    _initAuthListener();
  }
  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);
  static const channel = MethodChannel('expencircle/gmail');
  static const _pushChannel = MethodChannel(
    'com.manav.expense/push_notifications',
  );
  static const Duration _resumeThrottle = Duration(seconds: 30);
  static const Duration _notificationWindow = Duration(minutes: 30);
  static const Duration _duplicateWindow = Duration(minutes: 15);

  String? get user => AuthService.instance.currentUser?.id;
  String? get loginEmail => AuthService.instance.currentUser?.email;
  http.Client openClient() => http.Client();
  String? _owner;
  bool busy = false;
  bool _enabled = false;
  bool get enabled => _enabled && user == _owner;
  String? error;
  List<GmailMailbox> _boxes = [];
  List<GmailMailbox> get accounts => enabled ? List.unmodifiable(_boxes) : [];
  final _smsReview = <BankDebit>[];
  final _reviews = <String, List<BankDebit>>{};
  List<BankDebit> get items {
    final refs = <String>{};
    if (!enabled) return [];
    return [
      ..._smsReview,
      for (final box in accounts)
        for (final entry in _reviews[box.scope] ?? const <BankDebit>[])
          if (entry.referenceDigest == null ||
              refs.add(
                '${entry.referenceDigest}:${(entry.amount * 100).round()}',
              ))
            entry,
    ];
  }

  GmailMailbox? source(BankDebit debit) =>
      accounts
          .where(
            (b) => _reviews[b.scope]?.any((d) => identical(d, debit)) == true,
          )
          .firstOrNull;
  bool _loaded = false;
  int _generation = 0;
  bool _again = false;
  Completer<void>? _currentScan;

  Set<String> _logged = {};
  List<Expense> recentEntries(Iterable<Expense> expenses) =>
      enabled ? matchAutoLogs(user!, _logged, expenses) : [];

  static List<Expense> matchAutoLogs(
    String owner,
    Set<String> keys,
    Iterable<Expense> expenses,
  ) =>
      expenses
          .where(
            (e) =>
                (e.userId == null || e.userId == owner) &&
                keys.contains(e.createdAt.toString()),
          )
          .toList();
  DateTime? lastCheck;
  ExpenseProvider? _ledgerProvider;
  Future<void> Function()? _onLogged;
  StreamSubscription<AuthState>? _authSub;

  void _initAuthListener() {
    try {
      _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
        if ((data.event == AuthChangeEvent.signedIn ||
                data.event == AuthChangeEvent.initialSession) &&
            data.session?.user != null) {
          unawaited(check());
        }
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  void bindLedger(
    ExpenseProvider? provider, {
    Future<void> Function()? onLogged,
  }) {
    _ledgerProvider = provider;
    _onLogged = onLogged;
  }

  // The old "offered" flag also covered dismissals and failed sign-ins.
  static Future<bool> shouldOffer(String owner) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('gmail.enabled.$owner') != true &&
        prefs.getBool('gmail.declined.$owner') != true;
  }

  static Future<bool> shouldOfferSms(String owner) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('gmail.declined.$owner') == true &&
        prefs.getBool('gmail.enabled.$owner') != true &&
        prefs.getBool('sms.offered.$owner') != true;
  }

  static Future<void> recordChoice(String owner, bool? choice) async {
    if (choice == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('gmail.declined.$owner', !choice);
  }

  Future<void> stop({bool declined = false}) async {
    final owner = _owner;
    final previous = _boxes;
    _generation++;
    _owner = null;
    _boxes = [];
    _loaded = false;
    _logged = {};
    _enabled = false;
    _reviews.clear();
    _smsReview.clear();
    error = null;
    lastCheck = null;
    notifyListeners();
    if (owner == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (declined) await recordChoice(owner, false);
    await GmailMailbox.write(prefs, owner, []);
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      for (final box in previous) {
        await MailboxOAuth.forget(box.scope);
      }
    }
  }

  Future<void> manage(GmailMailbox box, {bool remove = false}) async {
    final owner = user;
    if (owner == null || busy || !accounts.contains(box)) return;
    busy = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (owner != user || owner != _owner) return;
      if (remove) {
        if (defaultTargetPlatform == TargetPlatform.iOS) {
          await MailboxOAuth.forget(box.scope);
        }
        if (owner != user || owner != _owner) return;
        _boxes.remove(box);
        _reviews.remove(box.scope);
      } else {
        box.paused = !box.paused;
      }
      _enabled = _boxes.isNotEmpty;
      await GmailMailbox.write(prefs, owner, _boxes);
      if (!_enabled) await recordChoice(owner, false);
    } catch (_) {
      if (owner == user) error = 'Could not update this mailbox. Try again.';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  static String transactionKey(BankDebit debit) =>
      debit.referenceDigest == null
          ? 'message:${debit.id}'
          : '${(debit.amount * 100).round()}:${debit.referenceDigest}';

  Future<void> dismiss(BankDebit debit, {bool logged = false}) async {
    final owner = _owner;
    if (!enabled || owner == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (_smsReview.remove(debit)) {
      await prefs.remove(debit.id);
      notifyListeners();
      return;
    }
    for (final box in accounts) {
      if (user != owner || owner != _owner) return;
      final queue = _reviews[box.scope];
      if (queue == null) continue;
      final matches =
          queue
              .where(
                (e) =>
                    identical(e, debit) ||
                    (debit.referenceDigest != null &&
                        debit.referenceDigest == e.referenceDigest &&
                        (e.amount * 100).round() ==
                            (debit.amount * 100).round()),
              )
              .toList();
      if (matches.isEmpty) continue;
      if (logged && matches.any((e) => identical(e, debit))) {
        box.record(transactionKey(debit), sms: false);
      }
      final key = 'gmail.seen.${box.scope}';
      final ids = [...?prefs.getStringList(key), ...matches.map((e) => e.id)];
      await prefs.setStringList(
        key,
        ids.length > 2000 ? ids.sublist(ids.length - 2000) : ids,
      );
      _reviews[box.scope] = queue.where((e) => !matches.contains(e)).toList();
      box.pending = _reviews[box.scope]!.map(transactionKey).toSet().length;
    }
    if (user == owner && _owner == owner) {
      await GmailMailbox.write(prefs, owner, _boxes);
    }
    notifyListeners();
  }

  Future<void> check({
    int initialDays = 7,
    bool connect = false,
    bool force = false,
    String? address,
  }) async {
    if (!supported) return;
    final owner = user;
    final primary = loginEmail;
    if (owner == null || primary == null) return;
    if (busy) {
      if (_owner != owner) _again = true;
      // Returning from the system picker can also trigger a resume scan.
      final scan = _currentScan;
      if (connect && scan != null) {
        await scan.future;
        if (owner == user && !busy) {
          await check(
            connect: true,
            address: address,
            initialDays: initialDays,
          );
        }
      }
      return;
    }
    if (_owner != owner) {
      _generation++;
      _owner = owner;
      _boxes = [];
      _loaded = false;
      _logged = {};
      _reviews.clear();
      _smsReview.clear();
      lastCheck = null;
      _enabled = false;
    }
    if (!force &&
        !connect &&
        lastCheck != null &&
        DateTime.now().difference(lastCheck!) < _resumeThrottle) {
      return;
    }
    final scan = Completer<void>();
    _currentScan = scan;
    final generation = _generation;
    bool active() =>
        owner == user && owner == _owner && generation == _generation;
    busy = true;
    error = null;
    notifyListeners();
    final client = openClient();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!active()) return;
      if (!_loaded) {
        _boxes = GmailMailbox.read(prefs, owner, primary);
        _loaded = true;
        _enabled = _boxes.isNotEmpty;
        _logged = (prefs.getStringList('gmail.logged.$owner') ?? []).toSet();
        if (_enabled) await GmailMailbox.write(prefs, owner, _boxes);
      }
      if (!active()) return;
      if (_enabled && defaultTargetPlatform == TargetPlatform.android) {
        await prefs.reload();
        if (!active()) return;
        _smsReview.clear();
        for (final key in prefs.getKeys().where(
          (key) => key.startsWith('sms.review.$owner.'),
        )) {
          final at = int.tryParse(key.split('.').last);
          final data = prefs.getString(key)?.split(':');
          if (at == null || data == null || data.length != 2) continue;
          final date = DateTime.fromMillisecondsSinceEpoch(at);
          if (DateTime.now().difference(date).inDays >= 8) {
            await prefs.remove(key);
            continue;
          }
          final paise = int.tryParse(data.first);
          if (paise == null || !active()) continue;
          _smsReview.add((
            id: key,
            date: date,
            amount: paise / 100,
            bank: 'Bank SMS',
            category: 'Other',
            paymentMethod: 'UPI',
            payee: '',
            referenceDigest: data.last.isEmpty ? null : data.last,
          ));
        }
      }
      final requested =
          address == null && !connect
              ? null
              : mailboxAddress(address ?? primary);
      final targets =
          _boxes
              .where(
                (box) =>
                    requested == null ? !box.paused : box.email == requested,
              )
              .toList();
      if (connect && targets.isEmpty && requested != null) {
        final legacy =
            requested == mailboxAddress(primary) &&
            !_boxes.any((b) => b.scope == owner);
        targets.add(
          GmailMailbox(
            requested,
            legacy ? owner : GmailMailbox.key(owner, requested),
            historyStart: DateTime.now().subtract(
              Duration(days: initialDays.clamp(1, 7)),
            ),
          ),
        );
      }
      if (!connect && requested == null) lastCheck = DateTime.now();
      for (final box in targets) {
        if (!active()) return;
        box.issue = null;
        try {
          await _scan(box, owner, connect, client, prefs, active);
        } on GmailAccessRequired catch (e) {
          box.issue = e.message;
        } on PlatformException catch (e) {
          box.issue =
              e.code == 'gmail_authorization' && e.details is int
                  ? 'Google authorization failed (code ${e.details}). Try again.'
                  : 'Google Play services could not complete Gmail access. Try again.';
        } catch (_) {
          box.issue = 'Sync failed. Check your connection and try again.';
        }
        if (!active()) return;
        if (connect) {
          UsageMetrics.record(
            box.issue == null && _boxes.contains(box)
                ? UsageEvent.gmailConnected
                : UsageEvent.gmailConnectionFailed,
          );
        }
        if (!_boxes.contains(box)) error = box.issue;
        await GmailMailbox.write(prefs, owner, _boxes);
        notifyListeners();
      }
    } catch (_) {
      if (active()) error = 'Could not read Gmail settings. Please try again.';
    } finally {
      client.close();
      _currentScan = null;
      scan.complete();
      busy = false;
      notifyListeners();
      if (_again) {
        _again = false;
        unawaited(check(force: true));
      }
    }
  }

  Future<void> _scan(
    GmailMailbox box,
    String owner,
    bool connect,
    http.Client client,
    SharedPreferences prefs,
    bool Function() active,
  ) async {
    final email = box.email;
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    Future<String?> androidToken() async {
      if (!active()) return null;
      return channel.invokeMethod<String>('authorize', {
        'email': email,
        'interactive': connect,
      });
    }

    Future<void> clearAndroid(String rejected) =>
        GoogleSignInPlatform.instance.clearAuthCache(token: rejected);

    Future<String?> fetchToken() async {
      if (!active()) return null;
      if (!ios) {
        final candidate = await androidToken();
        if (!active() || candidate == null || candidate.isEmpty) return null;
        return GmailSession(
          candidate,
          clearAndroid,
          androidToken,
          active,
        ).verifiedToken(client, email);
      }
      final cached = await MailboxOAuth.token(client, box, connect, active);
      if (cached != null) return cached;
      if (connect || box.scope != owner || !active()) return null;
      // Existing iOS grants may still be available to the original SDK.
      final token = await authorizeIosGmail(
        GoogleSignIn(
          clientId: AppConfig.googleIosClientId,
          serverClientId: AppConfig.googleWebClientId,
        ),
        email,
        interactive: false,
      );
      if (token == null ||
          !active() ||
          !await MailboxOAuth.matches(client, token, email)) {
        return null;
      }
      return token;
    }

    var token = await fetchToken();
    if (token == null && !connect && !ios && active()) {
      await Future<void>.delayed(const Duration(seconds: 2));
      token = await fetchToken();
    }
    if (!active()) return;
    if (token == null) throw GmailAccessRequired();
    if (connect && !ios && await Permission.notification.isDenied) {
      await Permission.notification.request();
    }
    final session = GmailSession(
      token,
      (rejected) async {
        if (!ios) {
          await clearAndroid(rejected);
        }
      },
      fetchToken,
      active,
    );
    Future<Map> get(String path, Map<String, String> query) async {
      final response = await session.request(
        (accessToken) => client
            .get(
              Uri.https(
                'gmail.googleapis.com',
                '/gmail/v1/users/me/$path',
                query,
              ),
              headers: {'Authorization': 'Bearer $accessToken'},
            )
            .timeout(const Duration(seconds: 15)),
      );
      // A message can disappear between list and get. Do not discard other alerts.
      if (response.statusCode == 404 && path.startsWith('messages/')) {
        return const {};
      }
      if (response.statusCode != 200) throw StateError('Gmail unavailable');
      return jsonDecode(utf8.decode(response.bodyBytes)) as Map;
    }

    final seen = (prefs.getStringList('gmail.seen.${box.scope}') ?? []).toSet();
    final senders = bankDomains.map((domain) => 'from:$domain').join(' ');
    final start = box.historyStart;
    final after =
        start == null ? '' : 'after:${start.millisecondsSinceEpoch ~/ 1000} ';
    final ids = <String>{};
    final pages = <String>{};
    String? pageToken;
    do {
      final result = await get('messages', {
        'q': 'newer_than:7d $after{$senders} {$_debitWords transaction UPI}',
        'maxResults': '50',
        if (pageToken != null) 'pageToken': pageToken,
      });
      if (!active()) return;
      for (final row in result['messages'] as List? ?? []) {
        ids.add(row['id'] as String);
      }
      pageToken = result['nextPageToken'] as String?;
    } while (pageToken != null && pageToken.isNotEmpty && pages.add(pageToken));
    if (!active()) return;
    if (connect) {
      if (!_boxes.contains(box)) {
        _boxes.add(box);
      }
      box.paused = false;
      _enabled = true;
      await GmailMailbox.write(prefs, owner, _boxes);
      if (!active()) return;
      notifyListeners();
    }
    final found = <BankDebit>[];
    for (final id in ids) {
      if (!active()) return;
      if (seen.contains(id)) continue;
      final existing =
          (_reviews[box.scope] ?? const <BankDebit>[])
              .where((e) => e.id == id)
              .firstOrNull;
      if (existing != null) {
        found.add(existing);
        continue;
      }
      final message = await get('messages/$id', {'format': 'full'});
      if (message.isEmpty) continue;
      final debit = parseBankAlert(message);
      if (debit != null && (start == null || !debit.date.isBefore(start))) {
        found.add(debit);
      }
    }
    if (active()) {
      List<Expense> stored;
      try {
        stored =
            found.isEmpty
                ? []
                : await DatabaseService.instance.recentBankLedger(owner);
      } catch (_) {
        if (active()) {
          box.issue = 'Could not check saved transactions. Try again.';
        }
        return;
      }
      if (!active()) return;
      final matches =
          found.isEmpty
              ? (all: <String>{}, sms: <String>{}, identified: <(int, int)>{})
              : await BankAlertIndex.references(
                await DatabaseService.instance.database,
                owner,
              );
      final review = await processDetectedAlerts(
        owner: owner,
        alerts: found,
        mailbox: box.scope,
        summary: box,
        recorded: matches.all,
        smsRecorded: matches.sms,
        identified: matches.identified,
        stored: stored,
        stillConnected: () => active() && _enabled,
        prefs: prefs,
        ledger: _ledgerProvider,
        onLogged: _onLogged,
      );
      if (!active()) return;
      _reviews[box.scope] = review;
      box.prune();
      box.pending = review.map(transactionKey).toSet().length;
      _logged = (prefs.getStringList('gmail.logged.$owner') ?? []).toSet();
      box.lastSync = DateTime.now();
    }
  }

  /// Save all eligible debits in the requested window. Age only controls
  /// notifications, so a historical import won't generate a burst of alerts.
  Future<List<BankDebit>> processDetectedAlerts({
    required String owner,
    required List<BankDebit> alerts,
    String? mailbox,
    Set<String> recorded = const {},
    Set<String> smsRecorded = const {},
    Set<(int, int)> identified = const {},
    GmailMailbox? summary,
    required Iterable<Expense> stored,
    bool Function()? stillConnected,
    required SharedPreferences prefs,
    ExpenseProvider? ledger,
    Future<void> Function()? onLogged,
    Future<void> Function(String title, String body)? notify,
  }) async {
    // Native Android Discard runs outside this isolate, even while Flutter sleeps.
    await prefs.reload();
    final scope = mailbox ?? owner;
    final seenKey = 'gmail.seen.$scope';
    final heldKey = 'gmail.review.$scope';
    final held = (prefs.getStringList(heldKey) ?? []).toSet();
    if (alerts.isEmpty) {
      return const [];
    }
    final seenIds = List<String>.from(prefs.getStringList(seenKey) ?? const []);
    final seenSet = seenIds.toSet();
    final now = DateTime.now();

    final knownTimes = {...identified};
    final existingExpenses = [...stored, ...?ledger?.expenses];
    final categories =
        ledger?.categories.isNotEmpty == true
            ? ledger!.categories
            : DatabaseService.defaultCategories;
    final methods =
        ledger?.paymentMethods.isNotEmpty == true
            ? ledger!.paymentMethods
            : DatabaseService.defaultPaymentMethods;
    final hidden = FamilyFinance.instance.home?['hidden'] == true;

    final remainingForReview = <BankDebit>[];
    var loggedAny = false;

    final consumed = <String>[];
    final references = <String>{};
    final matched = <String>{...recorded};
    final referencePrefix = 'sms.reference.$owner.';
    for (final key in prefs.getKeys().where(
      (k) => k.startsWith(referencePrefix),
    )) {
      final received = prefs.getInt(key) ?? 0;
      if (now.millisecondsSinceEpoch - received >
          const Duration(days: 8).inMilliseconds) {
        consumed.add(key);
      } else {
        references.add(key.substring(referencePrefix.length));
      }
    }
    final prefix = 'sms.discard.$owner.';
    for (final key in prefs.getKeys().where((k) => k.startsWith(prefix))) {
      final parts = prefs.getString(key)?.split(':');
      if (parts == null || parts.length != 3) continue;
      final paise = int.tryParse(parts.first);
      final time = int.tryParse(parts[1]);
      if (time == null || paise == null) continue;
      if (now.millisecondsSinceEpoch - time >
          const Duration(days: 8).inMilliseconds) {
        consumed.add(key);
        continue;
      }
      // Match only the nearest unprocessed email for each discarded SMS.
      BankDebit? match;
      var closest = _duplicateWindow.inMilliseconds;
      for (final debit in alerts) {
        if (seenSet.contains(debit.id) ||
            (debit.amount * 100).round() != paise) {
          continue;
        }
        if (parts.last.isNotEmpty && debit.referenceDigest != null) {
          if (parts.last != debit.referenceDigest) continue;
          match = debit;
          break;
        }
        final delta = (debit.date.millisecondsSinceEpoch - time).abs();
        if (delta <= closest) {
          closest = delta;
          match = debit;
        }
      }
      if (match != null) {
        seenSet.add(match.id);
        seenIds.add(match.id);
        consumed.add(key);
      }
    }
    for (final debit in alerts) {
      if (stillConnected?.call() == false) return const [];
      if (seenSet.contains(debit.id)) continue;
      final ref = debit.referenceDigest;
      final paise = (debit.amount * 100).round();
      if (references.contains(ref) ||
          (ref != null && matched.contains('$paise:$ref'))) {
        if (references.contains(ref) || smsRecorded.contains('$paise:$ref')) {
          summary?.record(transactionKey(debit), sms: true);
        }
        seenSet.add(debit.id);
        seenIds.add(debit.id);
        continue;
      }

      final ambiguous = existingExpenses.any(
        (e) =>
            (e.userId == null || e.userId == owner) &&
            e.isExpense &&
            (e.amount * 100).round() == paise &&
            e.dateTime.difference(debit.date).abs() <= _duplicateWindow &&
            (ref == null || !knownTimes.contains((paise, e.expenseDate))),
      );
      // A cloud or manual entry may have no local reference. Hold it for
      // review unless both alerts have distinct, known references.
      if (held.contains(debit.id) || ambiguous) {
        held.add(debit.id);
        remainingForReview.add(debit);
        continue;
      }
      final resolvedCategory =
          categories
              .where((c) => c.toLowerCase() == debit.category.toLowerCase())
              .firstOrNull ??
          (categories.contains('Other') ? 'Other' : categories.first);
      final targetMethod =
          debit.paymentMethod.isNotEmpty ? debit.paymentMethod : 'UPI';
      final resolvedMethod =
          methods
              .where((m) => m.toLowerCase() == targetMethod.toLowerCase())
              .firstOrNull ??
          (methods.contains('UPI') ? 'UPI' : methods.first);
      final comment =
          debit.payee.isNotEmpty
              ? '${debit.payee} · ${debit.bank}'
              : 'Auto-logged from Gmail (${debit.bank})';

      var ts = DateTime.now().millisecondsSinceEpoch;
      while (existingExpenses.any((e) => e.createdAt == ts)) {
        ts++;
      }
      final expense = Expense(
        userId: owner,
        amount: debit.amount,
        category: resolvedCategory,
        paymentMethod: resolvedMethod,
        comment: comment,
        expenseDate: debit.date.millisecondsSinceEpoch,
        createdAt: ts,
        updatedAt: ts,
        type: TransactionType.expense,
        familyHidden: hidden,
      );

      Expense? inserted;
      try {
        inserted =
            ledger != null
                ? await ledger.addBankDebit(
                  expense,
                  owner,
                  _duplicateWindow,
                  reference: ref,
                )
                : await DatabaseService.instance.insertBankDebit(
                  expense,
                  owner,
                  _duplicateWindow,
                  reference: ref,
                );
      } on ReviewBankAlert {
        held.add(debit.id);
        remainingForReview.add(debit);
        continue;
      }
      if (ref != null) {
        matched.add('$paise:$ref');
        knownTimes.add((paise, expense.expenseDate));
      }
      seenSet.add(debit.id);
      seenIds.add(debit.id);
      existingExpenses.add(expense);
      if (inserted == null) continue;
      summary?.record(transactionKey(debit), sms: false);
      final savedId = inserted.id;
      loggedAny = true;
      // Keep only ledger references. Edits and deletions follow the live ledger.
      final historyKey = 'gmail.logged.$owner';
      final history = prefs.getStringList(historyKey) ?? [];
      await prefs.setStringList(historyKey, [
        ts.toString(),
        ...history.take(1999),
      ]);

      if (now.difference(debit.date) > _notificationWindow) continue;
      final formattedAmount =
          debit.amount % 1.0 == 0
              ? debit.amount.toInt().toString()
              : debit.amount.toStringAsFixed(2);
      final title = '₹$formattedAmount Spent via $resolvedMethod';
      final body =
          'Logged ₹$formattedAmount in $resolvedCategory for $comment ($resolvedMethod).';

      if (notify != null) {
        await notify(title, body);
      } else if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          await _pushChannel.invokeMethod('showTransactionNotification', {
            'expenseId': savedId ?? -1,
            'expenseDate': expense.expenseDate,
            'amount': debit.amount,
            'category': resolvedCategory,
            'paymentMethod': resolvedMethod,
            'comment': comment,
            'type': 'expense',
          });
        } catch (e) {
          debugPrint('Gmail alert notification error: $e');
        }
      }
    }

    await prefs.setStringList(
      heldKey,
      held.where((id) => !seenSet.contains(id)).take(2000).toList(),
    );
    await prefs.setStringList(
      seenKey,
      seenIds.length > 2000 ? seenIds.sublist(seenIds.length - 2000) : seenIds,
    );

    for (final key in consumed) {
      await prefs.remove(key);
    }
    if (loggedAny && onLogged != null) {
      try {
        await onLogged();
      } catch (e) {
        debugPrint('Gmail alert post-log refresh error: $e');
      }
    }

    return remainingForReview;
  }
}
