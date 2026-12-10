import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:uuid/enums.dart';
import '../models/expense.dart';
import 'auth_service.dart';

typedef FamilyMap = Map<String, dynamic>;

class FamilyFinance extends ChangeNotifier {
  FamilyFinance._();
  static final instance = FamilyFinance._();
  static const enabled = bool.fromEnvironment(
    'ENABLE_FAMILY_FINANCE',
    defaultValue: true,
  );
  final uuid = const Uuid();
  String? _identity;
  List<FamilyMap> _homes = [];
  String? selected;
  String? get uid => AuthService.instance.currentUser?.id;
  List<FamilyMap> get homes => uid == _identity ? _homes : [];
  FamilyMap? get home => homes.where((e) => e['id'] == selected).firstOrNull;
  bool get joined => home?['joined'] == true;
  bool get contributing => joined && home?['readOnly'] != true;
  int pending = 0;
  String? syncError;
  bool conflict = false;
  Future<void> resolveConflict({required bool keepLocal}) async {
    final user = uid;
    if (user == null) return;
    await _serial(() async {
      final prefs = await SharedPreferences.getInstance();
      final queue = await _queue(prefs, user);
      if (queue.isEmpty || !conflict || user != uid) return;
      final first = queue.first;
      final payload = FamilyMap.from(first['p']);
      final current = await rpc(
        'own',
        household: first['h'],
        p: {'id': payload['id']},
      );
      final version = current?['version'] ?? 0;
      await prefs.setInt(
        'family.version.$user.${first['h']}.${payload['id']}',
        version,
      );
      if (keepLocal) {
        payload['version'] = version;
        payload['operation'] = uuid.v4();
        first['p'] = payload;
      } else {
        queue.removeAt(0);
      }
      await prefs.setString(_key(user), jsonEncode(queue));
    });
    await retry();
  }

  Future<void> _tail = Future.value();
  Future<T> _serial<T>(Future<T> Function() fn) {
    final next = _tail.then((_) => fn());
    _tail = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }

  Future<dynamic> rpc(
    String action, {
    FamilyMap p = const {},
    String? household,
  }) => Supabase.instance.client.rpc(
    'family_finance',
    params: {'action': action, 'h': household ?? selected, 'p': p},
  );
  Future<void> discover() async {
    if (!enabled) return;
    final user = uid;
    if (user != _identity) {
      _homes = [];
      selected = null;
      pending = 0;
      syncError = null;
      _identity = user;
    }
    if (user == null) {
      notifyListeners();
      return;
    }
    try {
      final rows = List<FamilyMap>.from(await rpc('discover'));
      if (uid != user) return;
      _homes = rows;
      if (!rows.any((e) => e['id'] == selected)) {
        selected =
            rows.where((e) => e['joined'] == true).firstOrNull?['id'] ??
            rows.firstOrNull?['id'];
      }
      final prefs = await SharedPreferences.getInstance();
      final active = home;
      if (active != null && joined && active['readOnly'] != true) {
        await prefs.setString('family.participation.$user', jsonEncode(active));
      } else {
        await prefs.remove('family.participation.$user');
      }
      notifyListeners();
      await retry();
    } catch (error) {
      if (uid != user) return;
      final prefs = await SharedPreferences.getInstance();
      if (uid != user) return;
      // Only recover the user's own sharing controls offline. Financial reports
      // still require a successful permission-checked read.
      final cached = prefs.getString('family.participation.$user');
      if (cached != null &&
          error is! PostgrestException &&
          error is! AuthException) {
        final saved = FamilyMap.from(jsonDecode(cached));
        _homes = [saved];
        selected = saved['id'];
      } else {
        _homes = [];
        selected = null;
        if (error is AuthException)
          await prefs.remove('family.participation.$user');
      }
      pending = (await _queue(prefs, user)).length;
      notifyListeners();
    }
  }

