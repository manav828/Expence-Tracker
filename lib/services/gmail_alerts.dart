import 'dart:async';
import 'dart:convert';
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

typedef BankDebit =
    ({
      String id,
      DateTime date,
      double amount,
      String category,
      String bank,
      String paymentMethod,
      String payee,
    });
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
    paymentMethod: parsed.paymentMethod,
    payee: parsed.payee,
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

class GmailAccessRequired implements Exception {}

// One recovery attempt per check, shared by list and message requests.
class GmailSession {
  GmailSession(this._token, this.clear, this.authorize, this.active);
  String _token;
  final Future<void> Function(String) clear;
  final Future<String?> Function() authorize;
  final bool Function() active;
  bool _retried = false;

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
  static const Duration _recentOnSeedWindow = Duration(minutes: 30);
  static const Duration _duplicateWindow = Duration(minutes: 15);

  String? get user => AuthService.instance.currentUser?.id;
  String? _owner;
  bool busy = false;
  bool _enabled = false;
  bool get enabled => _enabled && user == _owner;
  String? error;
  List<BankDebit> _items = [];
  List<BankDebit> get items => enabled ? _items : [];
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
          .take(10)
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

  static Future<void> recordChoice(String owner, bool? choice) async {
    if (choice == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('gmail.declined.$owner', !choice);
  }

  Future<void> stop({bool declined = false}) async {
    final owner = _owner;
    _owner = null;
    _logged = {};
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
      _logged = {};
      _items = [];
      lastCheck = null;
      _enabled = false;
    }
    if (!force &&
        !connect &&
        lastCheck != null &&
        DateTime.now().difference(lastCheck!) < _resumeThrottle) {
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
      _logged = (prefs.getStringList('gmail.logged.$owner') ?? []).toSet();
      if (!connect && !enabled) return;
      notifyListeners();
      final ios = defaultTargetPlatform == TargetPlatform.iOS;
      final google =
          ios
              ? GoogleSignIn(
                clientId: AppConfig.googleIosClientId,
                serverClientId: AppConfig.googleWebClientId,
              )
              : null;
      Future<String?> fetchToken() async {
        if (google != null) {
          return authorizeIosGmail(google, email, interactive: connect);
        }
        return channel.invokeMethod<String>('authorize', {
          'email': email,
          'interactive': connect,
        });
      }

      var token = await fetchToken();
      if (token == null && !connect) {
        // Play Services authorization can briefly return null right on cold start.
        await Future<void>.delayed(const Duration(seconds: 2));
        if (owner != user || owner != _owner) return;
        token = await fetchToken();
      }
      if (owner != user || owner != _owner) return;
      if (token == null) {
        error =
            'Connect Gmail using the Google account matching your ExpenCircle email.';
        return;
      }
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          if (await Permission.notification.isDenied) {
            await Permission.notification.request();
          }
        } catch (_) {}
      }
      final session = GmailSession(
        token,
        (rejected) async {
          if (google != null) {
            if (connect) await google.signOut();
          } else {
            await GoogleSignInPlatform.instance.clearAuthCache(token: rejected);
          }
        },
        fetchToken,
        () => owner == user && owner == _owner,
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
        if (response.statusCode != 200) throw StateError('Gmail unavailable');
        return jsonDecode(utf8.decode(response.bodyBytes)) as Map;
      }

      final seen = (prefs.getStringList('gmail.seen.$owner') ?? []).toSet();
      final senders = bankDomains.map((domain) => 'from:$domain').join(' ');
      final result = await get('messages', {
        'q':
            'newer_than:7d {$senders} {debited spent paid sent transaction UPI}',
        'maxResults': '50',
      });
      if (owner != user || owner != _owner) return;
      // A sign-in token alone does not establish Gmail API access.
      if (connect) {
        await prefs.setBool(key, true);
        if (owner != user || owner != _owner) return;
        _enabled = true;
      }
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
        final review = await processDetectedAlerts(
          owner: owner,
          alerts: found,
          prefs: prefs,
          ledger: _ledgerProvider,
          onLogged: _onLogged,
        );
        if (owner != user || owner != _owner) return;
        _items = review;
        _logged = (prefs.getStringList('gmail.logged.$owner') ?? []).toSet();
        lastCheck = DateTime.now();
      }
    } on GmailAccessRequired {
      if (owner == user && owner == _owner) {
        error =
            'Gmail access is unavailable. Tap Connect Gmail to grant read-only access.';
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

  /// Auto-logs new Gmail debit alerts into the ledger and shows an Android
  /// notification matching SMS auto-logging, while keeping older unseeded
  /// history in the manual review queue without duplicate logging.
  Future<List<BankDebit>> processDetectedAlerts({
    required String owner,
    required List<BankDebit> alerts,
    required SharedPreferences prefs,
    ExpenseProvider? ledger,
    Future<void> Function()? onLogged,
    Future<void> Function(String title, String body)? notify,
  }) async {
    if (alerts.isEmpty) return const [];
    final seededKey = 'gmail.auto_seeded.$owner';
    final seenKey = 'gmail.seen.$owner';
    final alreadySeeded = prefs.getBool(seededKey) ?? false;
    final seenIds = List<String>.from(prefs.getStringList(seenKey) ?? const []);
    final seenSet = seenIds.toSet();
    final now = DateTime.now();

    final existingExpenses =
        ledger?.expenses ?? await DatabaseService.instance.getLocalExpenses();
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

    for (final debit in alerts) {
      if (seenSet.contains(debit.id)) continue;

      final isRecent = now.difference(debit.date).abs() <= _recentOnSeedWindow;
      if (!alreadySeeded && !isRecent) {
        remainingForReview.add(debit);
        continue;
      }

      final duplicate = existingExpenses.any(
        (e) =>
            e.isExpense &&
            (e.amount - debit.amount).abs() < 0.01 &&
            e.dateTime.difference(debit.date).abs() <= _duplicateWindow,
      );
      if (duplicate) {
        seenSet.add(debit.id);
        seenIds.add(debit.id);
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

      final ts = DateTime.now().millisecondsSinceEpoch;
      final expense = Expense(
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

      int? savedId;
      if (ledger != null) {
        await ledger.addExpense(expense, familyHidden: hidden);
        savedId =
            ledger.expenses.where((e) => e.createdAt == ts).firstOrNull?.id;
      } else {
        final inserted = await DatabaseService.instance.insertExpense(expense);
        savedId = inserted.id;
      }

      seenSet.add(debit.id);
      seenIds.add(debit.id);
      loggedAny = true;
      // Keep only ledger references. Edits and deletions follow the live ledger.
      final historyKey = 'gmail.logged.$owner';
      final history = prefs.getStringList(historyKey) ?? [];
      await prefs.setStringList(historyKey, [
        ts.toString(),
        ...history.take(49),
      ]);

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

    await prefs.setBool(seededKey, true);
    await prefs.setStringList(
      seenKey,
      seenIds.length > 2000 ? seenIds.sublist(seenIds.length - 2000) : seenIds,
    );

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
