import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/errors/error_handler.dart';
import '../models/expense.dart';
import '../models/search_filter.dart';
import '../services/database_service.dart';
import '../services/google_sheets_service.dart';

class ExpenseProvider with ChangeNotifier {
  List<Expense> _expenses = [];
  bool _isLoading = false;
  String? _errorMessage;
  List<String> _categories = [];
  List<String> _incomeCategories = [];
  List<String> _paymentMethods = [];
  StreamSubscription<AuthState>? _authSub;
  String? _lastAuthUserId;

  List<Expense> get expenses => _expenses;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  /// Formats category and payment method names to Title Case by default
  /// while preserving already-uppercase acronyms such as UPI or EMI.
  static String formatDisplayName(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return trimmed;
    return trimmed.split(RegExp(r'\s+')).map((word) {
      if (word.isEmpty) return word;
      if (word.length > 1 && word == word.toUpperCase() && RegExp(r'^[A-Z0-9&/.-]+$').hasMatch(word)) {
        return word;
      }
      return '${word[0].toUpperCase()}${word.substring(1)}';
    }).join(' ');
  }

  static String categoryKey(String name) => formatDisplayName(name).toLowerCase();

  static Map<String, String> _categoryLabels(Iterable<String> names) {
    final labels = <String, String>{};
    for (final name in names) {
      final label = formatDisplayName(name);
      if (label.isNotEmpty) labels.putIfAbsent(label.toLowerCase(), () => label);
    }
    return labels;
  }

  Iterable<String> get _expenseCatalog =>
      _categories.isEmpty ? DatabaseService.defaultCategories : _categories;

  Iterable<String> get _incomeCatalog =>
      _incomeCategories.isEmpty ? DatabaseService.defaultIncomeCategories : _incomeCategories;

  List<String> get _allExpense => _categoryLabels([
    ..._expenseCatalog,
    ..._expenses.where((entry) => entry.isExpense).map((entry) => entry.category),
  ]).values.toList();

  List<String> get _allIncome => _categoryLabels([
    ..._incomeCatalog,
    ..._expenses.where((entry) => entry.isIncome).map((entry) => entry.category),
  ]).values.toList();

  String categoryLabel(String name, TransactionType type) {
    final catalog = type == TransactionType.income ? incomeCategories : categories;
    final key = categoryKey(name);
    return catalog.where((label) => categoryKey(label) == key).firstOrNull ??
        formatDisplayName(name);
  }

  List<Expense> _normalizeCategories(Iterable<Expense> rows) {
    final entries = rows.toList();
    final expense = _categoryLabels(_expenseCatalog);
    final income = _categoryLabels(_incomeCatalog);
    return entries.map((entry) {
      final labels = entry.isIncome ? income : expense;
      final label = labels.putIfAbsent(
        categoryKey(entry.category),
        () => formatDisplayName(entry.category),
      );
      return label == entry.category ? entry : entry.copyWith(category: label);
    }).toList();
  }

  List<String> get _allMethods {
    final raw = _paymentMethods.isNotEmpty
        ? _paymentMethods
        : List<String>.from(DatabaseService.defaultPaymentMethods);
    final list = <String>[];
    for (final p in raw) {
      final formatted = formatDisplayName(p);
      if (formatted.isNotEmpty && !list.any((x) => x.toLowerCase() == formatted.toLowerCase())) {
        list.add(formatted);
      }
    }
    return list;
  }

  final _disabled = <String>{};
  final _ranked = <String,List<String>>{};
  String get _pickerKey => 'picker.disabled.${_lastAuthUserId ?? "guest"}';

  @override
  void notifyListeners() {
    _ranked.clear();
    super.notifyListeners();
  }

  List<String> get categories => _visible('expense');
  List<String> get incomeCategories => _visible('income');
  List<String> get paymentMethods => _visible('payment');

  List<String> pickerOptions(String kind) => _ranked.putIfAbsent(kind, () {
    final items = kind == 'payment' ? _allMethods : kind == 'income' ? _allIncome : _allExpense;
    final counts = <String,int>{};
    for (final e in _expenses) {
      if (kind != 'payment' && (kind == 'income') != e.isIncome) continue;
      final key = categoryKey(kind == 'payment' ? e.paymentMethod : e.category);
      counts[key] = (counts[key] ?? 0) + 1;
    }
    final original = items.asMap().map((index, name) => MapEntry(name, index));
    items.sort((a,b) {
      final diff = (counts[categoryKey(b)] ?? 0).compareTo(counts[categoryKey(a)] ?? 0);
      return diff != 0 ? diff : original[a]!.compareTo(original[b]!);
    });
    return List.unmodifiable(items);
  });