  Future<void> selectHome(String? id) async {
    selected = id;
    final user = uid;
    if (user == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (joined && home?['readOnly'] != true) {
      await prefs.setString('family.participation.$user', jsonEncode(home));
    } else {
      await prefs.remove('family.participation.$user');
    }
    notifyListeners();
  }

  String source(int created) =>
      uuid.v5(Namespace.url.value, 'expencircle/personal/$uid/$created');
  static String date(DateTime d) => d.toIso8601String().substring(0, 10);
  String _key(String user) => 'family.outbox.$user';
  Future<List<FamilyMap>> _queue(SharedPreferences prefs, String user) async =>
      List<FamilyMap>.from(jsonDecode(prefs.getString(_key(user)) ?? '[]'));
  Future<void>? _sending;
  Future<void> retry() {
    final sending = _sending;
    if (sending != null) return sending;
    return _sending = _drain().whenComplete(() => _sending = null);
  }

  Future<void> _drain() async {
    final user = uid;
    if (user == null) return;
    final prefs = await SharedPreferences.getInstance();
    syncError = null;
    conflict = false;
    while (user == uid) {
      final item = await _serial(() async {
        final queue = await _queue(prefs, user);
        if (queue.isEmpty) return null;
        final first = queue.first;
        final payload = FamilyMap.from(first['p']);
        final key = 'family.version.$user.${first['h']}.${payload['id']}';
        payload['version'] ??= prefs.getInt(key) ?? 0;
        first['p'] = payload;
        await prefs.setString(_key(user), jsonEncode(queue));
        return first;
      });
      if (item == null || user != uid) break;
      final payload = FamilyMap.from(item['p']);
      try {
        final version = await rpc(
          item['action'],
          household: item['h'],
          p: payload,
        );
        await _serial(() async {
          final queue = await _queue(prefs, user);
          if (queue.isEmpty ||
              queue.first['p']['operation'] != payload['operation'])
            return;
          await prefs.setInt(
            'family.version.$user.${item['h']}.${payload['id']}',
            version as int,
          );
          queue.removeAt(0);
          await prefs.setString(_key(user), jsonEncode(queue));
        });
      } catch (error) {
        if (uid != user) break;
        conflict =
            error is PostgrestException &&
            error.message.contains('Family entry changed');
        syncError =
            'Family changes are pending. Check access or refresh the entry before retrying.';
        break;
      }
    }
    if (uid == user) {
      pending = (await _queue(prefs, user)).length;
      notifyListeners();
    }
  }

  Future<void> record(
    Expense e, {
    bool? hidden,
    String? splitPayment,
    bool remove = false,
  }) async {
    if (!enabled || uid == null) return;
    final user = uid!;
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString('family.participation.$user');
    final family =
        home ?? (cached == null ? null : FamilyMap.from(jsonDecode(cached)));
    if (user != uid ||
        family == null ||
        family['joined'] != true ||
        family['readOnly'] == true)
      return;
    final joinedAt = DateTime.parse(family['joinedAt']).millisecondsSinceEpoch;
    if (e.createdAt < joinedAt) return;
    final id = source(e.createdAt);
    final key = 'family.private.$user.${family['id']}.$id';
    final versionKey = 'family.version.$user.${family['id']}.$id';
    final private =
        hidden ??
        prefs.getBool(key) ??
        (home == null || family['hidden'] == true);
    final day = date(
      DateTime.fromMillisecondsSinceEpoch(
        e.expenseDate,
        isUtc: true,
      ).add(const Duration(hours: 5, minutes: 30)),
    );
    await _serial(() async {
      if (uid != user) return;
      final queue = await _queue(prefs, user);
      final exists =
          prefs.containsKey(versionKey) || queue.any((i) => i['p']['id'] == id);
      final withdraw = remove || (e.isIncome && family['income'] != true);
      if (withdraw && !remove && !exists) return;
      queue.add({
        'h': family['id'],
        'action': withdraw ? 'delete' : 'save',
        'p': {
          'operation': uuid.v4(),
          'id': id,
          'month': "${day.substring(0, 7)}-01",
          if (!withdraw) ...{
            'kind': e.type.name,
            if (splitPayment != null) 'splitPayment': splitPayment,
            'paise': (e.amount * 100).round(),
            'hidden': private,
            if (!private) ...{
              'day': day,
              'category': e.category,
              'note': e.comment,
              'payment_method': e.paymentMethod,
              'receipt_url': e.receiptUrl,
              'occurred_at': e.dateTime.toUtc().toIso8601String(),
            },
          },
        },
      });
      await prefs.setBool(key, private);
      await prefs.setString(_key(user), jsonEncode(queue));
      pending = queue.length;
      notifyListeners();
    });
    unawaited(retry());
  }

  Future<void> rememberVersion(int created, int version) => _serial(() async {
    final user = uid;
    if (user == null || selected == null) return;
    final prefs = await SharedPreferences.getInstance();
    final id = source(created);
    final queue = await _queue(prefs, user);
    if (queue.any((item) => item['h'] == selected && item['p']['id'] == id))
      return;
    await prefs.setInt('family.version.$user.$selected.$id', version);
  });

  Future<bool> visibility(int created) async {
    final key = 'family.private.$uid.$selected.${source(created)}';
    final prefs = await SharedPreferences.getInstance();

    if (!joined) return true;
    final queue = await _queue(prefs, uid!);
    final id = source(created);
    for (final item in queue.reversed) {
      if (item['h'] == selected &&
          item['p']['id'] == id &&
          item['action'] == 'save')
        return item['p']['hidden'] == true;
    }
    dynamic row;
    try {
      row = await rpc('own', p: {'id': source(created)});
    } catch (_) {
      return prefs.getBool(key) ?? true;
    }
    if (row is Map) {
      await prefs.setInt(
        'family.version.$uid.$selected.${source(created)}',
        row['version'],
      );
      await prefs.setBool(key, row['hidden']);
      return row['hidden'];
    }
    return home?['hidden'] == true;
  }
}
