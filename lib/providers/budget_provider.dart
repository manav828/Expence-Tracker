import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/errors/error_handler.dart';
import '../models/budget.dart';
import '../models/expense.dart';
import '../services/database_service.dart';

class BudgetProgress {
  final Budget budget;
  final double spentThisMonth;
  final double remaining;
  final double percentage; // 0.0 to 100.0+
  final bool isOverspent;
  final bool isNearLimit; // 80% - 99.9%

  const BudgetProgress({
    required this.budget,
    required this.spentThisMonth,
    required this.remaining,
    required this.percentage,
    required this.isOverspent,
    required this.isNearLimit,
  });

  String get category => budget.category;
  double get limit => budget.monthlyLimit;

  double get progress {
    if (budget.monthlyLimit <= 0) {
      return spentThisMonth > 0 ? 1.0 : 0.0;
    }
    return (spentThisMonth / budget.monthlyLimit).clamp(0.0, 1.0);
  }
}

class BudgetProvider with ChangeNotifier {
  List<Budget> _budgets = [];
  bool _isLoading = false;
  String? _errorMessage;
  ({String category, String message})? _recentOverspendWarning;
  StreamSubscription<AuthState>? _authSub;
  String? _lastAuthUserId;
  int _sessionGeneration = 0;

  List<Budget> get budgets => _budgets;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String? get recentOverspendWarning => _recentOverspendWarning?.message;
  String? get recentOverspendCategory => _recentOverspendWarning?.category;

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  BudgetProvider({bool autoFetch = true}) {
    if (autoFetch) {
      fetchBudgets();
    }
    _initAuthListener(autoFetch: autoFetch);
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
            fetchBudgets();
          }
        }
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _sessionGeneration++;
    _authSub?.cancel();
    super.dispose();
  }

  void clearStateOnLogout() {
    _sessionGeneration++;
    _budgets = [];
    _recentOverspendWarning = null;
    _errorMessage = null;
    _isLoading = false;
    notifyListeners();
  }

  bool get canManageBudgets=>true;
  @protected
  void replaceScopeBudgets(List<Budget> rows) {
    _budgets=List.of(rows);
    notifyListeners();
  }

  @visibleForTesting
  void setBudgetsForTesting(List<Budget> list) {
    _budgets = List.from(list);
    notifyListeners();
  }

  void clearRecentWarning() {
    _recentOverspendWarning = null;
    notifyListeners();
  }

  Future<void> fetchBudgets() async {
    final generation = _sessionGeneration;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final budgets = await DatabaseService.instance.getBudgets();
      if (generation == _sessionGeneration) _budgets = budgets;
    } catch (e, st) {
      ErrorHandler.log('BudgetProvider.fetchBudgets', e, st);
      if (generation == _sessionGeneration) {
        _errorMessage = ErrorHandler.getUserMessage(e);
      }
    } finally {
      if (generation == _sessionGeneration) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> setBudget(String category, double monthlyLimit) async {
    final generation = _sessionGeneration;
    final updated = await DatabaseService.instance.setBudget(category, monthlyLimit);
    if (generation != _sessionGeneration) return;
    final idx = _budgets.indexWhere((b) => b.category == category);
    if (idx != -1) {
      _budgets[idx] = updated;
    } else {
      _budgets.add(updated);
      _budgets.sort((a, b) => a.category.compareTo(b.category));
    }
    notifyListeners();
  }

  Future<void> deleteBudget(int id) async {
    final generation = _sessionGeneration;
    await DatabaseService.instance.deleteBudget(id);
    if (generation != _sessionGeneration) return;
    _budgets.removeWhere((b) => b.id == id);
    notifyListeners();
  }

  Future<void> deleteBudgetByCategory(String category) async {
    final generation = _sessionGeneration;
    final target = category.trim().toLowerCase();
    await DatabaseService.instance.deleteBudgetByCategory(category);
    if (generation != _sessionGeneration) return;
    _budgets.removeWhere((b) => b.category.trim().toLowerCase() == target);
    notifyListeners();
  }

  Budget? getBudgetForCategory(String category) {
    final target = category.trim().toLowerCase();
    try {
      return _budgets.firstWhere((b) => b.category.trim().toLowerCase() == target);
    } catch (_) {
      return null;
    }
  }

  double getMonthlySpentForCategory(String category, List<Expense> expenses) {
    final now = DateTime.now();
    final target = category.trim().toLowerCase();
    return expenses.where((e) {
      final d = e.dateTime;
      return e.isExpense && e.category.trim().toLowerCase() == target && d.year == now.year && d.month == now.month;
    }).fold(0.0, (sum, item) => sum + item.amount);
  }

  BudgetProgress getProgressForBudget(Budget budget, List<Expense> expenses) {
    final spent = getMonthlySpentForCategory(budget.category, expenses);
    final limit = budget.monthlyLimit;
    final double percentage;
    if (limit <= 0) {
      percentage = spent > 0 ? 100.0 : 0.0;
    } else {
      percentage = double.parse(((spent / limit) * 100).toStringAsFixed(2));
    }
    final remaining = (limit - spent).clamp(-double.infinity, limit);
    final isOverspent = limit <= 0 ? spent > 0 : spent > limit;
    final isNearLimit = percentage >= 80.0 && !isOverspent;

    return BudgetProgress(
      budget: budget,
      spentThisMonth: spent,
      remaining: remaining,
      percentage: percentage,
      isOverspent: isOverspent,
      isNearLimit: isNearLimit,
    );
  }

  List<BudgetProgress> getAllBudgetProgress(List<Expense> expenses) {
    return _budgets.map((b) => getProgressForBudget(b, expenses)).toList();
  }

  List<BudgetProgress> getOverspentBudgets(List<Expense> expenses) {
    return getAllBudgetProgress(expenses).where((p) => p.isOverspent).toList();
  }

  double getTotalBudgetLimit() {
    return _budgets.fold(0.0, (sum, b) => sum + b.monthlyLimit);
  }

  double getTotalBudgetSpent(List<Expense> expenses) {
    final now = DateTime.now();
    final budgetedCategories = _budgets.map((b) => b.category.trim().toLowerCase()).toSet();
    return expenses.where((e) {
      final d = e.dateTime;
      return e.isExpense &&
          budgetedCategories.contains(e.category.trim().toLowerCase()) &&
          d.year == now.year &&
          d.month == now.month;
    }).fold(0.0, (sum, item) => sum + item.amount);
  }

  /// Checks whether adding an expense caused an overspending condition
  String? checkForOverspend(Expense newExpense, List<Expense> currentExpenses) {
    if (!newExpense.isExpense) return null;
    final budget = getBudgetForCategory(newExpense.category);
    if (budget == null) return null;

    final now = DateTime.now();
    final newExpDate = newExpense.dateTime;
    // Only applies to current month expenses
    if (newExpDate.year != now.year || newExpDate.month != now.month) return null;

    // Detect if newExpense has already been inserted into currentExpenses
    final targetCategory = newExpense.category.trim().toLowerCase();
    final alreadyIncluded = currentExpenses.any((e) =>
        identical(e, newExpense) ||
        (newExpense.id != null && e.id == newExpense.id) ||
        (e.createdAt == newExpense.createdAt &&
            e.amount == newExpense.amount &&
            e.category.trim().toLowerCase() == targetCategory));

    final currentCategorySpent = getMonthlySpentForCategory(newExpense.category, currentExpenses);
    final totalSpentWithNew = alreadyIncluded
        ? currentCategorySpent
        : currentCategorySpent + newExpense.amount;

    final isOver = budget.monthlyLimit <= 0 ? totalSpentWithNew > 0 : totalSpentWithNew > budget.monthlyLimit;
    if (isOver) {
      final excess = totalSpentWithNew - budget.monthlyLimit;
      final warning = '⚠️ Budget exceeded for ${budget.category}! Limit: ₹${budget.monthlyLimit.toStringAsFixed(0)} • Spent: ₹${totalSpentWithNew.toStringAsFixed(0)} (Over by ₹${excess.toStringAsFixed(0)})';
      _recentOverspendWarning = (category: budget.category, message: warning);
      notifyListeners();
      return warning;
    } else {
      // If no longer overspent, clear warning for this category
      if (recentOverspendCategory == budget.category) {
        _recentOverspendWarning = null;
        notifyListeners();
      }
    }
    return null;
  }

  /// Automatically clears any stale recent warning if that category is not currently overspent
  void clearRecentWarningIfResolved(List<Expense> expenses) {
    if (_recentOverspendWarning == null) return;
    final overspent = getOverspentBudgets(expenses);
    final isStillOverspent = overspent.any((p) => p.category == recentOverspendCategory);
    if (!isStillOverspent) {
      _recentOverspendWarning = null;
      notifyListeners();
    }
  }
}
