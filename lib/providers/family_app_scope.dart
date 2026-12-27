import '../services/personal_cloud_access.dart';
import '../services/database_service.dart';
import '../services/split_service.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../models/expense.dart';
import '../models/budget.dart';
import '../models/payment_reminder.dart';
import '../models/split_models.dart';
import '../services/family_finance.dart';
import 'expense_provider.dart';
import 'budget_provider.dart';
import 'reminder_provider.dart';
import 'split_provider.dart';

/// One selected household controls every tab. Personal providers remain outside
/// this scope and are never populated with household rows.
class FamilyAppScope extends ChangeNotifier {
  FamilyAppScope({FamilyFinance? service})
    : finance = service ?? FamilyFinance.instance {
    expenses = FamilyExpenses(this);
    budgets = FamilyBudgets(this);
    reminders = FamilyReminders(this);
    split = FamilySplits(this);
    finance.addListener(_accessChanged);
    unawaited(finance.discover());
  }
  final FamilyFinance finance;
  ExpenseProvider? personalExpenses;
  late final FamilyExpenses expenses;
  late final FamilyBudgets budgets;
  late final FamilyReminders reminders;
  late final FamilySplits split;
  bool active = false;
  Set<String> _selectedMembers = const {};
  Set<String> get selectedMembers => _selectedMembers;
  String? get selectedMember => _selectedMembers.firstOrNull;
  bool _disposed = false;
  bool loading = false;
  String? error;
  int generation = 0;
  int memberListRevision = 0;
  String? _identity;
  RealtimeChannel? _channel;
  Timer? _refreshTimer;
  String? _familySyncedUser;

  bool get writable => finance.contributing && selectedMember == null;
  void _accessChanged() {
    final cloudUser = finance.requiresCloud ? finance.uid : null;
    if (cloudUser != _familySyncedUser) {
      _familySyncedUser = cloudUser;
      if (cloudUser != null && identical(finance, FamilyFinance.instance)) {
        unawaited(_syncFamilyCloud(cloudUser));
      }
    }
    final identity = '${finance.uid}/${finance.selected}';
    if (_identity != identity || !finance.joined) {
      _selectedMembers = const {};
      generation++;
      loading = false;
      _identity = identity;
      expenses.clearStateOnLogout();
      budgets.clearStateOnLogout();
      reminders.clearStateOnLogout();
      if (!finance.joined) active = false;
      _watch();
    }
    notifyListeners();
    if (active) {
      _refreshTimer?.cancel();
      _refreshTimer = Timer(
        const Duration(milliseconds: 250),
        () => unawaited(refresh()),
      );
    }
  }

  Future<void> _syncFamilyCloud(String user) async {
    try {
      await PersonalCloudAccess.eligibility(refresh: true);
      if (_disposed || finance.uid != user || !finance.requiresCloud) return;
      await (personalExpenses?.syncAndReconcileCloud() ??
          DatabaseService.instance.syncAndReconcileCloud());
      // The first household query can finish before personal uploads arrive.
      if (!_disposed && active && finance.uid == user && finance.joined) {
        await expenses.reload();
      }
    } catch (_) {
      if (_familySyncedUser == user) _familySyncedUser = null;
    }
  }

  Future<void> select(bool family) async {
    if (family && !finance.joined) {
      throw StateError('Choose family sharing preferences first');
    }
    active = family;
    _selectedMembers = const {};
    loading = false;
    generation++;
    error = null;
    _watch();
    notifyListeners();
    if (family) await refresh(syncPersonal: true);
  }

  Future<void> selectMember(String? member) =>
      selectMembers({if (member != null) member});

  Future<void> selectMembers(Set<String> members) async {
    if (!active || !finance.joined)
      throw StateError('Family view is unavailable');
    if (setEquals(_selectedMembers, members)) return;
    _selectedMembers = Set.unmodifiable(members);
    generation++;
    loading = false;
    error = null;
    expenses.clearStateOnLogout();
    budgets.clearStateOnLogout();
    reminders.clearStateOnLogout();
    split.clearStateOnLogout();
    notifyListeners();
    await refresh();
  }

  void _watch() {
    if (_channel != null) {
      unawaited(Supabase.instance.client.removeChannel(_channel!));
    }
    _channel = null;
    if (!active || !finance.contributing) return;
    try {
      _channel =
          Supabase.instance.client
              .channel('family-app-${finance.selected}')
              .onPostgresChanges(
                event: PostgresChangeEvent.update,
                schema: 'public',
                table: 'finance_households',
                filter: PostgresChangeFilter(
                  type: PostgresChangeFilterType.eq,
                  column: 'id',
                  value: finance.selected!,
                ),
                callback: (_) {
                  _refreshTimer?.cancel();
                  _refreshTimer = Timer(
                    const Duration(milliseconds: 250),
                    () => unawaited(refresh()),
                  );
                },
              )
              .subscribe();
    } catch (_) {}
  }

