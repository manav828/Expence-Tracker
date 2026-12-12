import 'dart:async';
import 'dart:math' as math;
import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import '../core/theme/app_colors.dart';
import '../core/utils/responsive.dart';
import '../widgets/common/responsive_layout.dart';
import '../widgets/family_member_controls.dart';
import '../providers/expense_provider.dart';
import '../models/expense.dart';
import '../services/membership_access.dart';
import '../services/mobile_ads_service.dart';
import '../services/auth_service.dart';
import '../widgets/breakdown_ad_footer.dart';
import '../widgets/add_expense_sheet.dart';
import '../utils/category_icons.dart';
import '../utils/haptics.dart';

class AnalyticsScreen extends StatefulWidget {
  final String initialViewMode;
  final ValueNotifier<String>? viewModeNotifier;

  const AnalyticsScreen({
    super.key,
    this.initialViewMode = 'list',
    this.viewModeNotifier,
  });

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  // --- View Mode: 'list' (Ledger), 'calendar' (Calendar Grid), or 'chart' (Breakdown) ---
  late String _viewMode;

  // --- Date Range State ---
  late DateTimeRange _dateRange;

  // Specific Day Filter (if user picks a single date via picker)
  DateTime? _selectedSpecificDate;

  // Selected Day within Calendar View
  int? _selectedCalendarDay;

  // --- Filter & Search State ---
  String? _familyRangeKey;
  String? _familyDayKey;
  bool _familyLoading = false;
  String? _familyError;
  String _searchQuery = '';
  String? _selectedCategoryFilter;
  TransactionType? _selectedCategoryType;
  String? _selectedPaymentFilter;
  String _sortBy = 'date_desc';
  bool _isExpenseBreakdownExpanded = true;
  bool _isIncomeBreakdownExpanded = true;
  String? _selectedExpenseSliceCategory;
  String? _selectedIncomeSliceCategory;

  final TextEditingController _searchController = TextEditingController();

  static const List<Color> _palette = [
    AppColors.primary,
    Color(0xFF426F8C),
    Color(0xFF587986),
    Color(0xFF6289A1),
    Color(0xFFF43F5E),
    Color(0xFFC66737),
    Color(0xFF89A264),
    Color(0xFFAC6981),
    Color(0xFFEC4899),
  ];

  static Color _getCategoryColor(String category) {
    final lower = category.toLowerCase();
    if (lower.contains('food') ||
        lower.contains('restaurant') ||
        lower.contains('dining')) {
      return const Color(0xFFC66737);
    } else if (lower.contains('transport') ||
        lower.contains('fuel') ||
        lower.contains('cab')) {
      return const Color(0xFF587986);
    } else if (lower.contains('shop') || lower.contains('cloth')) {
      return const Color(0xFFEC4899);
    } else if (lower.contains('bill') ||
        lower.contains('utilit') ||
        lower.contains('recharge')) {
      return const Color(0xFF426F8C);
    } else if (lower.contains('entertain') ||
        lower.contains('stream') ||
        lower.contains('movie')) {
      return const Color(0xFFAC6981);
    } else if (lower.contains('health') ||
        lower.contains('fitness') ||
        lower.contains('gym')) {
      return const Color(0xFF89A264);
    } else if (lower.contains('grocer')) {
      return AppColors.primary;
    }
    final hash = category.codeUnits.fold(0, (sum, c) => sum + c);
    return _palette[hash % _palette.length];
  }

  @override
  void initState() {
    super.initState();
    _viewMode = widget.viewModeNotifier?.value ?? widget.initialViewMode;
    widget.viewModeNotifier?.addListener(_onExternalViewModeChanged);
    _setDateRangePreset('This Month', notify: false);
    _selectedCalendarDay = DateTime.now().day;
  }

  void _onExternalViewModeChanged() {
    final nextMode = widget.viewModeNotifier?.value;
    if (nextMode != null && nextMode != _viewMode && mounted) {
      _setViewMode(nextMode);
    }
  }

  void _setViewMode(String mode) async {
    if (mode == 'calendar' &&
        (!await MembershipAccess.allowPlus(context, 'Spending calendar') ||
            !mounted))
      return;
    setState(() => _viewMode = mode);
    if (widget.viewModeNotifier != null &&
        widget.viewModeNotifier!.value != mode) {
      widget.viewModeNotifier!.value = mode;
    }
  }

  @override
  void dispose() {
    widget.viewModeNotifier?.removeListener(_onExternalViewModeChanged);
    _searchController.dispose();
    super.dispose();
  }

  void _setDateRangePreset(String preset, {bool notify = true}) {
    if (preset == 'Custom') {
      _pickCustomDateOrRange(context);
      return;
    }

    final now = DateTime.now();
    DateTime start;
    DateTime end;

    switch (preset) {
      case 'This Month':
        start = DateTime(now.year, now.month, 1);
        end = DateTime(now.year, now.month + 1, 0, 23, 59, 59, 999);
        break;
      case 'Last Month':
        start = DateTime(now.year, now.month - 1, 1);
        end = DateTime(now.year, now.month, 0, 23, 59, 59, 999);
        break;
      case 'Last 30 Days':
        start = DateTime(now.year, now.month, now.day - 30);
        end = DateTime(now.year, now.month, now.day, 23, 59, 59, 999);
        break;
      case 'This Year':
        start = DateTime(now.year, 1, 1);
        end = DateTime(now.year, 12, 31, 23, 59, 59, 999);
        break;
      default:
        start = DateTime(now.year, now.month, 1);
        end = DateTime(now.year, now.month + 1, 0, 23, 59, 59, 999);
    }

    final newDay =
        (start.year == now.year && start.month == now.month) ? now.day : 1;

    if (notify) {
      setState(() {
        _dateRange = DateTimeRange(start: start, end: end);
        _selectedSpecificDate = null;
        _selectedCalendarDay = newDay;
        _selectedExpenseSliceCategory = null;
        _selectedIncomeSliceCategory = null;
      });
    } else {
      _dateRange = DateTimeRange(start: start, end: end);
      _selectedSpecificDate = null;
      _selectedCalendarDay = newDay;
      _selectedExpenseSliceCategory = null;
      _selectedIncomeSliceCategory = null;
    }
  }