  bool optionEnabled(String kind, String name) => !_disabled.contains('$kind:${categoryKey(name)}');

  List<String> _visible(String kind) {
    final all = pickerOptions(kind);
    final visible = all.where((v) => optionEnabled(kind,v)).toList();
    return visible.isEmpty ? all.take(1).toList() : visible;
  }

  Future<void> loadPickerSettings() async {
    final key = _pickerKey;
    final prefs = await SharedPreferences.getInstance();
    if (key != _pickerKey) return;
    _disabled..clear()..addAll(List<String>.from(jsonDecode(prefs.getString(key) ?? '[]')));
    await prefs.setString('picker.active', key);
  }

  Future<bool> setOptionEnabled(String kind, String name, bool enabled) async {
    final id = '$kind:${categoryKey(name)}';
    if (!enabled && _visible(kind).length <= 1) return false;
    final key = _pickerKey;
    final prefs = await SharedPreferences.getInstance();
    if (key != _pickerKey) return false;
    if (enabled) {
      _disabled.remove(id);
    } else {
      _disabled.add(id);
    }
    notifyListeners();
    return prefs.setString(key,jsonEncode(_disabled.toList()));
  }

  Future<void> _moveVisibility(String kind, String oldName, [String? newName]) async {
    if (!_disabled.remove('$kind:${categoryKey(oldName)}')) return;
    if (newName != null) _disabled.add('$kind:${categoryKey(newName)}');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pickerKey, jsonEncode(_disabled.toList()));
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  ExpenseProvider({bool autoFetch = true}) {
    _initAuthListener(autoFetch: autoFetch);
    if (autoFetch) {
      fetchExpenses();
    }
  }