  Future<void> refresh({bool syncPersonal = false}) async {
    if (!active || loading) return;
    final token = generation;
    memberListRevision++;
    loading = true;
    error = null;
    notifyListeners();
    try {
      // Family reads the server ledger. Flush queued writes (including native
      // SMS entries) before user-initiated reads, never on realtime echoes.
      if (syncPersonal && finance.contributing && selectedMember == null) {
        await personalExpenses?.syncLocalOnResume();
        if (_disposed || !active || token != generation) return;
      }
      await Future.wait([
        expenses.reload(),
        reminders.loadReminders(),
        split.loadGroups(),
      ]).timeout(const Duration(seconds: 15));
    } catch (_) {
      if (token == generation) {
        if (selectedMember != null) {
          expenses.clearStateOnLogout();
          budgets.clearStateOnLogout();
          reminders.clearStateOnLogout();
          split.clearStateOnLogout();
        }
        error = 'Could not refresh family data. Retry when connected.';
      }
    } finally {
      if (token == generation) loading = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<dynamic> call(String action, [FamilyMap p = const {}]) {
    if (!active || !finance.joined) {
      throw StateError('Family view is unavailable');
    }
    final member = selectedMember;
    if (member != null) {
      if (action == 'period') {
        if (_selectedMembers.length == 1) {
          return finance.rpc('individual_period', p: {...p, 'member': member});
        }
        return _memberPeriod(p);
      }
      if (action == 'bills' || action == 'groups')
        return Future.value(<dynamic>[]);
      throw StateError('Member view is read only');
    }
    return finance.rpc(action, p: p);
  }

  Future<FamilyMap> _memberPeriod(FamilyMap p) async {
    final results = await Future.wait([
      for (final member in _selectedMembers)
        finance.rpc('individual_period', p: {...p, 'member': member}),
    ]);
    final ledger = [
      for (final result in results) ...List<FamilyMap>.from(result['ledger']),
    ]..sort((a, b) {
      final day = (b['day'] as String).compareTo(a['day'] as String);
      return day == 0 ? (b['id'] as String).compareTo(a['id'] as String) : day;
    });
    return {
      'ledger': ledger.take(25).toList(),
      if (p['ledger_only'] != true) ...{
        'summary': results.first['summary'],
        'daily': [for (final result in results) ...result['daily'] as List],
        'private': [],
      },
    };
  }

  void requireWrite() {
    if (!active || !writable) throw StateError('Family history is read only');
  }

  @override
  void dispose() {
    _disposed = true;
    active = false;
    generation++;
    finance.removeListener(_accessChanged);
    _refreshTimer?.cancel();
    if (_channel != null) {
      unawaited(Supabase.instance.client.removeChannel(_channel!));
    }
    expenses.dispose();
    budgets.dispose();
    reminders.dispose();
    split.dispose();
    super.dispose();
  }
}

class FamilyBucket extends Expense {
  FamilyBucket({
    required super.amount,
    required super.category,
    required DateTime day,
    required super.type,
    this.privateMonth = false,
    this.quantity = 1,
  }) : super(
         paymentMethod: '',
         comment:
             privateMonth
                 ? 'Monthly private amount · details hidden'
                 : 'Daily category total · $quantity entries',
         expenseDate: day.millisecondsSinceEpoch,
         createdAt: day.millisecondsSinceEpoch,
         updatedAt: day.millisecondsSinceEpoch,
       );
  final bool privateMonth;
  final int quantity;
  @override
  bool get isAggregate => true;
  @override
  bool get hasExactDate => !privateMonth;
  @override
  bool get hasExactTime => false;
  @override
  int get recordCount => quantity;
}

class FamilyEntry extends Expense {
  FamilyEntry(FamilyMap row, Map<String, String> names, int localId)
    : memberId = row['member'],
      memberName = names[row['member']] ?? 'Member',
      fromSplit = row['source_split'] == true,
      sourceKind =
          row['source_kind'] as String? ??
          (row['source_split'] == true ? 'split' : 'household'),
      personalCreatedAt = (row['personal_created_at'] as num?)?.toInt(),
      kind = row['kind'],
      exactTime = row['occurred_at'] != null,
      familyId = row['id'],
      author = row['author'],
      version = row['version'],
      day = row['day'],
      super(
        id: localId,
        createdAt:
            (row['personal_created_at'] as num?)?.toInt() ??
            DateTime.parse(
              row['occurred_at'] ?? row['day'],
            ).millisecondsSinceEpoch,
        updatedAt:
            DateTime.parse(
              row['occurred_at'] ?? row['day'],
            ).millisecondsSinceEpoch,
        userId: row['author'],
        amount:
            (row['paise'] as num) / 100 * (row['kind'] == 'refund' ? -1 : 1),
        category:
            row['kind'] == 'transfer'
                ? 'Family transfer'
                : row['category'] ?? '',
        paymentMethod: row['payment_method'] ?? '',
        comment:
            row['kind'] == 'transfer'
                ? 'Transfer to ${names[row['recipient']] ?? 'member'}'
                : row['note'] ?? row['category'],
        receiptUrl: row['receipt_url'],
        expenseDate:
            DateTime.parse(
              row['occurred_at'] ?? row['day'],
            ).millisecondsSinceEpoch,
        type:
            row['kind'] == 'income'
                ? TransactionType.income
                : TransactionType.expense,
        familyHidden: row['hidden'] == true,
      );
  final String familyId;
  final String? author;
  final String kind;
  final bool exactTime;
  @override
  bool get hasExactTime => exactTime;
  @override
  bool get isTransfer => kind == 'transfer';
  @override
  bool get isIncome => kind == 'income';
  @override
  bool get isExpense => kind == 'expense' || kind == 'refund';
  final String memberName;
  final String memberId;
  final bool fromSplit;
  final String sourceKind;
  final int? personalCreatedAt;
  final int version;
  final String day;
}

class FamilyExpenses extends ExpenseProvider {
  FamilyExpenses(this.scope) : super(autoFetch: false);
  final FamilyAppScope scope;
  List<Expense> _ledger = [];
  final Map<String, int> _ids = {};
  int _nextId = 0;
  FamilyEntry _entry(FamilyMap row, Map<String, String> names) =>
      FamilyEntry(row, names, _ids.putIfAbsent(row['id'], () => ++_nextId));
  List<Expense> _analysis = [];
  FamilyMap report = {};
  DateTime start = DateTime(DateTime.now().year, DateTime.now().month - 1);
  DateTime end = DateTime(
    DateTime.now().year,
    DateTime.now().month + 1,
    0,
    23,
    59,
    59,
    999,
  );
  int _request = 0;
  bool _more = false;
  bool _busy = false;
  @override
  bool get isFamilyScope => true;
  @override
  List<Expense> get expenses => List.unmodifiable(_ledger);
  @override
  List<Expense> get analysisExpenses => List.unmodifiable(_analysis);
  @override
  List<String> get categories {
    final personal = scope.personalExpenses;
    final labels = <String, String>{};
    for (final name in [
      ...?personal?.categories,
      ...super.categories,
      ..._analysis.where((e) => e.isExpense).map((e) => e.category),
    ]) {
      if (name != 'Private spending' && (personal?.optionEnabled('expense', name) ?? true)) {
        labels.putIfAbsent(ExpenseProvider.categoryKey(name), () => name);
      }
    }
    return labels.values.toList();
  }

  @override
  List<String> get incomeCategories => scope.personalExpenses?.incomeCategories ?? super.incomeCategories;
  @override
  List<String> get paymentMethods => scope.personalExpenses?.paymentMethods ?? super.paymentMethods;

  @override
  bool get hasMoreLedger => _more;
  @override
  bool get isLoading => _busy;
  @override
  String? get scopeNotice =>
      _dayFailed
          ? 'Could not load day entries. Choose the day again to retry.'
          : null;
  @override
  bool canEditExpense(Expense e) =>
      scope.writable &&
      e is FamilyEntry &&
      e.author == scope.finance.uid &&
      !e.fromSplit &&
      (e.kind == 'expense' || e.kind == 'income');

  @override
  String? ownerLabel(Expense expense) =>
      expense is FamilyEntry ? expense.memberName : null;
  @override
  List<Expense> getExpensesForCategory(
    String category,
    DateTime start,
    DateTime end,
  ) =>
      analysisForRange(
        start,
        end,
      ).where((e) => e.isExpense && e.category == category).toList();

  @override
  List<Expense> analysisForRange(DateTime from, DateTime until) =>
      _analysis.where((e) {
        if (e is FamilyBucket && e.privateMonth) {
          final month = e.dateTime;
          return !DateTime(month.year, month.month).isBefore(from) &&
              !DateTime(
                month.year,
                month.month + 1,
              ).subtract(const Duration(milliseconds: 1)).isAfter(until);
        }
        return !e.dateTime.isBefore(from) && !e.dateTime.isAfter(until);
      }).toList();
  @override
  List<Expense> get budgetExpenses => analysisForRange(
    DateTime(DateTime.now().year, DateTime.now().month),
    DateTime(
      DateTime.now().year,
      DateTime.now().month + 1,
    ).subtract(const Duration(milliseconds: 1)),
  );
  @override
  Future<void> prepareHome() async {
    final now = DateTime.now();
    final from = DateTime(now.year, now.month - 1);
    final until = DateTime(
      now.year,
      now.month + 1,
    ).subtract(const Duration(milliseconds: 1));
    if (start == from && end == until) return;
    _analysis = [];
    _ledger = [];
    replaceScopeExpenses([]);
    await loadAnalysisRange(from, until);
  }

  Future<void> reload() => loadAnalysisRange(start, end);
  @override
  Future<void> fetchExpenses({
    bool showLoading = true,
    bool forceCloudRefresh = false,
  }) => reload();
  @override
  Future<void> refreshFromPull() => scope.refresh(syncPersonal: true);
  @override
  Future<void> syncLocalOnResume() async {
    await scope.personalExpenses?.syncLocalOnResume();
    if (!scope._disposed && scope.active) await scope.refresh();
  }
  @override
  void clearStateOnLogout() {
    _request++;
    _days.clear();
    _moreDays.clear();
    _ids.clear();
    _nextId = 0;
    _ledger = [];
    _analysis = [];
    report = {};
    _more = false;
    _busy = false;
    super.clearStateOnLogout();
  }

  @override
  Future<void> loadAnalysisRange(DateTime from, DateTime until) async {
    final request = ++_request;
    final generation = scope.generation;
    start = from;
    end = until;
    _busy = true;
    notifyListeners();
    try {
      final result = FamilyMap.from(
        await scope.call('period', {
          'start': FamilyFinance.date(from),
          'end': FamilyFinance.date(until),
        }),
      );
      if (request != _request || generation != scope.generation) return;
      report = FamilyMap.from(result['summary']);
      _days.clear();
      final names = {
        for (final row in List<FamilyMap>.from(report['members'] ?? []))
          row['id'] as String: row['name'] as String,
      };
      _ledger = [
        for (final row in List<FamilyMap>.from(result['ledger']))
          _entry(row, names),
      ];
      _more = _ledger.length == 25;
      _analysis = [
        for (final row in List<FamilyMap>.from(result['daily']))
          FamilyBucket(
            amount: (row['paise'] as num) / 100,
            category: row['category'],
            day: DateTime.parse(row['day']),
            type:
                row['kind'] == 'income'
                    ? TransactionType.income
                    : TransactionType.expense,
            quantity: (row['quantity'] as num).toInt(),
          ),
        for (final row in List<FamilyMap>.from(result['private']))
          FamilyBucket(
            amount: (row['paise'] as num) / 100,
            category:
                row['kind'] == 'income' ? 'Private income' : 'Private spending',
            day: DateTime.parse(row['month']),
            privateMonth: true,
            type:
                row['kind'] == 'income'
                    ? TransactionType.income
                    : TransactionType.expense,
            quantity: 0,
          ),
      ];
      // Existing calculations keep using the same personal-screen components.
      replaceScopeExpenses(_analysis);
      scope.budgets.replaceFromReport(report);
    } finally {
      if (request == _request) {
        _busy = false;
        notifyListeners();
      }
    }
  }

  @override
  Future<void> loadMoreLedger() async {
    if (!_more || _busy || _ledger.isEmpty) return;
    final last = _ledger.last as FamilyEntry;
    final generation = scope.generation;
    final result = await scope.call('period', {
      'start': FamilyFinance.date(start),
      'end': FamilyFinance.date(end),
      'ledger_only': true,
      'cursor': last.familyId,
      'cursor_day': last.day,
    });
    if (generation != scope.generation) return;
    final names = {
      for (final row in List<FamilyMap>.from(report['members'] ?? []))
        row['id'] as String: row['name'] as String,
    };
    final rows = List<FamilyMap>.from(result['ledger']);
    final known =
        _ledger.whereType<FamilyEntry>().map((e) => e.familyId).toSet();
    _ledger.addAll([
      for (final row in rows)
        if (known.add(row['id'])) _entry(row, names),
    ]);
    _more = rows.length == 25;
    notifyListeners();
  }

  final Map<String, List<Expense>> _days = {};
  final Map<String, bool> _moreDays = {};
  bool _dayFailed = false;
  @override
  bool hasMoreForDate(DateTime date) =>
      _moreDays[FamilyFinance.date(date)] ?? false;
  @override
  Future<void> loadMoreForDate(DateTime date) => _loadDay(date, append: true);
  @override
  Future<void> loadLedgerForDate(DateTime date) => _loadDay(date);
  Future<void> _loadDay(DateTime date, {bool append = false}) async {
    final key = FamilyFinance.date(date);
    final generation = scope.generation;
    final previous = _days[key] ?? [];
    final last =
        append && previous.isNotEmpty ? previous.last as FamilyEntry : null;
    try {
      final result = await scope.call('period', {
        'start': key,
        'end': key,
        'ledger_only': true,
        if (last != null) 'cursor': last.familyId,
        if (last != null) 'cursor_day': last.day,
      });
      if (generation != scope.generation) return;
      final names = {
        for (final row in List<FamilyMap>.from(report['members'] ?? []))
          row['id'] as String: row['name'] as String,
      };
      final rows = List<FamilyMap>.from(result['ledger']);
      _days[key] = [
        if (append) ...previous,
        for (final row in rows) _entry(row, names),
      ];
      _moreDays[key] = rows.length == 25;
      _dayFailed = false;
    } catch (_) {
      if (generation != scope.generation) return;
      _dayFailed = true;
    }
    notifyListeners();
  }

  @override
  Map<int, double> getCategoryDailyTotals(
    String category,
    int year,
    int month,
  ) {
    final totals = <int, double>{};
    for (final expense in _analysis.where(
      (e) =>
          e.isExpense &&
          e.hasExactDate &&
          e.category.toLowerCase() == category.toLowerCase() &&
          e.dateTime.year == year &&
          e.dateTime.month == month,
    )) {
      totals.update(
        expense.dateTime.day,
        (value) => value + expense.amount,
        ifAbsent: () => expense.amount,
      );
    }
    return totals;
  }

  @override
  Map<int, double> getDailyTotalsForMonth(int year, int month) {
    final values = <int, double>{};
    for (final row in _analysis.where(
      (e) =>
          e.hasExactDate &&
          e.isExpense &&
          e.dateTime.year == year &&
          e.dateTime.month == month,
    )) {
      values.update(
        row.dateTime.day,
        (v) => v + row.amount,
        ifAbsent: () => row.amount,
      );
    }
    return values;
  }

  @override
  List<Expense> getExpensesForDate(DateTime date) =>
      _days[FamilyFinance.date(date)] ??
      _ledger
          .where(
            (e) =>
                e.dateTime.year == date.year &&
                e.dateTime.month == date.month &&
                e.dateTime.day == date.day,
          )
          .toList();

  @override
  Future<void> clearAll() async {
    throw StateError(
      'Family entries are shared. Use the author controls on individual entries.',
    );
  }

  @override
  Future<int> syncAndReconcileCloud() async {
    await scope.refresh();
    return 0;
  }

  @override
  Future<int> syncLocalToCloud() async {
    await scope.refresh();
    return 0;
  }

  @override
  Future<int> syncCloudToLocal() async {
    await scope.refresh();
    return 0;
  }

  @override
  Future<void> reloadForStorageMode() => scope.refresh();
  @override
  Future<List<Expense>> expensesForExport() async {
    final result = <Expense>[];
    final generation = scope.generation;
    final names = {
      for (final row in List<FamilyMap>.from(report['members'] ?? []))
        row['id'] as String: row['name'] as String,
    };
    String? cursor;
    String? cursorDay;
    while (true) {
      final response = await scope.call('period', {
        'start': FamilyFinance.date(start),
        'end': FamilyFinance.date(end),
        'ledger_only': true,
        if (cursor != null) 'cursor': cursor,
        if (cursorDay != null) 'cursor_day': cursorDay,
      });
      if (generation != scope.generation) {
        throw StateError('Family view changed during export');
      }
      final rows = List<FamilyMap>.from(response['ledger']);
      result.addAll(rows.map((row) => _entry(row, names)));
      if (rows.length < 25) break;
      cursor = rows.last['id'];
      cursorDay = rows.last['day'];
    }
    return result;
  }

  static const _uuid = Uuid();

  FamilyMap _payload(Expense e, {bool? hidden, FamilyEntry? old}) => {
    'household_only': true,
    'id': old?.familyId ?? _uuid.v4(),
    'operation': _uuid.v4(),
    'version': old?.version ?? 0,
    if (old != null) 'member': old.memberId,
    'month': FamilyFinance.date(e.dateTime),
    'day': FamilyFinance.date(e.dateTime),
    'kind': e.type.name,
    'paise': (e.amount * 100).round(),
    'hidden': hidden ?? scope.finance.home?['hidden'] ?? false,
    'category': e.category,
    'note': e.comment,
    'payment_method': e.paymentMethod,
    'receipt_url': e.receiptUrl,
    'occurred_at': e.dateTime.toUtc().toIso8601String(),
  };
  @override
  Future<void> addExpense(
    Expense expense, {
    bool? familyHidden,
    String? splitPayment,
  }) async {
    scope.requireWrite();
    final personal = scope.personalExpenses;
    if (personal == null) throw StateError('Personal ledger unavailable');
    await personal.addExpense(
      expense,
      familyHidden: familyHidden,
      splitPayment: splitPayment,
    );
    await reload();
  }

  @override
  Future<void> updateExpense(
    Expense expense, {
    bool? familyHidden,
    String? splitPayment,
  }) async {
    scope.requireWrite();
    final old =
        _ledger
            .whereType<FamilyEntry>()
            .where((e) => e.id == expense.id)
            .firstOrNull;
    if (old == null || !canEditExpense(old)) {
      throw StateError('Only the author can edit this family entry');
    }
    if (old.sourceKind == 'personal') {
      final targetCreatedAt = old.personalCreatedAt ?? old.createdAt;
      final personal = scope.personalExpenses;
      final original =
          personal?.expenses
              .where((e) => e.createdAt == targetCreatedAt)
              .firstOrNull;
      final effectiveHidden = familyHidden ?? expense.familyHidden;
      final effectiveSplit = splitPayment ?? expense.splitPaymentId;
      if (original != null && personal != null) {
        await personal.updateExpense(
          original.copyWith(
            amount: expense.amount,
            category: expense.category,
            paymentMethod: expense.paymentMethod,
            comment: expense.comment,
            receiptUrl: expense.receiptUrl,
            expenseDate: expense.expenseDate,
            type: expense.type,
            updatedAt: DateTime.now().millisecondsSinceEpoch,
            familyHidden: effectiveHidden,
            splitPaymentId: effectiveSplit,
            clearSplitPaymentId: effectiveSplit == null,
          ),
          familyHidden: effectiveHidden,
          splitPayment: effectiveSplit,
        );
      } else {
        await DatabaseService.instance.updateExpense(
          expense.copyWith(
            userId: scope.finance.uid,
            createdAt: targetCreatedAt,
            updatedAt: DateTime.now().millisecondsSinceEpoch,
            familyHidden: effectiveHidden,
            splitPaymentId: effectiveSplit,
            clearSplitPaymentId: effectiveSplit == null,
          ),
        );
        if (personal != null) {
          unawaited(personal.fetchExpenses(showLoading: false));
        }
      }
    } else {
      await scope.call(
        'save',
        _payload(expense, hidden: familyHidden, old: old),
      );
    }
    await reload();
  }

  @override
  Future<void> deleteExpense(int id, {int? createdAt}) async {
    scope.requireWrite();
    final old =
        _ledger
            .whereType<FamilyEntry>()
            .where(
              (e) =>
                  e.id == id && (createdAt == null || e.createdAt == createdAt),
            )
            .firstOrNull;
    if (old == null || !canEditExpense(old)) {
      throw StateError('Only the author can delete this family entry');
    }
    if (old.sourceKind == 'personal') {
      final targetCreatedAt = old.personalCreatedAt ?? old.createdAt;
      final personal = scope.personalExpenses;
      final original =
          personal?.expenses
              .where((e) => e.createdAt == targetCreatedAt)
              .firstOrNull;
      if (original?.id != null && personal != null) {
        await personal.deleteExpense(
          original!.id!,
          createdAt: original.createdAt,
        );
      } else {
        await DatabaseService.instance.deleteExpense(
          0,
          createdAt: targetCreatedAt,
        );
        if (personal != null) {
          unawaited(personal.fetchExpenses(showLoading: false));
        }
      }
    } else {
      await scope.call('delete', {
        'id': old.familyId,
        'operation': _uuid.v4(),
        'version': old.version,
      });
    }
    await reload();
  }
}

class FamilyBudget extends Budget {
  FamilyBudget({
    required super.id,
    required super.category,
    required super.monthlyLimit,
    required super.createdAt,
    required super.updatedAt,
    required this.scope,
    required this.target,
    required this.used,
  });
  final String scope;
  final String target;
  final double used;
}

class FamilyBudgets extends BudgetProvider {
  FamilyBudgets(this.scope) : super(autoFetch: false);
  final FamilyAppScope scope;
  @override
  bool get canManageBudgets =>
      scope.writable && scope.expenses.report['manager'] == true;
  Map<String, ({String scope, String target})> get targets {
    final report = scope.expenses.report;
    return {
      'Household': (scope: 'household', target: ''),
      for (final member in List<FamilyMap>.from(report['members'] ?? []))
        'Member · ${member['name']}${member['id'] == report['me'] ? '' : ' (shared)'}':
            (scope: 'member', target: member['id']),
      for (final category in scope.expenses.categories)
        category: (scope: 'category', target: category),
    };
  }

  void replaceFromReport(FamilyMap report) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final names = {
      for (final member in List<FamilyMap>.from(report['members'] ?? []))
        member['id']: member['name'],
    };
    final rows = List<FamilyMap>.from(report['budgets'] ?? []);
    replaceScopeBudgets([
      for (var i = 0; i < rows.length; i++)
        FamilyBudget(
          id: i,
          scope: rows[i]['scope'],
          target: rows[i]['target'],
          category:
              rows[i]['scope'] == 'household'
                  ? 'Household'
                  : rows[i]['scope'] == 'member'
                  ? 'Member · ${names[rows[i]['target']] ?? 'Member'}${rows[i]['target'] == report['me'] ? '' : ' (shared)'}'
                  : rows[i]['target'],
          monthlyLimit: (rows[i]['paise'] as num) / 100,
          used: (rows[i]['used'] as num) / 100,
          createdAt: now,
          updatedAt: now,
        ),
    ]);
  }

  @override
  BudgetProgress getProgressForBudget(Budget budget, List<Expense> expenses) {
    if (budget is! FamilyBudget) {
      return super.getProgressForBudget(budget, expenses);
    }
    final percentage =
        budget.monthlyLimit > 0 ? budget.used / budget.monthlyLimit * 100 : 0.0;
    return BudgetProgress(
      budget: budget,
      spentThisMonth: budget.used,
      remaining: budget.monthlyLimit - budget.used,
      percentage: percentage,
      isOverspent: budget.used > budget.monthlyLimit,
      isNearLimit: percentage >= 80 && percentage <= 100,
    );
  }

  Iterable<FamilyBudget> get _overall {
    final rows = budgets.whereType<FamilyBudget>();
    final household = rows.where((b) => b.scope == 'household');
    if (household.isNotEmpty) return household;
    final categories = rows.where((b) => b.scope == 'category');
    return categories.isNotEmpty
        ? categories
        : rows.where((b) => b.scope == 'member');
  }

  @override
  double getTotalBudgetLimit() =>
      _overall.fold<double>(0, (n, b) => n + b.monthlyLimit);
  @override
  double getTotalBudgetSpent(List<Expense> expenses) =>
      _overall.fold<double>(0, (n, b) => n + b.used);
  @override
  Future<void> fetchBudgets() => scope.expenses.reload();
  @override
  Future<void> setBudget(String category, double monthlyLimit) async {
    scope.requireWrite();
    final target = targets[category] ?? (scope: 'category', target: category);
    await scope.call('budget', {
      'scope': target.scope,
      'target': target.target,
      'paise': (monthlyLimit * 100).round(),
      'month': FamilyFinance.date(DateTime.now()),
    });
    await scope.expenses.reload();
  }

  @override
  Future<void> deleteBudgetByCategory(String category) async {
    scope.requireWrite();
    final target = targets[category] ?? (scope: 'category', target: category);
    await scope.call('budget_delete', {
      'scope': target.scope,
      'target': target.target,
      'month': FamilyFinance.date(DateTime.now()),
    });
    await scope.expenses.reload();
  }

  @override
  Future<void> deleteBudget(int id) async {
    final budget = budgets.where((b) => b.id == id).firstOrNull;
    if (budget != null) await deleteBudgetByCategory(budget.category);
  }
}

class FamilyReminders extends ReminderProvider {
  FamilyReminders(this.scope);
  final FamilyAppScope scope;
  final Map<String, Map<String, dynamic>> _rawPayloads = {};