  Future<void> _showMonthYearPicker(BuildContext context) async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _dateRange.start,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 5),
      initialDatePickerMode: DatePickerMode.year,
      helpText: 'SELECT MONTH & YEAR',
    );
    if (selected != null && mounted) {
      setState(() {
        final start = DateTime(selected.year, selected.month, 1);
        final end = DateTime(
          selected.year,
          selected.month + 1,
          0,
          23,
          59,
          59,
          999,
        );
        _dateRange = DateTimeRange(start: start, end: end);
        _selectedSpecificDate = null;
        _selectedCalendarDay =
            (start.year == now.year && start.month == now.month) ? now.day : 1;
        _selectedExpenseSliceCategory = null;
        _selectedIncomeSliceCategory = null;
      });
    }
  }

  void _showFilterOptionsSheet(BuildContext context) {
    final provider = Provider.of<ExpenseProvider>(context, listen: false);

    // Extract only user-configured and user-created payment methods (no static or fake methods)
    final List<String> userPaymentMethods = [];
    final seen = <String>{};

    for (final pm in provider.paymentMethods) {
      final trimmed = pm.trim();
      if (trimmed.isNotEmpty && seen.add(trimmed.toLowerCase())) {
        userPaymentMethods.add(trimmed);
      }
    }

    for (final exp in provider.expenses) {
      final pm = exp.paymentMethod.trim();
      if (pm.isNotEmpty && seen.add(pm.toLowerCase())) {
        userPaymentMethods.add(pm);
      }
    }

    final paymentFilterOptions = ['All', ...userPaymentMethods];

    showModalBottomSheet(
      context: context,
      backgroundColor: AppPalette.adapt(
        context,
        Colors.white,
        AppColorRole.surface,
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppPalette.adapt(
                            context,
                            const Color(0xFFE2E8F0),
                            AppColorRole.subtle,
                          ),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Filter & Sort Ledger',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AppPalette.adapt(
                              context,
                              Color(0xFF212510),
                              AppColorRole.text,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _selectedPaymentFilter = null;
                              _sortBy = 'date_desc';
                            });
                            Navigator.pop(ctx);
                          },
                          child: Text(
                            'Reset',
                            style: TextStyle(
                              color: AppPalette.adapt(
                                context,
                                AppColors.primary,
                                AppColorRole.accent,
                              ),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'PAYMENT METHOD',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF64748B),
                          AppColorRole.muted,
                        ),
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children:
                          paymentFilterOptions.map((method) {
                            final isSel =
                                method == 'All'
                                    ? _selectedPaymentFilter == null
                                    : (_selectedPaymentFilter != null &&
                                        _selectedPaymentFilter!
                                                .trim()
                                                .toLowerCase() ==
                                            method.trim().toLowerCase());
                            return ChoiceChip(
                              label: Text(method),
                              selected: isSel,
                              selectedColor: AppColors.primary,
                              backgroundColor: AppPalette.adapt(
                                context,
                                const Color(0xFFF1F5F9),
                                AppColorRole.subtle,
                              ),
                              labelStyle: TextStyle(
                                fontSize: 12,
                                fontWeight:
                                    isSel ? FontWeight.bold : FontWeight.w600,
                                color:
                                    isSel
                                        ? Colors.white
                                        : AppPalette.adapt(
                                          context,
                                          const Color(0xFF334155),
                                          AppColorRole.secondaryText,
                                        ),
                              ),
                              onSelected: (_) {
                                setState(() {
                                  _selectedPaymentFilter =
                                      method == 'All' ? null : method;
                                });
                                setModalState(() {});
                              },
                            );
                          }).toList(),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'SORT BY',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF64748B),
                          AppColorRole.muted,
                        ),
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children:
                          [
                            {'label': 'Newest First', 'value': 'date_desc'},
                            {'label': 'Oldest First', 'value': 'date_asc'},
                            {'label': 'Highest Amount', 'value': 'amount_desc'},
                            {'label': 'Lowest Amount', 'value': 'amount_asc'},
                          ].map((item) {
                            final isSel = _sortBy == item['value'];
                            return ChoiceChip(
                              label: Text(item['label']!),
                              selected: isSel,
                              selectedColor: AppColors.primary,
                              backgroundColor: AppPalette.adapt(
                                context,
                                const Color(0xFFF1F5F9),
                                AppColorRole.subtle,
                              ),
                              labelStyle: TextStyle(
                                fontSize: 12,
                                fontWeight:
                                    isSel ? FontWeight.bold : FontWeight.w600,
                                color:
                                    isSel
                                        ? Colors.white
                                        : AppPalette.adapt(
                                          context,
                                          const Color(0xFF334155),
                                          AppColorRole.secondaryText,
                                        ),
                              ),
                              onSelected: (_) {
                                setState(() {
                                  _sortBy = item['value']!;
                                });
                                setModalState(() {});
                              },
                            );
                          }).toList(),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _shiftMonth(int offset) {
    setState(() {
      final currentStart = _dateRange.start;
      final newMonth = DateTime(
        currentStart.year,
        currentStart.month + offset,
        1,
      );
      final newEnd = DateTime(
        newMonth.year,
        newMonth.month + 1,
        0,
        23,
        59,
        59,
        999,
      );
      _dateRange = DateTimeRange(start: newMonth, end: newEnd);
      _selectedSpecificDate = null;

      final now = DateTime.now();
      if (newMonth.year == now.year && newMonth.month == now.month) {
        _selectedCalendarDay = now.day;
      } else {
        _selectedCalendarDay = 1;
      }
    });
  }

  Future<void> _pickCustomDateOrRange(BuildContext context) async {
    final now = DateTime.now();

    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppPalette.adapt(
        context,
        Colors.white,
        AppColorRole.surface,
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder:
          (ctx) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.black12,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Filter Expenses by Date',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF212510),
                        AppColorRole.text,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    leading: Icon(
                      Icons.calendar_today,
                      color: AppPalette.adapt(
                        context,
                        AppColors.primary,
                        AppColorRole.accent,
                      ),
                    ),
                    title: const Text(
                      'Pick a Specific Day',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'View transactions from an exact single date',
                    ),
                    onTap: () => Navigator.pop(ctx, 'single'),
                  ),
                  ListTile(
                    leading: Icon(
                      Icons.calendar_month,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF426F8C),
                        AppColorRole.secondary,
                      ),
                    ),
                    title: const Text(
                      'Pick a Custom Date Range',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text('Choose starting and ending dates'),
                    onTap: () => Navigator.pop(ctx, 'range'),
                  ),
                ],
              ),
            ),
          ),
    );

    if (choice == 'single' && context.mounted) {
      final pickedDate = await showDatePicker(
        context: context,
        initialDate: _selectedSpecificDate ?? now,
        firstDate: DateTime(2020),
        lastDate: DateTime(now.year + 5),
      );

      if (pickedDate != null && mounted) {
        setState(() {
          _selectedSpecificDate = pickedDate;
          _selectedCalendarDay = pickedDate.day;
          _selectedExpenseSliceCategory = null;
          _selectedIncomeSliceCategory = null;
          _dateRange = DateTimeRange(
            start: DateTime(pickedDate.year, pickedDate.month, 1),
            end: DateTime(
              pickedDate.year,
              pickedDate.month + 1,
              0,
              23,
              59,
              59,
              999,
            ),
          );
        });
      }
    } else if (choice == 'range' && context.mounted) {
      final pickedRange = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: DateTime(now.year + 5),
        initialDateRange: _dateRange,
        helpText: 'SELECT EXPENSE DATE RANGE',
      );

      if (pickedRange != null && mounted) {
        setState(() {
          _dateRange = DateTimeRange(
            start: pickedRange.start,
            end: DateTime(
              pickedRange.end.year,
              pickedRange.end.month,
              pickedRange.end.day,
              23,
              59,
              59,
              999,
            ),
          );
          _selectedSpecificDate = null;
          _selectedExpenseSliceCategory = null;
          _selectedIncomeSliceCategory = null;
        });
      }
    }
  }

  void _clearAllFilters() {
    setState(() {
      _searchQuery = '';
      _selectedCategoryFilter = null;
      _selectedCategoryType = null;
      _selectedPaymentFilter = null;
      _selectedSpecificDate = null;
      _searchController.clear();
      _setDateRangePreset('This Month');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ExpenseProvider>(
      builder: (context, provider, child) {
        if (provider.isFamilyScope) {
          final requestedStart = _dateRange.start.subtract(
            Duration(
              days: _dateRange.end.difference(_dateRange.start).inDays + 1,
            ),
          );
          final key =
              '${requestedStart.toIso8601String()}/${_dateRange.end.toIso8601String()}';
          if (_familyRangeKey != key) {
            _familyRangeKey = key;
            _familyLoading = true;
            _familyError = null;
            WidgetsBinding.instance.addPostFrameCallback((_) async {
              try {
                await provider.loadAnalysisRange(
                  requestedStart,
                  _dateRange.end,
                );
              } catch (_) {
                if (mounted && _familyRangeKey == key)
                  _familyError =
                      'Family analytics could not load. Pull down or retry.';
              } finally {
                if (mounted && _familyRangeKey == key)
                  setState(() => _familyLoading = false);
              }
            });
          }
          if (_familyLoading || _familyError != null)
            return Column(
              children: [
                _buildHeaderControls(context),
                if (provider.isFamilyScope) const FamilyMemberFilter(),
                Expanded(
                  child: Center(
                    child:
                        _familyLoading
                            ? const CircularProgressIndicator()
                            : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(_familyError!),
                                TextButton(
                                  onPressed:
                                      () => setState(
                                        () => _familyRangeKey = null,
                                      ),
                                  child: const Text('Retry'),
                                ),
                              ],
                            ),
                  ),
                ),
              ],
            );
        }

        // 1. Transactions strictly within selected date range
        final rangeAllTransactions =
            provider.analysisForRange(_dateRange.start, _dateRange.end).where((
              e,
            ) {
              final d = e.dateTime;
              return d.isAfter(
                    _dateRange.start.subtract(const Duration(milliseconds: 1)),
                  ) &&
                  d.isBefore(
                    _dateRange.end.add(const Duration(milliseconds: 1)),
                  );
            }).toList();

        // Separate expenses and incomes strictly
        final rangeExpenses =
            rangeAllTransactions.where((e) => e.isExpense).toList();
        final rangeIncomes =
            rangeAllTransactions.where((e) => e.isIncome).toList();

        // 2. Further filtered transactions for ledger (supports both income and expense in ledger timeline)
        final ledgerSource =
            provider.isFamilyScope
                ? provider.expenses.where(
                  (e) =>
                      !e.dateTime.isBefore(_dateRange.start) &&
                      !e.dateTime.isAfter(_dateRange.end),
                )
                : rangeAllTransactions;
        final ledgerAll =
            ledgerSource.where((e) {
              if (_selectedSpecificDate != null) {
                final sd = _selectedSpecificDate!;
                if (e.dateTime.year != sd.year ||
                    e.dateTime.month != sd.month ||
                    e.dateTime.day != sd.day) {
                  return false;
                }
              }
              if (_selectedCategoryFilter != null &&
                  (e.type != _selectedCategoryType ||
                      e.category.trim().toLowerCase() !=
                          _selectedCategoryFilter!.trim().toLowerCase())) {
                return false;
              }
              if (_selectedPaymentFilter != null &&
                  e.paymentMethod.trim().toLowerCase() !=
                      _selectedPaymentFilter!.trim().toLowerCase()) {
                return false;
              }
              if (_searchQuery.isNotEmpty) {
                final query = _searchQuery.toLowerCase();
                final matchesNote =
                    e.comment?.toLowerCase().contains(query) ?? false;
                final matchesCat = e.category.toLowerCase().contains(query);
                final matchesAmt = e.amount.toString().contains(query);
                if (!matchesNote && !matchesCat && !matchesAmt) return false;
              }
              return true;
            }).toList();

        final ledgerExpenses = ledgerAll.where((e) => e.isExpense).toList();

        // Total Expenses: Strictly expenses (NEVER includes salary / income!)
        final totalSpent = rangeExpenses.fold(0.0, (sum, e) => sum + e.amount);
        final totalIncome = rangeIncomes.fold(0.0, (sum, e) => sum + e.amount);
        final filteredSpent = ledgerExpenses.fold(
          0.0,
          (sum, e) => sum + e.amount,
        );

        final hasActiveFilters =
            _viewMode == 'list' &&
            (_selectedCategoryFilter != null ||
                _selectedPaymentFilter != null ||
                _selectedSpecificDate != null ||
                _searchQuery.isNotEmpty ||
                _sortBy != 'date_desc');

        // Group EXPENSE spend by day for sparkline (Strictly expenses only!)
        final Map<DateTime, double> dayTotals = {};
        for (var e in (hasActiveFilters ? ledgerExpenses : rangeExpenses).where(
          (e) => e.hasExactDate,
        )) {
          final dayKey = DateTime(
            e.dateTime.year,
            e.dateTime.month,
            e.dateTime.day,
          );
          dayTotals[dayKey] = (dayTotals[dayKey] ?? 0.0) + e.amount;
        }

        // Compare with previous month EXPENSES (strictly e.isExpense)
        double vsLastMonthPercent = 0.0;
        bool hasPrevComparison = false;
        final rangeDuration = _dateRange.end.difference(_dateRange.start);
        final prevRangeStart = _dateRange.start.subtract(
          Duration(days: rangeDuration.inDays + 1),
        );
        final prevRangeEnd = _dateRange.start.subtract(
          const Duration(milliseconds: 1),
        );

        final prevExpenses = provider
            .analysisForRange(prevRangeStart, prevRangeEnd)
            .where((e) {
              final d = e.dateTime;
              return e.isExpense &&
                  d.isAfter(
                    prevRangeStart.subtract(const Duration(milliseconds: 1)),
                  ) &&
                  d.isBefore(prevRangeEnd.add(const Duration(milliseconds: 1)));
            });
        final prevTotal = prevExpenses.fold(0.0, (s, e) => s + e.amount);
        if (prevTotal > 0) {
          vsLastMonthPercent = ((totalSpent - prevTotal) / prevTotal) * 100;
          hasPrevComparison = true;
        }

        // Group spend by expense category
        final Map<String, double> categorySpendMap = {};
        for (var e in rangeExpenses) {
          categorySpendMap[e.category] =
              (categorySpendMap[e.category] ?? 0.0) + e.amount;
        }

        // Group income by income category
        final Map<String, double> categoryIncomeMap = {};
        for (var e in rangeIncomes) {
          categoryIncomeMap[e.category] =
              (categoryIncomeMap[e.category] ?? 0.0) + e.amount;
        }

        return Scaffold(
          backgroundColor: AppPalette.adapt(
            context,
            const Color(0xFFF8F9FD),
            AppColorRole.subtle,
          ),
          body: Column(
            children: [
              // 1. Sleek Sticky Header (Date navigation, month dropdown, select date pill, presets)
              _buildHeaderControls(context),
              if (provider.isFamilyScope) const FamilyMemberFilter(),

              // 2. Main Scrollable Content
              Expanded(
                child: ListView(
                  padding: Responsive.pagePadding(
                    context,
                    bottomMobile: 80,
                    bottomWeb: 32,
                  ),
                  children: [
                    ResponsiveCenter(
                      maxWidth: AppBreakpoints.contentMaxWidth,
                      padding: EdgeInsets.zero,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (provider.scopeNotice != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Text(
                                provider.scopeNotice!,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          // Hero Summary Card (Total Expenses, trend, sparkline)
                          _buildSummaryCard(
                            totalSpent: totalSpent,
                            filteredSpent: filteredSpent,
                            totalCount: rangeExpenses.fold<int>(
                              0,
                              (n, e) => n + e.recordCount,
                            ),
                            filteredCount: ledgerExpenses.length,
                            vsLastMonthPercent: vsLastMonthPercent,
                            hasPrevComparison: hasPrevComparison,
                            dayTotals: dayTotals,
                            hasActiveFilters: hasActiveFilters,
                          ),
                          const SizedBox(height: 12),

                          // 3-Way Mode Switcher: Ledger | Calendar | Breakdown
                          Align(
                            alignment:
                                Responsive.useWebRail(context)
                                    ? Alignment.centerLeft
                                    : Alignment.center,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth:
                                    Responsive.useWebRail(context)
                                        ? 480
                                        : double.infinity,
                              ),
                              child: _buildModeSwitcher(),
                            ),
                          ),
                          const SizedBox(height: 14),

                          if (_viewMode == 'list') ...[
                            // Search & Filter Bar
                            _buildSearchAndFilterBar(),
                            const SizedBox(height: 10),

                            // Category Filter Chips (count reflects all ledger items: expenses + incomes)
                            _buildCategoryChipsRow(
                              categorySpendMap,
                              rangeAllTransactions.length,
                            ),
                            const SizedBox(height: 12),

                            // Active Filters Indicator (if any)
                            if (hasActiveFilters) _buildActiveFilterBanner(),

                            // Grouped Transactions Ledger in Timeline View with Payment Time
                            _buildTransactionsLedger(ledgerAll, provider),
                            if (provider.hasMoreLedger)
                              TextButton(
                                onPressed: provider.loadMoreLedger,
                                child: const Text(
                                  'Load more family transactions',
                                ),
                              ),
                          ] else if (_viewMode == 'calendar') ...[
                            // Interactive Calendar Grid & Day Outflow View
                            _buildCalendarView(rangeExpenses, provider),
                          ] else ...[
                            // Breakdown View: Separate Expandable Expense & Income Cards
                            _buildCategoryBreakdownSection(
                              categorySpendMap: categorySpendMap,
                              totalSpent: totalSpent,
                              rangeExpenses: rangeExpenses,
                              categoryIncomeMap: categoryIncomeMap,
                              totalIncome: totalIncome,
                              rangeIncomes: rangeIncomes,
                            ),
                            if (rangeAllTransactions.isNotEmpty &&
                                MobileAdsService.instance.breakdownUnitId !=
                                    null &&
                                AuthService.instance.currentUser?.isAnonymous ==
                                    false)
                              BreakdownAdFooter(
                                key: ValueKey((
                                  _dateRange.start,
                                  _dateRange.end,
                                  _isExpenseBreakdownExpanded,
                                  _isIncomeBreakdownExpanded,
                                )),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // --- 1. Sleek Header with Month/Year dropdown, Select Date pill, and Presets ---
  Widget _buildHeaderControls(BuildContext context) {
    final isSingleMonth =
        _dateRange.start.year == _dateRange.end.year &&
        _dateRange.start.month == _dateRange.end.month &&
        _dateRange.start.day == 1 &&
        _dateRange.end.day >= 28;

    final monthTitle =
        isSingleMonth
            ? DateFormat('MMMM yyyy').format(_dateRange.start)
            : '${DateFormat('d MMM').format(_dateRange.start)} – ${DateFormat('d MMM yyyy').format(_dateRange.end)}';

    return Container(
      color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
      padding:
          Responsive.useWebRail(context)
              ? const EdgeInsets.fromLTRB(24, 10, 24, 12)
              : const EdgeInsets.fromLTRB(16, 8, 16, 10),
      child: ResponsiveCenter(
        maxWidth: AppBreakpoints.contentMaxWidth,
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Month Shifter & Month Dropdown (< October 2026 ˇ >)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      onPressed: () => _shiftMonth(-1),
                      icon: Icon(
                        Icons.chevron_left,
                        size: 24,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF212510),
                          AppColorRole.text,
                        ),
                      ),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      tooltip: 'Previous Month',
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: () => _showMonthYearPicker(context),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              monthTitle,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppPalette.adapt(
                                  context,
                                  Color(0xFF212510),
                                  AppColorRole.text,
                                ),
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 20,
                              color: AppPalette.adapt(
                                context,
                                Color(0xFF64748B),
                                AppColorRole.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: () => _shiftMonth(1),
                      icon: Icon(
                        Icons.chevron_right,
                        size: 24,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF212510),
                          AppColorRole.text,
                        ),
                      ),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      tooltip: 'Next Month',
                    ),
                  ],
                ),
                // Select Date Pill Button
                InkWell(
                  onTap: () => _pickCustomDateOrRange(context),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: AppPalette.adapt(
                        context,
                        const Color(0xFFF1F5F9),
                        AppColorRole.subtle,
                      ),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: AppPalette.adapt(
                          context,
                          const Color(0xFFE2E8F0),
                          AppColorRole.subtle,
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.calendar_month_outlined,
                          size: 15,
                          color: AppPalette.adapt(
                            context,
                            Color(0xFF475569),
                            AppColorRole.secondaryText,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _selectedSpecificDate != null
                              ? DateFormat(
                                'd MMM',
                              ).format(_selectedSpecificDate!)
                              : 'Select Date',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppPalette.adapt(
                              context,
                              Color(0xFF475569),
                              AppColorRole.secondaryText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  // --- 2. Hero Summary Card (Clean Gradient Card without dense stat boxes) ---
  Widget _buildSummaryCard({
    required double totalSpent,
    required double filteredSpent,
    required int totalCount,
    required int filteredCount,
    required double vsLastMonthPercent,
    required bool hasPrevComparison,
    required Map<DateTime, double> dayTotals,
    required bool hasActiveFilters,
  }) {
    final isShowingFiltered =
        hasActiveFilters &&
        (filteredSpent != totalSpent || filteredCount != totalCount);
    final displayAmount = isShowingFiltered ? filteredSpent : totalSpent;

    return Container(
      decoration: BoxDecoration(
        color: AppPalette.adapt(
          context,
          AppColors.surface,
          AppColorRole.surface,
        ),
        border: Border.all(
          color: AppPalette.adapt(
            context,
            AppColors.borderSubtle,
            AppColorRole.border,
          ),
        ),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: const Color(0x06000000),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header Row: Total Expenses title + transaction count badge
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isShowingFiltered
                            ? 'FILTERED EXPENSES'
                            : 'TOTAL EXPENSES',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.9,
                          color: AppPalette.adapt(
                            context,
                            AppColors.textMuted,
                            AppColorRole.muted,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppPalette.adapt(
                            context,
                            AppColors.primaryLight,
                            AppColorRole.accentFill,
                          ),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: AppPalette.adapt(
                              context,
                              AppColors.borderSubtle,
                              AppColorRole.border,
                            ),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.receipt_long,
                              size: 13,
                              color: AppPalette.adapt(
                                context,
                                AppColors.textPrimary,
                                AppColorRole.text,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isShowingFiltered
                                  ? '$filteredCount of $totalCount ${totalCount == 1 ? 'item' : 'items'}'
                                  : '$totalCount ${totalCount == 1 ? 'transaction' : 'transactions'}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppPalette.adapt(
                                  context,
                                  AppColors.textPrimary,
                                  AppColorRole.text,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Main Row: Big Amount + Trend Badge on left, Mini Sparkline on right
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                '₹\u00A0${NumberFormat('#,##,##0.00', 'en_IN').format(displayAmount)}',
                                maxLines: 1,
                                softWrap: false,
                                style: TextStyle(
                                  fontSize: 30,
                                  fontWeight: FontWeight.w700,
                                  color: AppPalette.adapt(
                                    context,
                                    AppColors.textPrimary,
                                    AppColorRole.text,
                                  ),
                                  letterSpacing: -0.6,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (hasPrevComparison)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      vsLastMonthPercent > 0
                                          ? const Color(
                                            0xFFFCA5A5,
                                          ).withValues(alpha: 0.18)
                                          : AppColors.primary.withValues(
                                            alpha: 0.18,
                                          ),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color:
                                        vsLastMonthPercent > 0
                                            ? const Color(
                                              0xFFFCA5A5,
                                            ).withValues(alpha: 0.35)
                                            : AppColors.primary.withValues(
                                              alpha: 0.35,
                                            ),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      vsLastMonthPercent > 0
                                          ? Icons.trending_up_rounded
                                          : Icons.trending_down_rounded,
                                      size: 13,
                                      color:
                                          vsLastMonthPercent > 0
                                              ? AppPalette.adapt(
                                                context,
                                                AppColors.error,
                                                AppColorRole.danger,
                                              )
                                              : AppPalette.adapt(
                                                context,
                                                AppColors.primary,
                                                AppColorRole.accent,
                                              ),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${vsLastMonthPercent.abs().toStringAsFixed(0)}% vs last month',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color:
                                            vsLastMonthPercent > 0
                                                ? AppPalette.adapt(
                                                  context,
                                                  AppColors.error,
                                                  AppColorRole.danger,
                                                )
                                                : AppPalette.adapt(
                                                  context,
                                                  AppColors.primary,
                                                  AppColorRole.accent,
                                                ),
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else
                              Text(
                                isShowingFiltered
                                    ? 'Filtered by active criteria'
                                    : 'Recorded in active period',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  color: AppPalette.adapt(
                                    context,
                                    AppColors.textMuted,
                                    AppColorRole.muted,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      // Mini vertical bar sparkline
                      _buildMiniBarSparkline(
                        dayTotals,
                        _dateRange,
                        onDarkBg: false,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- Mini Bar Sparkline ---
  Widget _buildMiniBarSparkline(
    Map<DateTime, double> dayTotals,
    DateTimeRange range, {
    bool onDarkBg = false,
  }) {
    const numBars = 12;
    final start = range.start;
    final totalDurationMs = (range.end.millisecondsSinceEpoch -
            start.millisecondsSinceEpoch)
        .clamp(1, 999999999999);
    final bucketDurationMs = (totalDurationMs / numBars).round().clamp(
      1,
      totalDurationMs,
    );

    final bucketValues = List<double>.filled(numBars, 0.0);
    for (var entry in dayTotals.entries) {
      final offsetMs =
          entry.key.millisecondsSinceEpoch - start.millisecondsSinceEpoch;
      if (offsetMs >= 0) {
        int idx = (offsetMs / bucketDurationMs).floor().clamp(0, numBars - 1);
        bucketValues[idx] += entry.value;
      }
    }

    double maxVal = bucketValues.fold(0.0, (max, v) => v > max ? v : max);
    if (maxVal <= 0) maxVal = 1.0;

    return SizedBox(
      height: 44,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(numBars, (i) {
          final val = bucketValues[i];
          final fraction = (val / maxVal).clamp(0.12, 1.0);
          final barHeight = val > 0 ? (fraction * 40).clamp(8.0, 44.0) : 6.0;
          final hasSpend = val > 0;

          final Color barColor;
          if (onDarkBg) {
            barColor =
                hasSpend
                    ? AppColors.accentMint
                    : Colors.white.withValues(alpha: 0.22);
          } else {
            barColor =
                hasSpend
                    ? AppColors.primary
                    : AppPalette.adapt(
                      context,
                      const Color(0xFFE2E8F0),
                      AppColorRole.subtle,
                    );
          }

          return Container(
            width: 4.5,
            height: barHeight,
            margin: const EdgeInsets.symmetric(horizontal: 1.5),
            decoration: BoxDecoration(
              color: barColor,
              borderRadius: BorderRadius.circular(3),
            ),
          );
        }),
      ),
    );
  }

  // --- 3. 3-Way Mode Switcher: Ledger | Calendar | Breakdown ---
  Widget _buildModeSwitcher() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppPalette.adapt(
          context,
          const Color(0xFFF1F5F9),
          AppColorRole.subtle,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(child: _buildViewTab('list', Icons.receipt_long, 'Ledger')),
          const SizedBox(width: 4),
          Expanded(
            child: _buildViewTab('calendar', Icons.calendar_month, 'Calendar'),
          ),
          const SizedBox(width: 4),
          Expanded(child: _buildViewTab('chart', Icons.pie_chart, 'Breakdown')),
        ],
      ),
    );
  }

  Widget _buildViewTab(String mode, IconData icon, String label) {
    final isSelected = _viewMode == mode;
    return InkWell(
      onTap: () => _setViewMode(mode),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow:
              isSelected
                  ? [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.25),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                  : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 15,
              color:
                  isSelected
                      ? Colors.white
                      : AppPalette.adapt(
                        context,
                        const Color(0xFF64748B),
                        AppColorRole.muted,
                      ),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                color:
                    isSelected
                        ? Colors.white
                        : AppPalette.adapt(
                          context,
                          const Color(0xFF64748B),
                          AppColorRole.muted,
                        ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- 4. Search Bar & Filter Button ---
  Widget _buildSearchAndFilterBar() {
    final hasFilterActive =
        _selectedPaymentFilter != null || _sortBy != 'date_desc';

    return Row(
      children: [
        // Search Input Field
        Expanded(
          child: Container(
            height: 44,
            decoration: BoxDecoration(
              color: AppPalette.adapt(
                context,
                Colors.white,
                AppColorRole.surface,
              ),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppPalette.adapt(
                  context,
                  const Color(0xFFE2E8F0),
                  AppColorRole.subtle,
                ),
              ),
            ),
            child: TextField(
              controller: _searchController,
              onChanged: (val) => setState(() => _searchQuery = val.trim()),
              style: TextStyle(
                fontSize: 13,
                color: AppPalette.adapt(
                  context,
                  Color(0xFF212510),
                  AppColorRole.text,
                ),
                fontWeight: FontWeight.w600,
              ),
              decoration: InputDecoration(
                hintText: 'Search transactions, notes, merchant...',
                hintStyle: TextStyle(
                  fontSize: 12.5,
                  color: AppPalette.adapt(
                    context,
                    Color(0xFF94A3B8),
                    AppColorRole.muted,
                  ),
                ),
                prefixIcon: Icon(
                  Icons.search,
                  size: 18,
                  color: AppPalette.adapt(
                    context,
                    Color(0xFF64748B),
                    AppColorRole.muted,
                  ),
                ),
                suffixIcon:
                    _searchQuery.isNotEmpty
                        ? IconButton(
                          icon: Icon(
                            Icons.clear,
                            size: 16,
                            color: AppPalette.adapt(
                              context,
                              Color(0xFF64748B),
                              AppColorRole.muted,
                            ),
                          ),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                        : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 11),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        // Filter options button (opens bottom sheet for payment method & sorting)
        InkWell(
          onTap: () => _showFilterOptionsSheet(context),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            height: 44,
            width: 44,
            decoration: BoxDecoration(
              color:
                  hasFilterActive
                      ? AppPalette.adapt(
                        context,
                        AppColors.primaryLight,
                        AppColorRole.accentFill,
                      )
                      : AppPalette.adapt(
                        context,
                        Colors.white,
                        AppColorRole.surface,
                      ),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color:
                    hasFilterActive
                        ? AppColors.primary
                        : AppPalette.adapt(
                          context,
                          const Color(0xFFE2E8F0),
                          AppColorRole.subtle,
                        ),
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  Icons.tune_rounded,
                  size: 20,
                  color:
                      hasFilterActive
                          ? AppPalette.adapt(
                            context,
                            AppColors.primaryDark,
                            AppColorRole.accent,
                          )
                          : AppPalette.adapt(
                            context,
                            const Color(0xFF64748B),
                            AppColorRole.muted,
                          ),
                ),
                if (hasFilterActive)
                  Positioned(
                    top: 9,
                    right: 9,
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // --- 5. Interactive Category Filter Chips ---
  Widget _buildCategoryChipsRow(
    Map<String, double> categorySpendMap,
    int totalCount,
  ) {
    final currencyFmt = NumberFormat.compactCurrency(
      locale: 'en_IN',
      symbol: '₹',
    );
    final sortedCategories =
        categorySpendMap.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          // "All" chip
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilterChip(
              label: Text('All ($totalCount)'),
              selected: _selectedCategoryFilter == null,
              onSelected:
                  (_) => setState(() {
                    _selectedCategoryFilter = null;
                    _selectedCategoryType = null;
                  }),
              selectedColor: AppColors.primary,
              backgroundColor: AppPalette.adapt(
                context,
                Colors.white,
                AppColorRole.surface,
              ),
              labelStyle: TextStyle(
                fontSize: 12,
                fontWeight:
                    _selectedCategoryFilter == null
                        ? FontWeight.bold
                        : FontWeight.w600,
                color:
                    _selectedCategoryFilter == null
                        ? Colors.white
                        : AppPalette.adapt(
                          context,
                          const Color(0xFF334155),
                          AppColorRole.secondaryText,
                        ),
              ),
              side: BorderSide(
                color:
                    _selectedCategoryFilter == null
                        ? AppColors.primary
                        : AppPalette.adapt(
                          context,
                          const Color(0xFFE2E8F0),
                          AppColorRole.subtle,
                        ),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              showCheckmark: false,
            ),
          ),
          // Category chips
          ...sortedCategories.map((entry) {
            final isSelected =
                _selectedCategoryType == TransactionType.expense &&
                _selectedCategoryFilter == entry.key;
            final catIcon = CategoryIcons.get(entry.key);

            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
                avatar: Icon(
                  catIcon,
                  size: 14,
                  color:
                      isSelected ? Colors.white : _getCategoryColor(entry.key),
                ),
                label: Text(
                  '${entry.key} · ${currencyFmt.format(entry.value)}',
                ),
                selected: isSelected,
                onSelected: (selected) {
                  setState(() {
                    _selectedCategoryFilter = selected ? entry.key : null;
                    _selectedCategoryType =
                        selected ? TransactionType.expense : null;
                  });
                },
                selectedColor: AppColors.primary,
                backgroundColor: AppPalette.adapt(
                  context,
                  Colors.white,
                  AppColorRole.surface,
                ),
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                  color:
                      isSelected
                          ? Colors.white
                          : AppPalette.adapt(
                            context,
                            const Color(0xFF334155),
                            AppColorRole.secondaryText,
                          ),
                ),
                side: BorderSide(
                  color:
                      isSelected
                          ? AppColors.primary
                          : AppPalette.adapt(
                            context,
                            const Color(0xFFE2E8F0),
                            AppColorRole.subtle,
                          ),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                showCheckmark: false,
              ),
            );
          }),
        ],
      ),
    );
  }

  // --- Active Filters Banner ---
  Widget _buildActiveFilterBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppPalette.adapt(
          context,
          AppColors.primaryLight,
          AppColorRole.accentFill,
        ),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: AppPalette.adapt(
            context,
            AppColors.primaryBorder,
            AppColorRole.accentBorder,
          ),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.tune_rounded,
            size: 14,
            color: AppPalette.adapt(
              context,
              AppColors.primaryDark,
              AppColorRole.accent,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (_selectedCategoryFilter != null)
                  _buildTagBadge(
                    '${_selectedCategoryType == TransactionType.income ? 'Income source' : 'Expense category'}: $_selectedCategoryFilter',
                    () => setState(() {
                      _selectedCategoryFilter = null;
                      _selectedCategoryType = null;
                    }),
                  ),
                if (_selectedPaymentFilter != null)
                  _buildTagBadge(
                    'Method: $_selectedPaymentFilter',
                    () => setState(() => _selectedPaymentFilter = null),
                  ),
                if (_selectedSpecificDate != null)
                  _buildTagBadge(
                    'Date: ${DateFormat('d MMM').format(_selectedSpecificDate!)}',
                    () => setState(() => _selectedSpecificDate = null),
                  ),
                if (_searchQuery.isNotEmpty)
                  _buildTagBadge('Search: "$_searchQuery"', () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  }),
                if (_sortBy != 'date_desc')
                  _buildTagBadge(
                    'Sort: ${_sortBy.replaceAll('_', ' ')}',
                    () => setState(() => _sortBy = 'date_desc'),
                  ),
              ],
            ),
          ),
          InkWell(
            onTap: _clearAllFilters,
            child: const Text(
              'Reset All',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Color(0xFFC5221F),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTagBadge(String label, VoidCallback onRemove) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: AppPalette.adapt(
            context,
            AppColors.primaryBorder,
            AppColorRole.accentBorder,
          ),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppPalette.adapt(
                context,
                AppColors.primaryDark,
                AppColorRole.accent,
              ),
            ),
          ),
          const SizedBox(width: 3),
          GestureDetector(
            onTap: onRemove,
            child: Icon(
              Icons.close,
              size: 12,
              color: AppPalette.adapt(
                context,
                AppColors.primaryDark,
                AppColorRole.accent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // --- 6. Grouped Transactions Ledger in Timeline View with Payment Time ---
  Widget _buildTransactionsLedger(
    List<Expense> expenses,
    ExpenseProvider provider,
  ) {
    if (expenses.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
        alignment: Alignment.center,
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppPalette.adapt(
                  context,
                  Color(0xFFF1F5F9),
                  AppColorRole.subtle,
                ),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.receipt_long,
                size: 36,
                color: AppPalette.adapt(
                  context,
                  Color(0xFF94A3B8),
                  AppColorRole.muted,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'No expenses found',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppPalette.adapt(
                  context,
                  Color(0xFF212510),
                  AppColorRole.text,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Try adjusting your search, filters, or selected date',
              style: TextStyle(
                fontSize: 12,
                color: AppPalette.adapt(
                  context,
                  Color(0xFF64748B),
                  AppColorRole.muted,
                ),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: _clearAllFilters,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppPalette.adapt(
                  context,
                  AppColors.primary,
                  AppColorRole.accent,
                ),
                side: const BorderSide(color: AppColors.primary),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text(
                'Clear All Filters',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
              ),
            ),
          ],
        ),
      );
    }

    // Sort expenses according to _sortBy
    final sorted = List<Expense>.from(expenses);
    if (_sortBy == 'date_desc') {
      sorted.sort((a, b) => b.expenseDate.compareTo(a.expenseDate));
    } else if (_sortBy == 'date_asc') {
      sorted.sort((a, b) => a.expenseDate.compareTo(b.expenseDate));
    } else if (_sortBy == 'amount_desc') {
      sorted.sort((a, b) => b.amount.compareTo(a.amount));
    } else if (_sortBy == 'amount_asc') {
      sorted.sort((a, b) => a.amount.compareTo(b.amount));
    }

    // Group by Day (YYYY-MM-DD)
    final Map<String, List<Expense>> grouped = {};
    for (var e in sorted) {
      final key = DateFormat('yyyy-MM-dd').format(e.dateTime);
      grouped.putIfAbsent(key, () => []).add(e);
    }

    final currencyFmt = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹\u00A0',
      decimalDigits: 2,
    );
    final now = DateTime.now();
    final todayKey = DateFormat('yyyy-MM-dd').format(now);
    final yesterdayKey = DateFormat(
      'yyyy-MM-dd',
    ).format(now.subtract(const Duration(days: 1)));

    return Column(
      children:
          grouped.entries.map((entry) {
            final dayExpenses = entry.value;
            final dayDate = dayExpenses.first.dateTime;
            final dayExpenseTotal = dayExpenses
                .where((e) => e.isExpense)
                .fold(0.0, (s, e) => s + e.amount);
            final dayIncomeTotal = dayExpenses
                .where((e) => e.isIncome)
                .fold(0.0, (s, e) => s + e.amount);

            String dayTitle;
            if (entry.key == todayKey) {
              dayTitle = 'Today, ${DateFormat('d MMM yyyy').format(dayDate)}';
            } else if (entry.key == yesterdayKey) {
              dayTitle =
                  'Yesterday, ${DateFormat('d MMM yyyy').format(dayDate)}';
            } else {
              dayTitle = DateFormat('EEEE, d MMM yyyy').format(dayDate);
            }

            Widget dayAmountBadge;
            if (dayIncomeTotal > 0 && dayExpenseTotal == 0) {
              dayAmountBadge = Text(
                '+ ${currencyFmt.format(dayIncomeTotal)}',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppPalette.adapt(
                    context,
                    AppColors.primary,
                    AppColorRole.accent,
                  ),
                ),
              );
            } else if (dayExpenseTotal > 0 && dayIncomeTotal == 0) {
              dayAmountBadge = Text(
                '- ${currencyFmt.format(dayExpenseTotal)}',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppPalette.adapt(
                    context,
                    Color(0xFF212510),
                    AppColorRole.text,
                  ),
                ),
              );
            } else {
              dayAmountBadge = Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '+${currencyFmt.format(dayIncomeTotal)}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppPalette.adapt(
                        context,
                        AppColors.primary,
                        AppColorRole.accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '-${currencyFmt.format(dayExpenseTotal)}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF212510),
                        AppColorRole.text,
                      ),
                    ),
                  ),
                ],
              );
            }

            return Container(
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: AppPalette.adapt(
                  context,
                  Colors.white,
                  AppColorRole.surface,
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppPalette.adapt(
                    context,
                    const Color(0xFFE2E8F0),
                    AppColorRole.subtle,
                  ),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x040F172A),
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Day Section Header
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppPalette.adapt(
                        context,
                        Color(0xFFF8FAFC),
                        AppColorRole.subtle,
                      ),
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(15),
                      ),
                      border: Border(
                        bottom: BorderSide(
                          color: AppPalette.adapt(
                            context,
                            Color(0xFFF1F5F9),
                            AppColorRole.border,
                          ),
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          dayTitle,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppPalette.adapt(
                              context,
                              Color(0xFF334155),
                              AppColorRole.secondaryText,
                            ),
                          ),
                        ),
                        dayAmountBadge,
                      ],
                    ),
                  ),
                  // Day Items in Timeline View
                  Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 6),
                    child: Column(
                      children: [
                        for (int idx = 0; idx < dayExpenses.length; idx++)
                          _buildTimelineTransactionItem(
                            dayExpenses[idx],
                            idx,
                            dayExpenses.length,
                            provider,
                            currencyFmt,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
    );
  }

  // --- 7. Timeline Transaction Row with Continuous Vertical Spine, Milestone Node & Branch ---
  Widget _buildTimelineTransactionItem(
    Expense expense,
    int idx,
    int totalInDay,
    ExpenseProvider provider,
    NumberFormat currencyFmt,
  ) {
    // Determine payment time
    DateTime paymentTime = expense.dateTime;
    if (paymentTime.hour == 0 &&
        paymentTime.minute == 0 &&
        expense.createdAt > 0 &&
        !provider.isFamilyScope) {
      final createdDt = DateTime.fromMillisecondsSinceEpoch(expense.createdAt);
      if (createdDt.hour != 0 || createdDt.minute != 0) {
        paymentTime = createdDt;
      }
    }
    final timeStr =
        expense.hasExactTime
            ? DateFormat('h:mm a').format(paymentTime)
            : DateFormat('MMM d').format(paymentTime);

    // Parse title & noteTag from comment
    String title = expense.category;
    String? noteTag;
    if (expense.comment != null && expense.comment!.trim().isNotEmpty) {
      final raw = expense.comment!.trim();
      final parts = raw.split(RegExp(r'\s*[-–—|:]\s*'));
      if (parts.length > 1) {
        title = parts[0].trim();
        noteTag = parts.sublist(1).join(' - ').trim();
      } else {
        title = raw;
      }
    }

    return InkWell(
      onTap:
          !provider.canEditExpense(expense)
              ? null
              : () => AddExpenseSheet.showToEdit(context, expense),
      onLongPress:
          !provider.canEditExpense(expense)
              ? null
              : () => _confirmDeleteExpense(context, expense, provider),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Continuous Timeline Spine Column
            SizedBox(
              width: 28,
              child: CustomPaint(
                painter: _TimelineTrackPainter(
                  isFirst: idx == 0,
                  isLast: idx == totalInDay - 1,
                  totalInDay: totalInDay,
                  isIncome: expense.isIncome,
                ),
              ),
            ),

            // Transaction details & Avatar
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(2, 9, 14, 9),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Brand / Merchant Circular Avatar
                    _buildMerchantAvatar(expense),
                    const SizedBox(width: 10),

                    // Transaction details (Title, Category · Payment Method, Note Pill)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppPalette.adapt(
                                context,
                                Color(0xFF212510),
                                AppColorRole.text,
                              ),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${expense.category} · ${expense.paymentMethod}',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppPalette.adapt(
                                context,
                                Color(0xFF64748B),
                                AppColorRole.muted,
                              ),
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (noteTag != null && noteTag.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppPalette.adapt(
                                  context,
                                  const Color(0xFFF1F5F9),
                                  AppColorRole.subtle,
                                ),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: AppPalette.adapt(
                                    context,
                                    const Color(0xFFE2E8F0),
                                    AppColorRole.subtle,
                                  ),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.description_outlined,
                                    size: 10.5,
                                    color: AppPalette.adapt(
                                      context,
                                      Color(0xFF64748B),
                                      AppColorRole.muted,
                                    ),
                                  ),
                                  const SizedBox(width: 3),
                                  Flexible(
                                    child: Text(
                                      noteTag,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppPalette.adapt(
                                          context,
                                          Color(0xFF475569),
                                          AppColorRole.secondaryText,
                                        ),
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Payment Time & Formatted Amount
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          timeStr,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: AppPalette.adapt(
                              context,
                              Color(0xFF64748B),
                              AppColorRole.muted,
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          expense.isTransfer
                              ? '↔ ${currencyFmt.format(expense.amount)}'
                              : expense.isIncome
                              ? '+ ${currencyFmt.format(expense.amount)}'
                              : '- ${currencyFmt.format(expense.amount)}',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color:
                                expense.isIncome
                                    ? AppPalette.adapt(
                                      context,
                                      AppColors.primary,
                                      AppColorRole.accent,
                                    )
                                    : AppPalette.adapt(
                                      context,
                                      const Color(0xFF212510),
                                      AppColorRole.text,
                                    ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- Smart Merchant / Brand Avatar Helper ---
  Widget _buildMerchantAvatar(Expense expense) {
    final comment = (expense.comment ?? '').toLowerCase();
    final cat = expense.category.toLowerCase();

    // 1. Zudio
    if (comment.contains('zudio')) {
      return Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: AppPalette.adapt(
            context,
            Color(0xFF1E293B),
            AppColorRole.text,
          ),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: const Text(
          'Z',
          style: TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            fontFamily: 'Inter',
          ),
        ),
      );
    }

    // 2. Domino's Pizza
    if (comment.contains('domino') || comment.contains('pizza')) {
      return Container(
        width: 38,
        height: 38,
        decoration: const BoxDecoration(
          color: Color(0xFF006491),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: const Icon(
          Icons.local_pizza_rounded,
          color: Colors.white,
          size: 19,
        ),
      );
    }

    // 3. Rent / Housing
    if (comment.contains('rent') ||
        cat.contains('rent') ||
        cat.contains('hous')) {
      return Container(
        width: 38,
        height: 38,
        decoration: const BoxDecoration(
          color: Color(0xFFEA580C),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: const Icon(Icons.home_rounded, color: Colors.white, size: 19),
      );
    }

    // 4. Uber / Ola / Cab / Transport
    if (comment.contains('uber') ||
        comment.contains('ola') ||
        comment.contains('cab')) {
      return Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color:
              comment.contains('ola')
                  ? const Color(0xFF84CC16)
                  : AppPalette.adapt(
                    context,
                    const Color(0xFF0F172A),
                    AppColorRole.text,
                  ),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: const Icon(
          Icons.local_taxi_rounded,
          color: Colors.white,
          size: 19,
        ),
      );
    }

    // 5. Swiggy / Zomato / Food
    if (comment.contains('swiggy')) {
      return Container(
        width: 38,
        height: 38,
        decoration: const BoxDecoration(
          color: Color(0xFFFC8019),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: const Icon(
          Icons.restaurant_rounded,
          color: Colors.white,
          size: 19,
        ),
      );
    }
    if (comment.contains('zomato')) {
      return Container(
        width: 38,
        height: 38,
        decoration: const BoxDecoration(
          color: Color(0xFFE23744),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: const Icon(
          Icons.restaurant_rounded,
          color: Colors.white,
          size: 19,
        ),
      );
    }

    // 6. Amazon / Flipkart / Shopping
    if (comment.contains('amazon') || comment.contains('flipkart')) {
      return Container(
        width: 38,
        height: 38,
        decoration: const BoxDecoration(
          color: Color(0xFFC66737),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: const Icon(
          Icons.shopping_bag_rounded,
          color: Colors.white,
          size: 19,
        ),
      );
    }

    // 7. Blinkit / Zepto / Grocery
    if (comment.contains('blinkit') ||
        comment.contains('zepto') ||
        comment.contains('grocer') ||
        cat.contains('grocer')) {
      return Container(
        width: 38,
        height: 38,
        decoration: const BoxDecoration(
          color: AppColors.primary,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: const Icon(
          Icons.shopping_cart_rounded,
          color: Colors.white,
          size: 19,
        ),
      );
    }

    // 8. Category-based fallback
    final catColor = _getCategoryColor(expense.category);
    final catIcon = CategoryIcons.get(expense.category);
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: catColor.withValues(alpha: 0.15),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Icon(catIcon, color: catColor, size: 19),
    );
  }

  // --- 6. Interactive Calendar View (Exact Beloved Original UI) ---
  Widget _buildCalendarView(
    List<Expense> monthExpenses,
    ExpenseProvider provider,
  ) {
    final monthStart = _dateRange.start;
    final year = monthStart.year;
    final month = monthStart.month;
    final monthStr = DateFormat('MMMM yyyy').format(monthStart);
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final firstWeekday = DateTime(year, month, 1).weekday; // 1 = Mon, 7 = Sun
    final leadingSpaces = firstWeekday - 1;

    final dailyTotals = provider.getDailyTotalsForMonth(year, month);

    final activeDay = (_selectedCalendarDay ?? DateTime.now().day).clamp(
      1,
      daysInMonth,
    );
    final daySelectedSpend = dailyTotals[activeDay] ?? 0.0;

    // 1. Calendar Card
    final calendarCard = Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0x0D000000), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08131B2E),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Month Header & Heatmap Legend
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: () => _shiftMonth(-1),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: AppPalette.adapt(
                          context,
                          Color(0xFFF2F3FF),
                          AppColorRole.subtle,
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.chevron_left,
                        size: 18,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF484D33),
                          AppColorRole.secondaryText,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    monthStr,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF212510),
                        AppColorRole.text,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => _shiftMonth(1),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: AppPalette.adapt(
                          context,
                          Color(0xFFF2F3FF),
                          AppColorRole.subtle,
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF484D33),
                          AppColorRole.secondaryText,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '<₹2000',
                        style: TextStyle(
                          fontSize: 10,
                          color: AppPalette.adapt(
                            context,
                            Color(0xFF484D33),
                            AppColorRole.secondaryText,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 8),
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: Color(0xFF426F8C),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '>₹2000',
                        style: TextStyle(
                          fontSize: 10,
                          color: AppPalette.adapt(
                            context,
                            Color(0xFF484D33),
                            AppColorRole.secondaryText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Day of Week Header
          Container(
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: AppPalette.adapt(
                context,
                const Color(0xFFF2F3FF),
                AppColorRole.subtle,
              ).withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children:
                  ['M', 'T', 'W', 'T', 'F', 'S', 'S'].map((d) {
                    final isWeekend = d == 'S';
                    return SizedBox(
                      width: 36,
                      child: Center(
                        child: Text(
                          d,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color:
                                isWeekend
                                    ? AppPalette.adapt(
                                      context,
                                      const Color(0xFF426F8C),
                                      AppColorRole.secondary,
                                    )
                                    : AppPalette.adapt(
                                      context,
                                      const Color(0xFF484D33),
                                      AppColorRole.secondaryText,
                                    ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
            ),
          ),
          const SizedBox(height: 8),
          // 7-Column Calendar Grid
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              crossAxisSpacing: 4,
              mainAxisSpacing: 4,
              childAspectRatio: 0.85,
            ),
            itemCount: leadingSpaces + daysInMonth,
            itemBuilder: (context, index) {
              if (index < leadingSpaces) {
                return const SizedBox();
              }

              final dayNumber = index - leadingSpaces + 1;
              final daySpend = dailyTotals[dayNumber];
              return _buildOriginalDayCell(dayNumber, daySpend, activeDay);
            },
          ),
          const SizedBox(height: 12),
          // Active Selection Detail Strip
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppPalette.adapt(
                context,
                const Color(0xFFF2F3FF),
                AppColorRole.subtle,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.event_available,
                      size: 18,
                      color: AppPalette.adapt(
                        context,
                        AppColors.primary,
                        AppColorRole.accent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${DateFormat('MMM').format(monthStart)} $activeDay, ${monthStart.year}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF212510),
                          AppColorRole.text,
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Text(
                      'Day Spend: ',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF484D33),
                          AppColorRole.secondaryText,
                        ),
                      ),
                    ),
                    Text(
                      '₹${daySelectedSpend.toStringAsFixed(2)}',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppPalette.adapt(
                          context,
                          AppColors.primary,
                          AppColorRole.accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );

    // 2. Outflows of Selected Date Card
    final outflowsCard = _buildSelectedDayOutflows(
      context,
      provider,
      year,
      month,
      activeDay,
    );

    if (Responsive.isDesktop(context)) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 6, child: calendarCard),
          const SizedBox(width: 16),
          Expanded(flex: 5, child: outflowsCard),
        ],
      );
    }

    return Column(
      children: [calendarCard, const SizedBox(height: 16), outflowsCard],
    );
  }

  Widget _buildOriginalDayCell(int day, double? spend, int selectedDay) {
    final isSelected = selectedDay == day;
    final hasSpend = spend != null && spend > 0;
    final isHigh = hasSpend && spend > 2000;

    final badgeText = '₹${(spend ?? 0).toInt()}';

    Color cellBg = AppPalette.adapt(
      context,
      const Color(0xFFF2F3FF),
      AppColorRole.subtle,
    );
    Color textColor = AppPalette.adapt(
      context,
      const Color(0xFF212510),
      AppColorRole.text,
    );
    Color badgeBg = AppPalette.adapt(
      context,
      const Color(0xFFEAEDFF),
      AppColorRole.subtle,
    );
    Color badgeColor = AppPalette.adapt(
      context,
      const Color(0xFF212510),
      AppColorRole.text,
    );

    if (isSelected) {
      cellBg = AppColors.primary;
      textColor = Colors.white;
      badgeBg = Colors.white;
      badgeColor = AppColors.primary;
    } else if (isHigh) {
      cellBg = const Color(0xFF6289A1).withValues(alpha: 0.15);
      textColor = AppPalette.of(context).secondary;
      badgeBg = const Color(0xFF426F8C);
      badgeColor = Colors.white;
    } else if (hasSpend) {
      cellBg = AppPalette.adapt(
        context,
        AppColors.primaryLight,
        AppColorRole.accentFill,
      );
      textColor = AppPalette.of(context).accent;
      badgeBg = AppPalette.adapt(
        context,
        AppColors.primaryLight,
        AppColorRole.accentFill,
      );
      badgeColor = AppPalette.of(context).accent;
    }

    return GestureDetector(
      onTap: () => setState(() => _selectedCalendarDay = day),
      child: Container(
        decoration: BoxDecoration(
          color: cellBg,
          borderRadius: BorderRadius.circular(10),
          border:
              isSelected
                  ? Border.all(color: AppColors.primary, width: 1.5)
                  : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '$day',
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                color: textColor,
              ),
            ),
            if (hasSpend) const SizedBox(height: 2),
            if (hasSpend)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    badgeText,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: badgeColor,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedDayOutflows(
    BuildContext context,
    ExpenseProvider provider,
    int year,
    int month,
    int day,
  ) {
    final selectedDate = DateTime(year, month, day);
    if (provider.isFamilyScope &&
        _familyDayKey != selectedDate.toIso8601String()) {
      _familyDayKey = selectedDate.toIso8601String();
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(provider.loadLedgerForDate(selectedDate)),
      );
    }
    final dayExpenses = provider.getExpensesForDate(selectedDate);
    final dayStr = DateFormat('MMM dd').format(selectedDate);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0x0D000000), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06131B2E),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  'Transactions for $dayStr',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppPalette.adapt(
                      context,
                      Color(0xFF212510),
                      AppColorRole.text,
                    ),
                  ),
                ),
                Builder(
                  builder: (ctx) {
                    final dayOutflows =
                        dayExpenses.where((e) => e.isExpense).length;
                    final dayInflows =
                        dayExpenses.where((e) => e.isIncome).length;
                    String subtitle =
                        '$dayOutflows Outflow${dayOutflows == 1 ? '' : 's'}';
                    if (dayOutflows > 0 && dayInflows > 0) {
                      subtitle =
                          '$dayOutflows Outflow${dayOutflows == 1 ? '' : 's'} • $dayInflows Inflow${dayInflows == 1 ? '' : 's'}';
                    } else if (dayInflows > 0) {
                      subtitle =
                          '$dayInflows Inflow${dayInflows == 1 ? '' : 's'}';
                    }
                    return Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: AppPalette.adapt(
                          context,
                          AppColors.primary,
                          AppColorRole.accent,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (provider.hasMoreForDate(selectedDate))
            TextButton(
              onPressed: () => provider.loadMoreForDate(selectedDate),
              child: const Text('Load more shared transactions for this day'),
            ),
          if (dayExpenses.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
              decoration: BoxDecoration(
                color: AppPalette.adapt(
                  context,
                  const Color(0xFFF2F3FF),
                  AppColorRole.subtle,
                ),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  Text(
                    'No transactions recorded on this date.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF6D7A72),
                        AppColorRole.muted,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ElevatedButton.icon(
                    onPressed: () => AddExpenseSheet.showForNewEntry(context),
                    icon: const Icon(Icons.add, size: 14),
                    label: const Text('Add Expense'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            ...dayExpenses.map((expense) {
              final timeStr = DateFormat('hh:mm a').format(expense.dateTime);
              final title =
                  expense.comment != null && expense.comment!.isNotEmpty
                      ? expense.comment!
                      : expense.category;

              return InkWell(
                onTap:
                    !provider.canEditExpense(expense)
                        ? null
                        : () => AddExpenseSheet.showToEdit(context, expense),
                onLongPress:
                    !provider.canEditExpense(expense)
                        ? null
                        : () =>
                            _confirmDeleteExpense(context, expense, provider),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppPalette.adapt(
                      context,
                      const Color(0xFFF2F3FF),
                      AppColorRole.subtle,
                    ).withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color:
                              expense.isIncome
                                  ? AppPalette.adapt(
                                    context,
                                    AppColors.primaryLight,
                                    AppColorRole.accentFill,
                                  )
                                  : const Color(
                                    0xFF426F8C,
                                  ).withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          CategoryIcons.get(expense.category),
                          color:
                              expense.isIncome
                                  ? AppPalette.adapt(
                                    context,
                                    AppColors.primary,
                                    AppColorRole.accent,
                                  )
                                  : AppPalette.adapt(
                                    context,
                                    const Color(0xFF426F8C),
                                    AppColorRole.secondary,
                                  ),
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppPalette.adapt(
                                  context,
                                  Color(0xFF212510),
                                  AppColorRole.text,
                                ),
                              ),
                            ),
                            Text(
                              '$timeStr • ${expense.category} (${expense.paymentMethod})',
                              style: TextStyle(
                                fontSize: 10,
                                color: AppPalette.adapt(
                                  context,
                                  Color(0xFF6D7A72),
                                  AppColorRole.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        expense.isIncome
                            ? '+₹${expense.amount.toStringAsFixed(2)}'
                            : '-₹${expense.amount.toStringAsFixed(2)}',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color:
                              expense.isIncome
                                  ? AppPalette.adapt(
                                    context,
                                    AppColors.primary,
                                    AppColorRole.accent,
                                  )
                                  : AppPalette.adapt(
                                    context,
                                    const Color(0xFF212510),
                                    AppColorRole.text,
                                  ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  void _confirmDeleteExpense(
    BuildContext context,
    Expense expense,
    ExpenseProvider provider,
  ) {
    if (!provider.canEditExpense(expense)) return;
    showDialog(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Delete Expense?'),
            content: Text(
              'Delete "${expense.category} - ₹${expense.amount}"? This cannot be undone.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () async {
                  Navigator.pop(ctx);
                  await provider.deleteExpense(expense.id!);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Expense deleted')),
                    );
                  }
                },
                child: Text(
                  'Delete',
                  style: TextStyle(
                    color: AppPalette.adapt(
                      context,
                      Color(0xFFA63832),
                      AppColorRole.danger,
                    ),
                  ),
                ),
              ),
            ],
          ),
    );
  }

  // --- 7. Breakdown View (Category Donut & Ranked List) ---
  // --- 7. Category Breakdown Section: Two Separate Expandable Cards (Expense & Income) ---
  Widget _buildCategoryBreakdownSection({
    required Map<String, double> categorySpendMap,
    required double totalSpent,
    required List<Expense> rangeExpenses,
    required Map<String, double> categoryIncomeMap,
    required double totalIncome,
    required List<Expense> rangeIncomes,
  }) {
    final currencyFmt = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹\u00A0',
      decimalDigits: 2,
    );
    final isDesktop = Responsive.isDesktop(context);

    // CARD 1: EXPENSE BREAKDOWN (Expandable)
    final expenseCard = Container(
      margin: EdgeInsets.only(bottom: isDesktop ? 0 : 16),
      decoration: BoxDecoration(
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: AppPalette.adapt(
            context,
            const Color(0xFFE2E8F0),
            AppColorRole.subtle,
          ),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x060F172A),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // Expandable Header
          InkWell(
            onTap:
                () => setState(
                  () =>
                      _isExpenseBreakdownExpanded =
                          !_isExpenseBreakdownExpanded,
                ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: AppPalette.adapt(
                            context,
                            const Color(0xFFFEF2F2),
                            AppColorRole.subtle,
                          ),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppPalette.adapt(
                              context,
                              const Color(0xFFE9B2A5),
                              AppColorRole.dangerFill,
                            ),
                            width: 1.2,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.arrow_upward_rounded,
                          size: 18,
                          color: AppPalette.adapt(
                            context,
                            Color(0xFFDC2626),
                            AppColorRole.danger,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Expense Breakdown',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppPalette.adapt(
                                context,
                                Color(0xFF212510),
                                AppColorRole.text,
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${currencyFmt.format(totalSpent)} • ${categorySpendMap.length} ${categorySpendMap.length == 1 ? "category" : "categories"}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppPalette.adapt(
                                context,
                                Color(0xFF64748B),
                                AppColorRole.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  AnimatedRotation(
                    turns: _isExpenseBreakdownExpanded ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 22,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF64748B),
                        AppColorRole.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Expanded Content
          if (_isExpenseBreakdownExpanded) ...[
            Divider(
              height: 1,
              color: AppPalette.adapt(
                context,
                Color(0xFFF1F5F9),
                AppColorRole.subtle,
              ),
            ),
            if (categorySpendMap.isEmpty)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Image.asset(
                      'assets/illustrations/first-transaction.webp',
                      height: 96,
                      excludeFromSemantics: true,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'No expense data available for this range',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppPalette.of(context).textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              )
            else
              _buildBreakdownCardContent(
                categoryMap: categorySpendMap,
                totalAmount: totalSpent,
                transactions: rangeExpenses,
                isIncome: false,
                currencyFmt: currencyFmt,
              ),
          ],
        ],
      ),
    );

    // CARD 2: INCOME BREAKDOWN (Expandable)
    final incomeCard = Container(
      margin: EdgeInsets.only(bottom: isDesktop ? 0 : 24),
      decoration: BoxDecoration(
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: AppPalette.adapt(
            context,
            const Color(0xFFE2E8F0),
            AppColorRole.subtle,
          ),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x060F172A),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // Expandable Header
          InkWell(
            onTap:
                () => setState(
                  () =>
                      _isIncomeBreakdownExpanded = !_isIncomeBreakdownExpanded,
                ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: AppPalette.adapt(
                            context,
                            AppColors.primaryLight,
                            AppColorRole.accentFill,
                          ),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppPalette.adapt(
                              context,
                              AppColors.primaryBorder,
                              AppColorRole.accentBorder,
                            ),
                            width: 1.2,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.arrow_downward_rounded,
                          size: 18,
                          color: AppPalette.adapt(
                            context,
                            AppColors.primaryDark,
                            AppColorRole.accent,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Income Breakdown',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppPalette.adapt(
                                context,
                                Color(0xFF212510),
                                AppColorRole.text,
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${currencyFmt.format(totalIncome)} • ${categoryIncomeMap.length} ${categoryIncomeMap.length == 1 ? "category" : "categories"}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppPalette.adapt(
                                context,
                                AppColors.primaryDark,
                                AppColorRole.accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  AnimatedRotation(
                    turns: _isIncomeBreakdownExpanded ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 22,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF64748B),
                        AppColorRole.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Expanded Content
          if (_isIncomeBreakdownExpanded) ...[
            Divider(
              height: 1,
              color: AppPalette.adapt(
                context,
                Color(0xFFF1F5F9),
                AppColorRole.subtle,
              ),
            ),
            if (context.read<ExpenseProvider>().isFamilyScope)
              const FamilyIncomeSharingTile(),
            if (categoryIncomeMap.isEmpty)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Image.asset(
                      'assets/illustrations/empty-income.webp',
                      height: 96,
                      excludeFromSemantics: true,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      context.read<ExpenseProvider>().isFamilyScope
                          ? 'No shared income for this period.'
                          : 'No income recorded for this period',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppPalette.of(context).textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              )
            else
              _buildBreakdownCardContent(
                categoryMap: categoryIncomeMap,
                totalAmount: totalIncome,
                transactions: rangeIncomes,
                isIncome: true,
                currencyFmt: currencyFmt,
              ),
          ],
        ],
      ),
    );

    if (isDesktop) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 24),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: expenseCard),
            const SizedBox(width: 16),
            Expanded(child: incomeCard),
          ],
        ),
      );
    }

    return Column(children: [expenseCard, incomeCard]);
  }

  Widget _buildBreakdownCardContent({
    required Map<String, double> categoryMap,
    required double totalAmount,
    required List<Expense> transactions,
    required bool isIncome,
    required NumberFormat currencyFmt,
  }) {
    final sortedCategories =
        categoryMap.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));

    // Prepare pie chart sections
    final palette = AppPalette.of(context);
    final selectedCategory =
        isIncome ? _selectedIncomeSliceCategory : _selectedExpenseSliceCategory;
    final activeIndex =
        selectedCategory == null
            ? -1
            : sortedCategories.indexWhere((e) => e.key == selectedCategory);
    final activeCategory =
        activeIndex >= 0 ? sortedCategories[activeIndex].key : null;

    const double chartHeight = 264;
    const double centerSpaceRadius = 46;
    const double baseRadius = 28;
    const double selectedRadius = 35;

    final List<PieChartSectionData> pieSections = [];
    final incomePalette = [
      AppColors.primary,
      const Color(0xFF677F40),
      const Color(0xFF89A264),
      const Color(0xFF547D78),
      const Color(0xFF739992),
      const Color(0xFF527E98),
    ];

    for (int i = 0; i < sortedCategories.length; i++) {
      final entry = sortedCategories[i];
      final color =
          isIncome
              ? incomePalette[i % incomePalette.length]
              : _palette[i % _palette.length];
      final pct = totalAmount > 0 ? (entry.value / totalAmount) * 100 : 0.0;
      final isSelected = i == activeIndex;

      pieSections.add(
        PieChartSectionData(
          color: color,
          value: entry.value,
          title: pct >= 8 ? '${pct.toStringAsFixed(0)}%' : '',
          radius: isSelected ? selectedRadius : baseRadius,
          borderSide:
              isSelected
                  ? BorderSide(color: palette.surface, width: 2.5)
                  : BorderSide.none,
          titleStyle: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
      );
    }

    Offset? calloutDirection;
    if (activeIndex >= 0 && totalAmount > 0) {
      double priorSum = 0;
      for (int i = 0; i < activeIndex; i++) {
        priorSum += sortedCategories[i].value;
      }
      final midDeg =
          -90.0 +
          ((priorSum + sortedCategories[activeIndex].value / 2) / totalAmount) *
              360.0;
      final theta = midDeg * math.pi / 180.0;
      calloutDirection = Offset(math.cos(theta), math.sin(theta));
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // Donut Chart
          SizedBox(
            height: chartHeight,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final chartCenter = Offset(
                  constraints.maxWidth / 2,
                  chartHeight / 2,
                );
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    PieChart(
                      PieChartData(
                        sections: pieSections,
                        sectionsSpace: 2,
                        centerSpaceRadius: centerSpaceRadius,
                        startDegreeOffset: -90,
                        pieTouchData: PieTouchData(
                          mouseCursorResolver: (event, response) {
                            final idx =
                                response?.touchedSection?.touchedSectionIndex ??
                                -1;
                            return idx >= 0
                                ? SystemMouseCursors.click
                                : MouseCursor.defer;
                          },
                          touchCallback: (event, response) {
                            final isTap = event is FlTapUpEvent;
                            final isLongPress = event is FlLongPressStart;
                            if (!isTap && !isLongPress) return;

                            final index =
                                response?.touchedSection?.touchedSectionIndex ??
                                -1;
                            if (index < 0 ||
                                index >= sortedCategories.length) {
                              if (activeCategory != null) {
                                setState(() {
                                  if (isIncome) {
                                    _selectedIncomeSliceCategory = null;
                                  } else {
                                    _selectedExpenseSliceCategory = null;
                                  }
                                });
                              }
                              return;
                            }

                            final tappedCategory = sortedCategories[index].key;
                            unawaited(AppHaptics.selectionPulse());
                            setState(() {
                              final nextCategory =
                                  isTap && tappedCategory == activeCategory
                                      ? null
                                      : tappedCategory;
                              if (isIncome) {
                                _selectedIncomeSliceCategory = nextCategory;
                              } else {
                                _selectedExpenseSliceCategory = nextCategory;
                              }
                            });
                          },
                        ),
                      ),
                    ),
                    IgnorePointer(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${sortedCategories.length}',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: AppPalette.adapt(
                                context,
                                const Color(0xFF212510),
                                AppColorRole.text,
                              ),
                            ),
                          ),
                          Text(
                            isIncome ? 'Sources' : 'Categories',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: AppPalette.adapt(
                                context,
                                const Color(0xFF64748B),
                                AppColorRole.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (activeIndex >= 0 && calloutDirection != null) ...[
                      Positioned(
                        left:
                            chartCenter.dx +
                            calloutDirection.dx *
                                (centerSpaceRadius + selectedRadius + 1) -
                            4,
                        top:
                            chartCenter.dy +
                            calloutDirection.dy *
                                (centerSpaceRadius + selectedRadius + 1) -
                            4,
                        child: IgnorePointer(
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: pieSections[activeIndex].color,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: palette.surface,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomSingleChildLayout(
                            delegate: _PieCalloutLayoutDelegate(
                              unitDirection: calloutDirection,
                              anchorRadius:
                                  centerSpaceRadius + selectedRadius + 8,
                            ),
                            child: _buildSliceCalloutBadge(
                              palette: palette,
                              color: pieSections[activeIndex].color,
                              category: sortedCategories[activeIndex].key,
                              amount: sortedCategories[activeIndex].value,
                              totalAmount: totalAmount,
                              currencyFmt: currencyFmt,
                              maxWidth: math.min(
                                184.0,
                                constraints.maxWidth * 0.56,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Text(
            isIncome
                ? 'Tap any income source below to filter transactions in Ledger'
                : 'Tap any category below to filter transactions in Ledger',
            style: TextStyle(
              fontSize: 10.5,
              color: AppPalette.adapt(
                context,
                Color(0xFF94A3B8),
                AppColorRole.muted,
              ),
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          Divider(
            height: 1,
            color: AppPalette.adapt(
              context,
              Color(0xFFF1F5F9),
              AppColorRole.subtle,
            ),
          ),
          const SizedBox(height: 8),

          // Ranked Category List
          ...sortedCategories.asMap().entries.map((indexed) {
            final entry = indexed.value;
            final pct = totalAmount > 0 ? (entry.value / totalAmount) : 0.0;
            final catColor = pieSections[indexed.key].color;
            final catIcon = CategoryIcons.get(entry.key);
            final txCount =
                transactions.where((e) => e.category == entry.key).length;

            return InkWell(
              onTap: () {
                _selectedCategoryFilter = entry.key;
                _selectedCategoryType =
                    isIncome ? TransactionType.income : TransactionType.expense;
                _setViewMode('list');
              },
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: catColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(catIcon, size: 18, color: catColor),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                entry.key,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppPalette.adapt(
                                    context,
                                    Color(0xFF212510),
                                    AppColorRole.text,
                                  ),
                                ),
                              ),
                              Text(
                                '$txCount transaction${txCount == 1 ? '' : 's'}',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppPalette.adapt(
                                    context,
                                    Color(0xFF64748B),
                                    AppColorRole.muted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              isIncome
                                  ? '+ ${currencyFmt.format(entry.value)}'
                                  : currencyFmt.format(entry.value),
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color:
                                    isIncome
                                        ? AppPalette.adapt(
                                          context,
                                          AppColors.primary,
                                          AppColorRole.accent,
                                        )
                                        : AppPalette.adapt(
                                          context,
                                          const Color(0xFF212510),
                                          AppColorRole.text,
                                        ),
                              ),
                            ),
                            Text(
                              '${(pct * 100).toStringAsFixed(1)}%',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color:
                                    isIncome
                                        ? AppPalette.adapt(
                                          context,
                                          AppColors.primary,
                                          AppColorRole.accent,
                                        )
                                        : AppPalette.adapt(
                                          context,
                                          const Color(0xFF64748B),
                                          AppColorRole.muted,
                                        ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.chevron_right,
                          size: 18,
                          color: AppPalette.adapt(
                            context,
                            Color(0xFFCBD5E1),
                            AppColorRole.muted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: pct,
                        backgroundColor: AppPalette.adapt(
                          context,
                          const Color(0xFFF1F5F9),
                          AppColorRole.subtle,
                        ),
                        valueColor: AlwaysStoppedAnimation<Color>(catColor),
                        minHeight: 5,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildSliceCalloutBadge({
    required AppPalette palette,
    required Color color,
    required String category,
    required double amount,
    required double totalAmount,
    required NumberFormat currencyFmt,
    required double maxWidth,
  }) {
    final pct = totalAmount > 0 ? (amount / totalAmount) * 100 : 0.0;
    final pctLabel =
        pct >= 10 || (pct - pct.roundToDouble()).abs() < 0.05
            ? pct.toStringAsFixed(0)
            : pct.toStringAsFixed(1);

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Container(
        key: ValueKey<String>('pie_slice_callout_$category'),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: palette.elevated,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: color.withValues(alpha: palette.isDark ? 0.65 : 0.45),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(
                alpha: palette.isDark ? 0.35 : 0.10,
              ),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    category,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '${currencyFmt.format(amount)} · $pctLabel%',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                height: 1.2,
                fontWeight: FontWeight.w600,
                color: palette.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PieCalloutLayoutDelegate extends SingleChildLayoutDelegate {
  final Offset unitDirection;
  final double anchorRadius;

  const _PieCalloutLayoutDelegate({
    required this.unitDirection,
    required this.anchorRadius,
  });

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final center = size.center(Offset.zero);
    final anchor = center + unitDirection * anchorRadius;
    final rawLeft = anchor.dx - (1 - unitDirection.dx) * 0.5 * childSize.width;
    final rawTop = anchor.dy - (1 - unitDirection.dy) * 0.5 * childSize.height;
    final maxLeft = math.max(4.0, size.width - childSize.width - 4.0);
    final maxTop = math.max(2.0, size.height - childSize.height - 2.0);
    return Offset(
      rawLeft.clamp(4.0, maxLeft).toDouble(),
      rawTop.clamp(2.0, maxTop).toDouble(),
    );
  }

  @override
  bool shouldRelayout(covariant _PieCalloutLayoutDelegate oldDelegate) =>
      oldDelegate.unitDirection != unitDirection ||
      oldDelegate.anchorRadius != anchorRadius;
}

/// Custom painter for unbroken, continuous timeline tracks with milestone nodes.
class _TimelineTrackPainter extends CustomPainter {
  final bool isFirst;
  final bool isLast;
  final int totalInDay;
  final bool isIncome;

  const _TimelineTrackPainter({
    required this.isFirst,
    required this.isLast,
    required this.totalInDay,
    required this.isIncome,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final centerY = size.height / 2;

    // Timeline spine paint (clean, crisp vertical track)
    final spinePaint =
        Paint()
          ..color = const Color(0xFFCBD5E1)
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round;

    // 1. Continuous Vertical Timeline Line
    if (totalInDay > 1) {
      if (!isFirst) {
        // Line from top of this cell down to node center
        canvas.drawLine(
          Offset(centerX, 0),
          Offset(centerX, centerY),
          spinePaint,
        );
      }
      if (!isLast) {
        // Line from node center down to bottom of this cell
        canvas.drawLine(
          Offset(centerX, centerY),
          Offset(centerX, size.height),
          spinePaint,
        );
      }
    } else {
      // Single transaction on this day: draw a vertical stem through the milestone node
      canvas.drawLine(
        Offset(centerX, centerY - 14),
        Offset(centerX, centerY + 14),
        spinePaint,
      );
    }

    // 2. Milestone Node
    final nodeColor = isIncome ? AppColors.primary : AppColors.primary;

    // Outer glow / halo ring
    final haloPaint =
        Paint()
          ..color = nodeColor.withValues(alpha: 0.16)
          ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(centerX, centerY), 7.5, haloPaint);

    // Inner solid milestone dot
    final dotPaint =
        Paint()
          ..color = nodeColor
          ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(centerX, centerY), 4.5, dotPaint);

    // Crisp white border ring
    final borderPaint =
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5;
    canvas.drawCircle(Offset(centerX, centerY), 4.5, borderPaint);

    // Center white micro-core
    final corePaint =
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(centerX, centerY), 1.8, corePaint);
  }

  @override
  bool shouldRepaint(covariant _TimelineTrackPainter oldDelegate) =>
      oldDelegate.isFirst != isFirst ||
      oldDelegate.isLast != isLast ||
      oldDelegate.totalInDay != totalInDay ||
      oldDelegate.isIncome != isIncome;
}