  void _initAuthListener({required bool autoFetch}) {
    try {
      _lastAuthUserId = Supabase.instance.client.auth.currentUser?.id;
      _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
        final event = data.event;
        if (event == AuthChangeEvent.signedOut) {
          _lastAuthUserId = null;
          clearStateOnLogout();
        } else if (event == AuthChangeEvent.signedIn ||
            event == AuthChangeEvent.tokenRefreshed ||
            event == AuthChangeEvent.initialSession ||
            event == AuthChangeEvent.userUpdated) {
          final uid = data.session?.user.id;
          if (!autoFetch && event == AuthChangeEvent.initialSession) return;
          if (uid != _lastAuthUserId) {
            _lastAuthUserId = uid;
            clearStateOnLogout();
            fetchExpenses();
          }
        }
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  void clearStateOnLogout() {
    _disabled.clear();
    _expenses = [];
    _categories = [];
    _incomeCategories = [];
    _paymentMethods = [];
    _errorMessage = null;
    _isLoading = false;
    notifyListeners();
  }

  @protected
  void replaceScopeExpenses(List<Expense> rows) {
    _expenses=List.of(rows);
    notifyListeners();
  }

  @visibleForTesting
  void setExpensesForTesting(List<Expense> list, {List<String>? categories, List<String>? paymentMethods, List<String>? incomeCategories}) {
    if (categories != null) {
      _categories = List.from(categories);
    }
    if (paymentMethods != null) {
      _paymentMethods = List.from(paymentMethods);
    }
    if (incomeCategories != null) {
      _incomeCategories = List.from(incomeCategories);
    }
    _expenses = _normalizeCategories(list);
    notifyListeners();
  }

  @visibleForTesting
  void setIsLoadingForTesting(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }

  Future<void> fetchExpenses({
    bool showLoading = true,
    bool forceCloudRefresh = false,
  }) async {
    // 1. FAST PATH: Instant local retrieval (<5ms) to prevent empty / 0-data flash
    try {
      await loadPickerSettings();
      final local = await DatabaseService.instance.getLocalExpenses();
      final localCats = await DatabaseService.instance.getCategories();
      final localIncCats = await DatabaseService.instance.getIncomeCategories();
      final localPms = await DatabaseService.instance.getPaymentMethods();

      if (local.isNotEmpty || localCats.isNotEmpty || localIncCats.isNotEmpty) {
        _categories = localCats;
        _incomeCategories = localIncCats;
        _expenses = _normalizeCategories(local);
        _paymentMethods = localPms;
        _isLoading = false;
        notifyListeners(); // Immediate render! Real data displays instantly.
      } else if (showLoading && _expenses.isEmpty) {
        _isLoading = true;
        _errorMessage = null;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Instant local load error in fetchExpenses: $e');
    }

    // 2. LOCAL-FIRST HYDRATION PATH: Only hits Supabase if user opted into Cloud
    //    and local cache is unhydrated (or user explicitly requested a cloud sync).
    try {
      final allExpenses = await DatabaseService.instance.getAllExpenses(
        forceCloudRefresh: forceCloudRefresh,
      );
      final allCats = await DatabaseService.instance.getCategories();
      final allIncCats = await DatabaseService.instance.getIncomeCategories();
      final allPms = await DatabaseService.instance.getPaymentMethods();

      for (final e in allExpenses) {
        final cat = e.category.trim();
        if (cat.isNotEmpty) {
          if (e.isIncome && !allIncCats.any((c) => c.toLowerCase() == cat.toLowerCase())) {
            allIncCats.add(cat);
            DatabaseService.instance.addIncomeCategory(cat);
          } else if (e.isExpense && !allCats.any((c) => c.toLowerCase() == cat.toLowerCase())) {
            allCats.add(cat);
            DatabaseService.instance.addCategory(cat);
          }
        }
      }

      _categories = allCats;
      _incomeCategories = allIncCats;
      _expenses = _normalizeCategories(allExpenses);
      _paymentMethods = allPms;
      _errorMessage = null;

      // If user selected Weekly / 2-Weekly / Monthly Cloud Backup, check due schedule silently
      if (!forceCloudRefresh &&
          await DatabaseService.instance.runScheduledBackupIfDue()) {
        _expenses = _normalizeCategories(await DatabaseService.instance.getLocalExpenses());
      }
    } catch (e, st) {
      ErrorHandler.log('ExpenseProvider.fetchExpenses', e, st);
      _errorMessage = ErrorHandler.getUserMessage(e);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Called on app foreground resume: reloads local SQLite (picks up background
  /// SMS / QuickAdd inserts) without querying Supabase unless a scheduled backup is due.
  Future<void> syncLocalOnResume() async {
    try {
      final local = await DatabaseService.instance.getLocalExpenses();
      final localCats = await DatabaseService.instance.getCategories();
      final localIncCats = await DatabaseService.instance.getIncomeCategories();
      final localPms = await DatabaseService.instance.getPaymentMethods();

      _categories = localCats;
      _incomeCategories = localIncCats;
      _expenses = _normalizeCategories(local);
      _paymentMethods = localPms;
      notifyListeners();

      final ranBackup = await DatabaseService.instance.runScheduledBackupIfDue();
      if (ranBackup) {
        _expenses = _normalizeCategories(await DatabaseService.instance.getLocalExpenses());
        notifyListeners();
      }
    } catch (e) {
      debugPrint('syncLocalOnResume error: $e');
    }
  }

  /// Explicit pull-to-refresh or manual backup/restore action.
  Future<void> refreshFromPull() async {
    try {
      await fetchExpenses(
        showLoading: false,
        forceCloudRefresh: true,
      ).timeout(const Duration(seconds: 8));
    } catch (e) {
      debugPrint('refreshFromPull timed out or failed: $e');
    }
  }

  Future<void> reloadForStorageMode() async {
    await fetchExpenses();
  }

  Future<int> syncAndReconcileCloud() async {
    final count = await DatabaseService.instance.syncAndReconcileCloud();
    await fetchExpenses(showLoading: false);
    return count;
  }

  Future<int> syncLocalToCloud() async {
    final count = await DatabaseService.instance.syncLocalToCloud();
    await fetchExpenses();
    return count;
  }

  Future<int> syncCloudToLocal() async {
    final count = await DatabaseService.instance.syncCloudToLocal();
    await fetchExpenses();
    return count;
  }

  Future<void> addCategory(String name) async {
    await DatabaseService.instance.addCategory(name);
    _categories = await DatabaseService.instance.getCategories();
    notifyListeners();
  }

  Future<void> updateCategory(String oldName, String newName) async {
    await DatabaseService.instance.updateCategory(oldName, newName);
    await _moveVisibility('expense', oldName, newName);
    _categories = await DatabaseService.instance.getCategories();
    _expenses = _normalizeCategories(await DatabaseService.instance.getAllExpenses());
    notifyListeners();
  }

  Future<void> deleteCategory(String name) async {
    await DatabaseService.instance.deleteCategory(name);
    await _moveVisibility('expense', name);
    _categories = await DatabaseService.instance.getCategories();
    notifyListeners();
  }

  // --- Income Category CRUD ---
  Future<void> addIncomeCategory(String name) async {
    await DatabaseService.instance.addIncomeCategory(name);
    _incomeCategories = await DatabaseService.instance.getIncomeCategories();
    notifyListeners();
  }

  Future<void> updateIncomeCategory(String oldName, String newName) async {
    await DatabaseService.instance.updateIncomeCategory(oldName, newName);
    await _moveVisibility('income', oldName, newName);
    _incomeCategories = await DatabaseService.instance.getIncomeCategories();
    _expenses = _normalizeCategories(await DatabaseService.instance.getAllExpenses());
    notifyListeners();
  }

  Future<void> deleteIncomeCategory(String name) async {
    await DatabaseService.instance.deleteIncomeCategory(name);
    await _moveVisibility('income', name);
    _incomeCategories = await DatabaseService.instance.getIncomeCategories();
    notifyListeners();
  }

  Future<void> addPaymentMethod(String name) async {
    await DatabaseService.instance.addPaymentMethod(name);
    _paymentMethods = await DatabaseService.instance.getPaymentMethods();
    notifyListeners();
  }

  Future<void> updatePaymentMethod(String oldName, String newName) async {
    await DatabaseService.instance.updatePaymentMethod(oldName, newName);
    await _moveVisibility('payment', oldName, newName);
    _paymentMethods = await DatabaseService.instance.getPaymentMethods();
    _expenses = _normalizeCategories(await DatabaseService.instance.getAllExpenses());
    notifyListeners();
  }

  Future<void> deletePaymentMethod(String name) async {
    await DatabaseService.instance.deletePaymentMethod(name);
    await _moveVisibility('payment', name);
    _paymentMethods = await DatabaseService.instance.getPaymentMethods();
    notifyListeners();
  }

  int getCategoryUsageCount(String category) {
    final lower = category.toLowerCase().trim();
    return _expenses.where((e) => e.isExpense && e.category.toLowerCase().trim() == lower).length;
  }

  int getIncomeCategoryUsageCount(String category) {
    final lower = category.toLowerCase().trim();
    return _expenses.where((e) => e.isIncome && e.category.toLowerCase().trim() == lower).length;
  }

  int getPaymentMethodUsageCount(String method) {
    final lower = method.toLowerCase().trim();
    return _expenses.where((e) => e.paymentMethod.toLowerCase().trim() == lower).length;
  }

  List<String> getSortedCategories({bool mostUsedFirst = true}) {
    final list = List<String>.from(categories);
    final countMap = <String, int>{};
    for (var c in list) {
      countMap[c] = getCategoryUsageCount(c);
    }
    list.sort((a, b) {
      final countA = countMap[a] ?? 0;
      final countB = countMap[b] ?? 0;
      if (mostUsedFirst) {
        final diff = countB.compareTo(countA);
        return diff != 0 ? diff : a.toLowerCase().compareTo(b.toLowerCase());
      } else {
        final diff = countA.compareTo(countB);
        return diff != 0 ? diff : a.toLowerCase().compareTo(b.toLowerCase());
      }
    });
    return list;
  }

  List<String> getSortedIncomeCategories({bool mostUsedFirst = true}) {
    final list = List<String>.from(incomeCategories);
    final countMap = <String, int>{};
    for (var c in list) {
      countMap[c] = getIncomeCategoryUsageCount(c);
    }
    list.sort((a, b) {
      final countA = countMap[a] ?? 0;
      final countB = countMap[b] ?? 0;
      if (mostUsedFirst) {
        final diff = countB.compareTo(countA);
        return diff != 0 ? diff : a.toLowerCase().compareTo(b.toLowerCase());
      } else {
        final diff = countA.compareTo(countB);
        return diff != 0 ? diff : a.toLowerCase().compareTo(b.toLowerCase());
      }
    });
    return list;
  }

  List<String> getSortedPaymentMethods({bool mostUsedFirst = true}) {
    final list = List<String>.from(paymentMethods);
    final countMap = <String, int>{};
    for (var m in list) {
      countMap[m] = getPaymentMethodUsageCount(m);
    }
    list.sort((a, b) {
      final countA = countMap[a] ?? 0;
      final countB = countMap[b] ?? 0;
      if (mostUsedFirst) {
        final diff = countB.compareTo(countA);
        return diff != 0 ? diff : a.toLowerCase().compareTo(b.toLowerCase());
      } else {
        final diff = countA.compareTo(countB);
        return diff != 0 ? diff : a.toLowerCase().compareTo(b.toLowerCase());
      }
    });
    return list;
  }

  static const MethodChannel _widgetChannel = MethodChannel('com.manav.expense/widget');

  void _notifyWidgetUpdate() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        _widgetChannel.invokeMethod('updateWidget');
      } catch (_) {}
    }
  }

  /// Shared scopes can supply bounded summaries separately from ledger pages.
  bool get isFamilyScope => false;
  bool canEditExpense(Expense expense) => true;
  String? ownerLabel(Expense expense) => null;
  List<Expense> get analysisExpenses => expenses;
  List<Expense> get budgetExpenses => analysisExpenses;
  List<Expense> analysisForRange(DateTime start, DateTime end) =>
      analysisExpenses.where((e) => !e.dateTime.isBefore(start) && !e.dateTime.isAfter(end)).toList();
  Future<void> loadAnalysisRange(DateTime start, DateTime end) async {}
  bool get hasMoreLedger => false;
  Future<void> loadMoreLedger() async {}
  Future<void> loadLedgerForDate(DateTime date) async {}
  bool hasMoreForDate(DateTime date)=>false;
  Future<void> loadMoreForDate(DateTime date) async {}
  Future<void> prepareHome() async {}
  Future<List<Expense>> expensesForExport() async=>expenses;
  String? get scopeNotice => null;

  Future<void> addExpense(Expense expense, {bool? familyHidden, String? splitPayment}) async {
    final label = categoryLabel(expense.category, expense.type);
    final enriched = expense.copyWith(
      category: label,
      familyHidden: familyHidden ?? expense.familyHidden,
      splitPaymentId: splitPayment ?? expense.splitPaymentId,
    );
    final newExpense = await DatabaseService.instance.insertExpense(enriched);
    _publishInserted(newExpense);
  }

  Future<Expense?> addBankDebit(
    Expense expense,
    String owner,
    Duration window, {
    String? reference,
    bool confirmed = false,
  }) async {
    final saved = await DatabaseService.instance.insertBankDebit(
      expense.copyWith(category: categoryLabel(expense.category, expense.type)),
      owner, window, reference: reference, confirmed: confirmed,
    );
    if (saved != null) _publishInserted(saved);
    return saved;
  }

  void _publishInserted(Expense newExpense) {
    _expenses.insert(0, newExpense);

    // Maintain descending date order
    _expenses.sort((a, b) => b.expenseDate.compareTo(a.expenseDate));
    notifyListeners();
    _notifyWidgetUpdate();

    // Trigger cloud sync in background
    GoogleSheetsService.instance.syncExpenseIfEnabled(newExpense);
  }

  Future<Map<String, dynamic>> syncAllToGoogleSheets() async {
    return await GoogleSheetsService.instance.syncAllExpenses(_expenses);
  }

  Future<void> updateExpense(Expense expense, {bool? familyHidden, String? splitPayment}) async {
    expense = expense.copyWith(
      category: categoryLabel(expense.category, expense.type),
      familyHidden: familyHidden ?? expense.familyHidden,
      splitPaymentId: splitPayment ?? expense.splitPaymentId,
    );
    await DatabaseService.instance.updateExpense(expense);
    final index = _expenses.indexWhere((e) => e.id == expense.id || e.createdAt == expense.createdAt);
    if (index != -1) {
      _expenses[index] = expense;
      _expenses.sort((a, b) => b.expenseDate.compareTo(a.expenseDate));
      notifyListeners();
      _notifyWidgetUpdate();
    }
  }

  Future<void> deleteExpense(int id, {int? createdAt}) async {
    int? resolvedCreatedAt = createdAt;
    if (resolvedCreatedAt == null) {
      for (final e in _expenses) {
        if (e.id == id) {
          resolvedCreatedAt = e.createdAt;
          break;
        }
      }
    }
    await DatabaseService.instance.deleteExpense(
      id,
      createdAt: resolvedCreatedAt,
    );
    _expenses.removeWhere(
      (e) =>
          e.id == id ||
          (resolvedCreatedAt != null && e.createdAt == resolvedCreatedAt),
    );
    notifyListeners();
    _notifyWidgetUpdate();
  }

  Future<void> clearAll() async {
    await DatabaseService.instance.clearAllExpenses();
    _expenses.clear();
    notifyListeners();
    _notifyWidgetUpdate();
  }

  // --- Default Income Categories Reference ---
  static List<String> get defaultIncomeCategories => DatabaseService.defaultIncomeCategories;

  // --- Analytics & Financial Helpers ---

  double get totalExpenses {
    return _expenses.where((e) => e.isExpense).fold(0.0, (sum, item) => sum + item.amount);
  }

  double get totalIncome {
    return _expenses.where((e) => e.isIncome).fold(0.0, (sum, item) => sum + item.amount);
  }

  double get netSavings => totalIncome - totalExpenses;

  double get savingsRate {
    final income = totalIncome;
    final expenses = totalExpenses;
    if (income <= 0) return 0.0;
    final rate = ((income - expenses) / income) * 100.0;
    return rate.clamp(0.0, 100.0);
  }

  Map<String, double> get categoryTotals {
    final map = <String, double>{};
    for (var e in _expenses.where((e) => e.isExpense)) {
      map[e.category] = (map[e.category] ?? 0.0) + e.amount;
    }
    return map;
  }

  Map<String, double> get incomeCategoryTotals {
    final map = <String, double>{};
    for (var e in _expenses.where((e) => e.isIncome)) {
      map[e.category] = (map[e.category] ?? 0.0) + e.amount;
    }
    return map;
  }

  Map<String, double> get categoryTotalsThisMonth {
    final now = DateTime.now();
    final map = <String, double>{};
    for (var e in _expenses.where((e) => e.isExpense)) {
      final d = e.dateTime;
      if (d.year == now.year && d.month == now.month) {
        map[e.category] = (map[e.category] ?? 0.0) + e.amount;
      }
    }
    return map;
  }

  Map<String, double> get incomeCategoryTotalsThisMonth {
    final now = DateTime.now();
    final map = <String, double>{};
    for (var e in _expenses.where((e) => e.isIncome)) {
      final d = e.dateTime;
      if (d.year == now.year && d.month == now.month) {
        map[e.category] = (map[e.category] ?? 0.0) + e.amount;
      }
    }
    return map;
  }

  double get expensesThisMonth {
    final now = DateTime.now();
    return _expenses.where((e) {
      final d = e.dateTime;
      return e.isExpense && d.year == now.year && d.month == now.month;
    }).fold(0.0, (sum, item) => sum + item.amount);
  }

  double get incomeThisMonth {
    final now = DateTime.now();
    return _expenses.where((e) {
      final d = e.dateTime;
      return e.isIncome && d.year == now.year && d.month == now.month;
    }).fold(0.0, (sum, item) => sum + item.amount);
  }

  double get netSavingsThisMonth => incomeThisMonth - expensesThisMonth;

  double get savingsRateThisMonth {
    final income = incomeThisMonth;
    final expenses = expensesThisMonth;
    if (income <= 0) return 0.0;
    final rate = ((income - expenses) / income) * 100.0;
    return rate.clamp(0.0, 100.0);
  }

  double get expensesThisWeek {
    final now = DateTime.now();
    final weekAgo = now.subtract(const Duration(days: 7));
    return _expenses
        .where((e) => e.isExpense && e.dateTime.isAfter(weekAgo))
        .fold(0.0, (sum, item) => sum + item.amount);
  }

  double get incomeThisWeek {
    final now = DateTime.now();
    final weekAgo = now.subtract(const Duration(days: 7));
    return _expenses
        .where((e) => e.isIncome && e.dateTime.isAfter(weekAgo))
        .fold(0.0, (sum, item) => sum + item.amount);
  }

  double get expensesToday {
    final now = DateTime.now();
    return _expenses.where((e) {
      final d = e.dateTime;
      return e.isExpense && d.year == now.year && d.month == now.month && d.day == now.day;
    }).fold(0.0, (sum, item) => sum + item.amount);
  }

  double get incomeToday {
    final now = DateTime.now();
    return _expenses.where((e) {
      final d = e.dateTime;
      return e.isIncome && d.year == now.year && d.month == now.month && d.day == now.day;
    }).fold(0.0, (sum, item) => sum + item.amount);
  }

  List<double> getWeeklySpendByDay() {
    final now = DateTime.now();
    // Monday of current week
    final monday = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
    final result = List<double>.filled(7, 0.0);
    for (var e in _expenses.where((e) => e.isExpense)) {
      final d = DateTime(e.dateTime.year, e.dateTime.month, e.dateTime.day);
      final diff = d.difference(monday).inDays;
      if (diff >= 0 && diff < 7) {
        result[diff] += e.amount;
      }
    }
    return result;
  }

  Map<int, double> getDailyTotalsForMonth(int year, int month) {
    final map = <int, double>{};
    for (var e in _expenses.where((e) => e.isExpense)) {
      final d = e.dateTime;
      if (d.year == year && d.month == month) {
        map[d.day] = (map[d.day] ?? 0.0) + e.amount;
      }
    }
    return map;
  }

  List<Expense> getExpensesForMonth(dynamic yearOrDate, [int? month]) {
    final int targetYear;
    final int targetMonth;
    if (yearOrDate is DateTime) {
      targetYear = yearOrDate.year;
      targetMonth = yearOrDate.month;
    } else if (yearOrDate is int && month != null) {
      targetYear = yearOrDate;
      targetMonth = month;
    } else {
      final now = DateTime.now();
      targetYear = now.year;
      targetMonth = now.month;
    }

    return _expenses.where((e) {
      final d = e.dateTime;
      return e.isExpense && d.year == targetYear && d.month == targetMonth;
    }).toList();
  }

  double getTotalExpensesForMonth(int year, int month) {
    double sum = 0.0;
    for (var e in _expenses.where((e) => e.isExpense)) {
      final d = e.dateTime;
      if (d.year == year && d.month == month) {
        sum += e.amount;
      }
    }
    return sum;
  }

  double getTotalIncomeForMonth(int year, int month) {
    double sum = 0.0;
    for (var e in _expenses.where((e) => e.isIncome)) {
      final d = e.dateTime;
      if (d.year == year && d.month == month) {
        sum += e.amount;
      }
    }
    return sum;
  }

  Map<String, double> getCategoryTotalsForMonth(int year, int month) {
    final map = <String, double>{};
    for (var e in _expenses.where((e) => e.isExpense)) {
      final d = e.dateTime;
      if (d.year == year && d.month == month) {
        map[e.category] = (map[e.category] ?? 0.0) + e.amount;
      }
    }
    return map;
  }

  Map<String, double> getIncomeCategoryTotalsForMonth(int year, int month) {
    final map = <String, double>{};
    for (var e in _expenses.where((e) => e.isIncome)) {
      final d = e.dateTime;
      if (d.year == year && d.month == month) {
        map[e.category] = (map[e.category] ?? 0.0) + e.amount;
      }
    }
    return map;
  }

  List<Expense> getExpensesForDate(DateTime date) {
    return _expenses.where((e) {
      final d = e.dateTime;
      return d.year == date.year && d.month == date.month && d.day == date.day;
    }).toList();
  }

  /// Advanced Search & Filtering engine
  List<Expense> searchExpenses(SearchFilter filter) {
    final now = DateTime.now();
    DateTime? filterStart;
    DateTime? filterEnd;

    switch (filter.datePreset) {
      case DateRangePreset.all:
        break;
      case DateRangePreset.today:
        filterStart = DateTime(now.year, now.month, now.day, 0, 0, 0);
        filterEnd = DateTime(now.year, now.month, now.day, 23, 59, 59, 999);
        break;
      case DateRangePreset.thisWeek:
        final monday = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
        final sunday = monday.add(const Duration(days: 6));
        filterStart = DateTime(monday.year, monday.month, monday.day, 0, 0, 0);
        filterEnd = DateTime(sunday.year, sunday.month, sunday.day, 23, 59, 59, 999);
        break;
      case DateRangePreset.thisMonth:
        filterStart = DateTime(now.year, now.month, 1, 0, 0, 0);
        filterEnd = DateTime(now.year, now.month + 1, 0, 23, 59, 59, 999);
        break;
      case DateRangePreset.last30Days:
        final startDay = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 29));
        filterStart = DateTime(startDay.year, startDay.month, startDay.day, 0, 0, 0);
        filterEnd = DateTime(now.year, now.month, now.day, 23, 59, 59, 999);
        break;
      case DateRangePreset.custom:
        if (filter.customStartDate != null) {
          filterStart = DateTime(
            filter.customStartDate!.year,
            filter.customStartDate!.month,
            filter.customStartDate!.day,
            0,
            0,
            0,
          );
        }
        if (filter.customEndDate != null) {
          filterEnd = DateTime(
            filter.customEndDate!.year,
            filter.customEndDate!.month,
            filter.customEndDate!.day,
            23,
            59,
            59,
            999,
          );
        }
        break;
    }

    final query = filter.query.trim().toLowerCase();

    final results = expenses.where((e) {
      // 1. Full-text search
      if (query.isNotEmpty) {
        final matchesCategory = e.category.toLowerCase().contains(query);
        final matchesComment = e.comment?.toLowerCase().contains(query) ?? false;
        final matchesPayment = e.paymentMethod.toLowerCase().contains(query);
        final matchesAmount = e.amount.toString().contains(query);
        if (!matchesCategory && !matchesComment && !matchesPayment && !matchesAmount) {
          return false;
        }
      }

      // 2. Date filtering
      if (filterStart != null && e.dateTime.isBefore(filterStart)) {
        return false;
      }
      if (filterEnd != null && e.dateTime.isAfter(filterEnd)) {
        return false;
      }

      // 3. Category filtering
      if (filter.categories.isNotEmpty && !filter.categories.contains(e.category)) {
        return false;
      }

      // 4. Payment method filtering
      if (filter.paymentMethods.isNotEmpty && !filter.paymentMethods.contains(e.paymentMethod)) {
        return false;
      }

      // 5. Amount range filtering
      if (filter.minAmount != null && e.amount < filter.minAmount!) {
        return false;
      }
      if (filter.maxAmount != null && e.amount > filter.maxAmount!) {
        return false;
      }

      // 6. Transaction type filtering
      if ((filter.type == TransactionType.expense && !e.isExpense) || (filter.type == TransactionType.income && !e.isIncome)) {
        return false;
      }

      return true;
    }).toList();

    // Sorting
    switch (filter.sortBy) {
      case ExpenseSortOption.dateDesc:
        results.sort((a, b) => b.expenseDate.compareTo(a.expenseDate));
        break;
      case ExpenseSortOption.dateAsc:
        results.sort((a, b) => a.expenseDate.compareTo(b.expenseDate));
        break;
      case ExpenseSortOption.amountDesc:
        results.sort((a, b) => b.amount.compareTo(a.amount));
        break;
      case ExpenseSortOption.amountAsc:
        results.sort((a, b) => a.amount.compareTo(b.amount));
        break;
    }

    return results;
  }

  // --- Category Detail Helpers ---

  /// Get expenses for a specific category within a date range
  List<Expense> getExpensesForCategory(String category, DateTime start, DateTime end) {
    final lower = category.toLowerCase().trim();
    return _expenses.where((e) {
      if (e.category.toLowerCase().trim() != lower) return false;
      final d = e.dateTime;
      return e.isExpense && !d.isBefore(start) && !d.isAfter(end);
    }).toList()
      ..sort((a, b) => b.expenseDate.compareTo(a.expenseDate));
  }

  /// Daily totals for a category in a specific month → {day: total}
  Map<int, double> getCategoryDailyTotals(String category, int year, int month) {
    final lower = category.toLowerCase().trim();
    final map = <int, double>{};
    for (var e in _expenses.where((e) => e.isExpense)) {
      final d = e.dateTime;
      if (e.category.toLowerCase().trim() == lower && d.year == year && d.month == month) {
        map[d.day] = (map[d.day] ?? 0.0) + e.amount;
      }
    }
    return map;
  }

  /// Weekly totals for a category (current week, Mon=0 .. Sun=6)
  List<double> getCategoryWeeklyTotals(String category) {
    final lower = category.toLowerCase().trim();
    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
    final result = List<double>.filled(7, 0.0);
    for (var e in _expenses.where((e) => e.isExpense)) {
      if (e.category.toLowerCase().trim() != lower) continue;
      final d = DateTime(e.dateTime.year, e.dateTime.month, e.dateTime.day);
      final diff = d.difference(monday).inDays;
      if (diff >= 0 && diff < 7) {
        result[diff] += e.amount;
      }
    }
    return result;
  }

  /// Monthly totals for a category in a year → {month: total}
  Map<int, double> getCategoryMonthlyTotals(String category, int year) {
    final lower = category.toLowerCase().trim();
    final map = <int, double>{};
    for (var e in _expenses.where((e) => e.isExpense)) {
      final d = e.dateTime;
      if (e.category.toLowerCase().trim() == lower && d.year == year) {
        map[d.month] = (map[d.month] ?? 0.0) + e.amount;
      }
    }
    return map;
  }

  /// Totals for a category over the last N months → {monthOffset: total}
  /// monthOffset 0 = current month, 1 = last month, 2 = two months ago
  Map<int, double> getCategoryRecentMonthsTotals(String category, int monthCount) {
    final lower = category.toLowerCase().trim();
    final now = DateTime.now();
    final map = <int, double>{};
    for (int i = 0; i < monthCount; i++) {
      final target = DateTime(now.year, now.month - i, 1);
      double total = 0.0;
      for (var e in _expenses.where((e) => e.isExpense)) {
        final d = e.dateTime;
        if (e.category.toLowerCase().trim() == lower && d.year == target.year && d.month == target.month) {
          total += e.amount;
        }
      }
      map[i] = total;
    }
    return map;
  }
}