  @override
  void clearStateOnLogout() {
    _rawPayloads.clear();
    super.clearStateOnLogout();
  }

  @override
  Future<void> loadReminders() async {
    if (!scope.active) return;
    final generation = scope.generation;
    final rows = List<FamilyMap>.from(await scope.call('bills'));
    if (generation == scope.generation) {
      final rawById = <String, Map<String, dynamic>>{};
      final parsed = <PaymentReminder>[];
      for (final row in rows) {
        // Keep payload keys untouched (without overwriting `user_id` with
        // `author`) so `bill_pay`'s server-side payload immutability check passes.
        final raw = Map<String, dynamic>.from(row)..remove('author');
        final reminder = PaymentReminder.fromMap(raw);
        rawById[reminder.id] = raw;
        parsed.add(reminder);
      }
      _rawPayloads
        ..clear()
        ..addAll(rawById);
      replaceScopeReminders(parsed);
    }
  }

  Future<void> _save(PaymentReminder reminder) async {
    scope.requireWrite();
    final old = reminders.where((r) => r.id == reminder.id).firstOrNull;
    await scope.call('bill_save', {
      'id': reminder.id,
      'version': old?.updatedAt.millisecondsSinceEpoch ?? 0,
      'bill': reminder.toMap(),
    });
    await loadReminders();
  }

  @override
  Future<void> addReminder(PaymentReminder reminder) => _save(reminder);
  @override
  Future<void> updateReminder(PaymentReminder reminder) => _save(reminder);
  @override
  Future<void> deleteReminder(String id) async {
    scope.requireWrite();
    final old = reminders.firstWhere((r) => r.id == id);
    await scope.call('bill_delete', {
      'id': id,
      'version': old.updatedAt.millisecondsSinceEpoch,
    });
    await loadReminders();
  }

  @override
  Future<void> toggleReminderActive(String id) async {
    final old = reminders.firstWhere((r) => r.id == id);
    await _save(
      old.copyWith(isActive: !old.isActive, updatedAt: DateTime.now()),
    );
  }

  @override
  Future<PaymentReminder?> markAsPaid(
    String reminderId, {
    DateTime? paidDate,
    String? paymentMethod,
    double? paidAmount,
    ExpenseProvider? expenseProvider,
  }) async {
    scope.requireWrite();
    final old = reminders.firstWhere((r) => r.id == reminderId);
    final amount = paidAmount ?? old.amount;
    if (!amount.isFinite || amount <= 0 || amount > 9999999999.99) {
      throw ArgumentError.value(
        amount,
        'paidAmount',
        'Enter a valid payment amount',
      );
    }
    final now = paidDate ?? DateTime.now();
    final bumpedMs = DateTime.now().millisecondsSinceEpoch;
    final updatedAt = DateTime.fromMillisecondsSinceEpoch(
      bumpedMs > old.updatedAt.millisecondsSinceEpoch
          ? bumpedMs
          : old.updatedAt.millisecondsSinceEpoch + 1,
    );
    final updated = old.copyWith(
      lastPaidDate: now,
      isCompleted: old.frequency == ReminderFrequency.oneTime,
      nextDueDate: old.calculateNextCycleDate(),
      updatedAt: updatedAt,
    );
    final billPayload = <String, dynamic>{
      ...(_rawPayloads[old.id] ?? old.toMap()),
      'last_paid_date': updated.lastPaidDate?.millisecondsSinceEpoch,
      'next_due_date': updated.nextDueDate.millisecondsSinceEpoch,
      'is_completed': updated.isCompleted ? 1 : 0,
      'updated_at': updated.updatedAt.millisecondsSinceEpoch,
    };
    await scope.call('bill_pay', {
      'id': old.id,
      'version': old.updatedAt.millisecondsSinceEpoch,
      'occurrence': old.nextDueDate.millisecondsSinceEpoch.toString(),
      'day': FamilyFinance.date(now),
      'payment_method': paymentMethod ?? old.paymentMethod,
      if (old.amount == 0) 'paid_amount': amount,
      'occurred_at': now.toUtc().toIso8601String(),
      'bill': billPayload,
    });
    await scope.refresh();
    return updated;
  }

  @override
  Future<List<PaymentReminder>> checkAndTriggerDueAlerts() async => [];
}

class FamilySplits extends SplitProvider {
  FamilySplits(this.scope) : super(autoFetch: false);
  final FamilyAppScope scope;
  Set<String> _familyIds = {};
  @override
  List<SplitGroup> get groups =>
      super.groups.where((g) => _familyIds.contains(g.id)).toList();
  @override
  Future<void> loadGroups({bool isBackgroundRefresh = false}) async {
    if (!scope.active) return;
    final generation = scope.generation;
    final ids = Set<String>.from(await scope.call('groups'));
    if (generation != scope.generation) return;
    _familyIds = ids;
    final groups = await SplitService.instance.getGroupsByIds(
      _familyIds.toList(),
    );
    if (generation != scope.generation) return;
    replaceScopeGroups(groups);
    await Future.wait(groups.map((group) => super.loadGroupDetail(group.id)));
  }

  @override
  Future<SplitGroup> createGroup({
    required String name,
    String? description,
    String? imageUrl,
    required String createdByName,
    required List<String> memberNames,
  }) async {
    scope.requireWrite();
    final group = await super.createGroup(
      name: name,
      description: description,
      imageUrl: imageUrl,
      createdByName: createdByName,
      memberNames: memberNames,
    );
    await scope.call('group_link', {'group_id': group.id});
    _familyIds.add(group.id);
    notifyListeners();
    return group;
  }
}
