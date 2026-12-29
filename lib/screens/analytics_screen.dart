import 'package:expense_tracker/services/usage_metrics.dart';
import '../widgets/analytics_period_bar.dart';
import '../widgets/common/reading_layout.dart';
import 'package:expense_tracker/widgets/walkthrough.dart';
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
import '../utils/analytics_comparison.dart';

class AnalyticsNavigationController extends ChangeNotifier {
  bool Function()? _canPop;
  bool Function()? _onPop;
  VoidCallback? _onResetHistory;

  void _attach({
    required bool Function() canPop,
    required bool Function() onPop,
    required VoidCallback onResetHistory,
  }) {
    _canPop = canPop;
    _onPop = onPop;
    _onResetHistory = onResetHistory;
  }

  void _detach(bool Function() onPop) {
    if (_onPop == onPop) {
      _canPop = null;
      _onPop = null;
      _onResetHistory = null;
    }
  }

  bool get canPop => _canPop?.call() ?? false;
  bool pop() => _onPop?.call() ?? false;
  void resetHistory() => _onResetHistory?.call();
  void _notifyChanged() => notifyListeners();
}

class _AnalyticsHistoryEntry {
  final String viewMode;
  final String? categoryFilter;
  final TransactionType? categoryType;
  final String? paymentFilter;
  final String searchQuery;
  final bool searchOpen;
  final String sortBy;

  const _AnalyticsHistoryEntry({
    required this.viewMode,
    required this.categoryFilter,
    required this.categoryType,
    required this.paymentFilter,
    required this.searchQuery,
    required this.searchOpen,
    required this.sortBy,
  });
}

class AnalyticsScreen extends StatefulWidget {
  final Widget? scrollHeader;
  final String initialViewMode;
  final ValueNotifier<String>? viewModeNotifier;
  final AnalyticsNavigationController? navigationController;

  const AnalyticsScreen({
    super.key,
    this.scrollHeader,
    this.initialViewMode = 'chart',
    this.viewModeNotifier,
    this.navigationController,
  });

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  // --- View Mode: 'list' (Ledger), 'calendar' (Calendar Grid), or 'chart' (Breakdown) ---
  late String _viewMode;
  final List<_AnalyticsHistoryEntry> _viewHistory = <_AnalyticsHistoryEntry>[];
  static const int _maxViewHistoryEntries = 8;
  final _reportScroll = ScrollController(keepScrollOffset: false);
  final _periodHeader = GlobalKey();

  // --- Date Range State ---
  late DateTimeRange _dateRange;

  late DateTime _calendarDate;

  // --- Filter & Search State ---
  String? _familyRangeKey;
  String? _familyDayKey;
  bool _familyLoading = false;
  String? _familyError;
  bool _searchOpen = false;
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
    UsageMetrics.report(_viewMode);
    widget.viewModeNotifier?.addListener(_onExternalViewModeChanged);
    widget.navigationController?._attach(
      canPop: _canPopInternallyCheck,
      onPop: _popInternal,
      onResetHistory: _resetInternalHistory,
    );
    final now = DateTime.now();
    _dateRange = AnalyticsPeriod.thisMonth.range(now);
    _calendarDate = DateUtils.dateOnly(now);
  }

  @override
  void didUpdateWidget(covariant AnalyticsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewModeNotifier != widget.viewModeNotifier) {
      oldWidget.viewModeNotifier?.removeListener(_onExternalViewModeChanged);
      widget.viewModeNotifier?.addListener(_onExternalViewModeChanged);
    }
    if (oldWidget.navigationController != widget.navigationController) {
      oldWidget.navigationController?._detach(_popInternal);
      widget.navigationController?._attach(
        canPop: _canPopInternallyCheck,
        onPop: _popInternal,
        onResetHistory: _resetInternalHistory,
      );
    }
  }

  bool _canPopInternallyCheck() => _searchOpen || _viewHistory.isNotEmpty;

  _AnalyticsHistoryEntry _captureHistorySnapshot() => _AnalyticsHistoryEntry(
    viewMode: _viewMode,
    categoryFilter: _selectedCategoryFilter,
    categoryType: _selectedCategoryType,
    paymentFilter: _selectedPaymentFilter,
    searchQuery: _searchQuery,
    searchOpen: _searchOpen,
    sortBy: _sortBy,
  );

  void _resetInternalHistory() {
    if (_viewHistory.isEmpty && !_searchOpen) return;
    if (!mounted) return;
    setState(() {
      _viewHistory.clear();
      if (_searchOpen) {
        _searchOpen = false;
        _searchController.clear();
        _searchQuery = '';
      }
    });
    widget.navigationController?._notifyChanged();
  }

  bool _popInternal() {
    if (!mounted) return false;
    if (_searchOpen) {
      setState(() {
        _searchOpen = false;
        _searchController.clear();
        _searchQuery = '';
      });
      widget.navigationController?._notifyChanged();
      return true;
    }
    if (_viewHistory.isEmpty) return false;
    final previous = _viewHistory.removeLast();
    if (_viewMode != previous.viewMode && _reportScroll.hasClients) {
      final height = _periodHeader.currentContext?.size?.height;
      if (height != null && _reportScroll.offset > height) {
        _reportScroll.jumpTo(height);
      }
    }
    if (_viewMode != previous.viewMode) UsageMetrics.report(previous.viewMode);
    setState(() {
      _viewMode = previous.viewMode;
      _selectedCategoryFilter = previous.categoryFilter;
      _selectedCategoryType = previous.categoryType;
      _selectedPaymentFilter = previous.paymentFilter;
      _searchQuery = previous.searchQuery;
      _searchOpen = previous.searchOpen;
      _searchController.text = previous.searchQuery;
      _sortBy = previous.sortBy;
    });
    if (widget.viewModeNotifier != null &&
        widget.viewModeNotifier!.value != previous.viewMode) {
      widget.viewModeNotifier!.value = previous.viewMode;
    }
    widget.navigationController?._notifyChanged();
    return true;
  }

  void _onExternalViewModeChanged() {
    final nextMode = widget.viewModeNotifier?.value;
    if (nextMode != null && nextMode != _viewMode && mounted) {
      _setViewMode(nextMode, recordHistory: false);
    }
  }

  void _setViewMode(
    String mode, {
    bool recordHistory = true,
    VoidCallback? beforeCommit,
  }) async {
    if (mode == 'calendar' &&
        (!await MembershipAccess.allowPlus(context, 'Spending calendar') ||
            !mounted)) {
      return;
    }
    if (_viewMode != mode && _reportScroll.hasClients) {
      // Start the new section at its first row without bringing a hidden header back.
      final height = _periodHeader.currentContext?.size?.height;
      if (height != null && _reportScroll.offset > height) {
        _reportScroll.jumpTo(height);
      }
    }
    if (_viewMode != mode) UsageMetrics.report(mode);
    final snapshot =
        recordHistory && _viewMode != mode ? _captureHistorySnapshot() : null;
    setState(() {
      if (recordHistory) {
        if (mode == 'chart') {
          _viewHistory.clear();
        } else if (snapshot != null) {
          if (_viewHistory.isEmpty ||
              _viewHistory.last.viewMode != snapshot.viewMode) {
            _viewHistory.add(snapshot);
            if (_viewHistory.length > _maxViewHistoryEntries) {
              _viewHistory.removeAt(0);
            }
          }
        }
      }
      beforeCommit?.call();
      _viewMode = mode;
    });
    if (widget.viewModeNotifier != null &&
        widget.viewModeNotifier!.value != mode) {
      widget.viewModeNotifier!.value = mode;
    }
    widget.navigationController?._notifyChanged();
  }

  @override
  void dispose() {
    widget.viewModeNotifier?.removeListener(_onExternalViewModeChanged);
    widget.navigationController?._detach(_popInternal);
    _reportScroll.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _applyPeriod(DateTimeRange range) {
    final today = DateUtils.dateOnly(DateTime.now());
    setState(() {
      _dateRange = range;
      _calendarDate =
          today.isBefore(range.start) || today.isAfter(range.end)
              ? range.start
              : today;
      _selectedExpenseSliceCategory = null;
      _selectedIncomeSliceCategory = null;
    });
  }

  bool _canShiftMonth(int offset) {
    final month = DateTime(_calendarDate.year, _calendarDate.month + offset);
    if (month.year < 2020 || month.year > DateTime.now().year + 5) return false;
    if (_dateRange == AnalyticsPeriod.thisMonth.range(_calendarDate)) {
      return true;
    }
    return !month.isAfter(_dateRange.end) &&
        DateTime(month.year, month.month + 1).isAfter(_dateRange.start);
  }

  void _shiftMonth(int offset) {
    final month = DateTime(_calendarDate.year, _calendarDate.month + offset);
    if (DateUtils.isSameMonth(_dateRange.start, _dateRange.end)) {
      _applyPeriod(AnalyticsPeriod.thisMonth.range(month));
    } else {
      setState(() {
        _calendarDate =
            month.isBefore(_dateRange.start) ? _dateRange.start : month;
      });
    }
  }

  void _showFilterOptionsSheet(
    BuildContext context,
    Map<String, double> categories,
    int count,
  ) {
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
              child: SingleChildScrollView(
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
                          'Filter & sort',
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
                              _selectedCategoryFilter = null;
                              _selectedCategoryType = null;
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
                    _buildCategoryChipsRow(
                      categories,
                      count,
                      () => setModalState(() {}),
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

  void _clearAllFilters() {
    setState(() {
      _searchQuery = '';
      _selectedCategoryFilter = null;
      _selectedCategoryType = null;
      _selectedPaymentFilter = null;
      _searchController.clear();
      _searchOpen = false;
      _sortBy = 'date_desc';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ExpenseProvider>(
      builder: (context, provider, child) {
        final comparison = AnalyticsComparison.forMonth(
          _dateRange,
          DateTime.now(),
        );
        if (provider.isFamilyScope) {
          final requestedStart = comparison?.start ?? _dateRange.start;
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
                if (mounted && _familyRangeKey == key) {
                  _familyError =
                      'Family analytics could not load. Tap Retry to try again.';
                }
              } finally {
                if (mounted && _familyRangeKey == key) {
                  setState(() => _familyLoading = false);
                }
              }
            });
          }
          if (_familyLoading || _familyError != null) {
            return _report(context, provider, [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: _familyLoading
                        ? const CircularProgressIndicator()
                        : Column(
                            children: [
                              Text(_familyError!),
                              TextButton(
                                onPressed: () => setState(() => _familyRangeKey = null),
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
            ]);
          }
        }
        // Transactions strictly within the selected period.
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

        // Family category totals can include private amounts. Only show permitted rows.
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

        // Total Expenses: Strictly expenses (NEVER includes salary / income!)
        final totalSpent = rangeExpenses.fold(0.0, (sum, e) => sum + e.amount);
        final totalIncome = rangeIncomes.fold(0.0, (sum, e) => sum + e.amount);
        final hasActiveFilters =
            _viewMode == 'list' &&
            (_selectedCategoryFilter != null ||
                _selectedPaymentFilter != null ||
                _searchQuery.isNotEmpty ||
                _sortBy != 'date_desc');

        final previous =
            comparison == null
                ? <Expense>[]
                : provider.analysisForRange(
                  comparison.start,
                  provider.isFamilyScope
                      ? _dateRange.start.subtract(
                        const Duration(milliseconds: 1),
                      )
                      : comparison.end,
                );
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

        final scaffold = Walkthrough(
          'analytics.$_viewMode',
          child: Scaffold(
            backgroundColor: AppPalette.adapt(
              context,
              AppColors.background,
              AppColorRole.background,
            ),
            body: _report(context, provider, [
              if (_viewMode == 'list')
                SliverToBoxAdapter(
                  child: ResponsiveCenter(
                    maxWidth: AppBreakpoints.contentMaxWidth,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: _transactionTools(
                      ledgerAll.length,
                      hasActiveFilters,
                      provider.hasMoreLedger,
                      categorySpendMap,
                      ledgerSource.length,
                    ),
                  ),
                ),
              SliverPadding(
                padding: Responsive.pagePadding(
                  context,
                  bottomMobile: 16,
                  bottomWeb: 32,
                ).copyWith(top: 4),
                sliver: SliverToBoxAdapter(
                  child: ResponsiveCenter(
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

                        if (_viewMode == 'list') ...[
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
                            comparison: comparison,
                            previous: previous,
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
                ),
              ),
            ]),
          ),
        );
        if (widget.navigationController != null) {
          return scaffold;
        }
        return PopScope(
          canPop: !_canPopInternallyCheck(),
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _popInternal();
          },
          child: scaffold,
        );
      },
    );
  }

  Widget _report(
    BuildContext context,
    ExpenseProvider provider,
    List<Widget> content,
  ) {
    return CustomScrollView(
      key: ValueKey(_dateRange),
      controller: _reportScroll,
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            key: _periodHeader,
            children: [
              if (widget.scrollHeader != null) widget.scrollHeader!,
              _buildHeaderControls(context),
              if (provider.isFamilyScope) const FamilyMemberFilter(),
            ],
          ),
        ),
        PinnedHeaderSliver(
          child: ColoredBox(
            color: AppPalette.of(context).background,
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: _buildModeSwitcher(),
            ),
          ),
        ),
        ...content,
      ],
    );
  }

  Widget _buildHeaderControls(BuildContext context) => ResponsiveCenter(
    maxWidth: AppBreakpoints.contentMaxWidth,
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    child: AnalyticsPeriodBar(range: _dateRange, onChanged: _applyPeriod),
  );

  Widget _buildModeSwitcher() {
    final palette = AppPalette.of(context);
    return Align(
      alignment:
          Responsive.useWebRail(context)
              ? Alignment.centerLeft
              : Alignment.center,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 480),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: palette.accentFill,
          borderRadius: BorderRadius.circular(14),
        ),
        child: ReadingTabs(minimum: 270, child: Row(
          children: [
            for (final mode
                in const {
                  'chart': 'Overview',
                  'list': 'Transactions',
                  'calendar': 'Calendar',
                }.entries)
              Expanded(
                flex: mode.key == 'list' ? 13 : 10,
                child: Semantics(
                  selected: mode.key == _viewMode,
                  button: true,
                  child: Material(
                    color:
                        mode.key == _viewMode
                            ? AppPalette.adapt(
                              context,
                              Colors.white,
                              AppColorRole.surface,
                            )
                            : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(11),
                      onTap: () {
                        if (mode.key == 'list') _clearAllFilters();
                        _setViewMode(mode.key);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 12,
                          horizontal: 2,
                        ),
                        child: Text(
                          mode.value,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: ReadingLayout.tab,
                            fontWeight:
                                mode.key == _viewMode
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                            color:
                                mode.key == _viewMode
                                    ? palette.accent
                                    : palette.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        )),
      ),
    );
  }

  Widget _transactionTools(
    int count,
    bool filtered,
    bool more,
    Map<String, double> categories,
    int allCount,
  ) {
    final palette = AppPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (_viewHistory.isNotEmpty)
              IconButton(
                tooltip: 'Back to previous view',
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 17),
                onPressed: _popInternal,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${filtered ? "Matching" : "All"} transactions · $count${more ? "+" : ""}',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Search transactions',
              icon: Icon(_searchOpen ? Icons.close : Icons.search),
              onPressed: () {
                setState(() {
                  _searchOpen = !_searchOpen;
                  if (!_searchOpen) {
                    _searchController.clear();
                    _searchQuery = '';
                  }
                });
                widget.navigationController?._notifyChanged();
              },
            ),
            IconButton(
              tooltip: 'Filter and sort',
              icon: const Icon(Icons.tune_rounded),
              onPressed:
                  () => _showFilterOptionsSheet(context, categories, allCount),
            ),
          ],
        ),
        if (_searchOpen)
          TextField(
            autofocus: true,
            controller: _searchController,
            decoration: const InputDecoration(
              hintText: 'Search notes, categories or amounts',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (v) => setState(() => _searchQuery = v.trim()),
          ),
        if (filtered) _buildActiveFilterBanner(),
      ],
    );
  }

  Widget _breakdownHeader({
    required bool income,
    required double total,
    required bool expanded,
    required VoidCallback toggle,
    required double? change,
    required String? period,
  }) {
    final palette = AppPalette.of(context);
    final positive = change != null && change > 0;
    final color =
        change == null || change == 0
            ? palette.textMuted
            : positive == income
            ? palette.accent
            : palette.danger;
    final pct =
        change != null && change.abs() < 1
            ? '<1'
            : change?.abs().round().toString();
    final amount = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: total == total.roundToDouble() ? 0 : 2,
    );
    return Semantics(
      expanded: expanded,
      button: true,
      child: InkWell(
        onTap: toggle,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      income ? 'Income Breakdown' : 'Expense Breakdown',
                      style: TextStyle(
                        fontSize: ReadingLayout.section,
                        color: palette.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Text(
                        amount.format(total),
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.7,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                    if (change != null && period != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        change == 0
                            ? 'Same as $period'
                            : '${positive ? "↑" : "↓"} $pct% ${positive ? "more" : "less"} than $period',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: color,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              CircleAvatar(
                radius: 16,
                backgroundColor: palette.accentFill,
                child: Icon(
                  expanded
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  size: 20,
                  color: palette.accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryChipsRow(
    Map<String, double> categorySpendMap,
    int totalCount,
    VoidCallback refresh,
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
                    refresh();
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
                    refresh();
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
              'Show all',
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
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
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

  // Group transactions by day without repeating dates or category details.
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
              'No transactions found',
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

    final groups = <DateTime, List<Expense>>{};
    for (final e in sorted) {
      (groups[DateUtils.dateOnly(e.dateTime)] ??= []).add(e);
    }
    final palette = AppPalette.of(context);
    final format = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 2,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final group in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 0, 8),
            child: Text(
              DateFormat(
                _dateRange.start.year == _dateRange.end.year
                    ? 'EEE d MMM'
                    : 'EEE d MMM yyyy',
              ).format(group.key),
              style: TextStyle(
                color: palette.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Material(
            color: AppPalette.adapt(
              context,
              Colors.white,
              AppColorRole.surface,
            ),
            borderRadius: BorderRadius.circular(17),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (index, expense) in group.value.indexed) ...[
                  if (index > 0)
                    Divider(height: 1, indent: 64, color: palette.border),
                  _transactionRow(expense, provider, format),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _transactionRow(
    Expense expense,
    ExpenseProvider provider,
    NumberFormat format,
  ) {
    final palette = AppPalette.of(context);
    final note = expense.comment?.trim() ?? '';
    final editable = provider.canEditExpense(expense);
    final prefix =
        expense.isTransfer
            ? '↔ '
            : expense.isIncome
            ? '+ '
            : '';
    return InkWell(
      onTap:
          editable ? () => AddExpenseSheet.showToEdit(context, expense) : null,
      onLongPress:
          editable
              ? () => _confirmDeleteExpense(context, expense, provider)
              : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
        child: Row(
          children: [
            _buildMerchantAvatar(expense),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                note.isEmpty ? expense.category : note,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: palette.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width.clamp(0, 720) * .37,
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Text(
                  '$prefix${format.format(expense.amount)}',
                  style: TextStyle(
                    color:
                        expense.isIncome ? palette.accent : palette.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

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
    final monthStart = _calendarDate;
    final year = monthStart.year;
    final month = monthStart.month;
    final monthStr = DateFormat('MMMM yyyy').format(monthStart);
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final firstWeekday = DateTime(year, month, 1).weekday; // 1 = Mon, 7 = Sun
    final leadingSpaces = firstWeekday - 1;

    final dailyTotals = provider.getDailyTotalsForMonth(year, month);

    final activeDay = _calendarDate.day;
    final daySelectedSpend = dailyTotals[activeDay] ?? 0.0;

    // 1. Calendar Card
    final calendarCard = TourTip(
      5,
      'Explore daily spending',
      'Select a day to see its spending and the transactions below.',
      child: Container(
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
                      onTap: _canShiftMonth(-1) ? () => _shiftMonth(-1) : null,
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
                          color: !_canShiftMonth(-1) ? Theme.of(context).disabledColor : AppPalette.adapt(
                            context,
                            Color(0xFF484D33),
                            AppColorRole.secondaryText,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(child: Text(textAlign: TextAlign.center,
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
                    )),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: _canShiftMonth(1) ? () => _shiftMonth(1) : null,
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
                          color: !_canShiftMonth(1) ? Theme.of(context).disabledColor : AppPalette.adapt(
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
                    return Expanded(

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
            LayoutBuilder(builder: (context, constraints) {
              // All seven columns use one numeric scale, including the selected border.
              final width = (constraints.maxWidth - 24) / 7;
              final maxScale = ((width - 3) / 17).clamp(1.0, 3.0);
              return MediaQuery.withClampedTextScaling(maxScaleFactor: maxScale, child: GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                crossAxisSpacing: 4,
                mainAxisSpacing: 4,
                mainAxisExtent: ReadingLayout.tight(context, MediaQuery.sizeOf(context).width, 340)
                    ? MediaQuery.textScalerOf(context).scale(12) * 1.6 + 20
                    : null,
                childAspectRatio: 0.85,
              ),
              itemCount: leadingSpaces + daysInMonth,
              itemBuilder: (context, index) {
                if (index < leadingSpaces) {
                  return const SizedBox();
                }

                final dayNumber = index - leadingSpaces + 1;
                final date = DateTime(year, month, dayNumber);
                if (date.isBefore(_dateRange.start) || date.isAfter(_dateRange.end)) {
                  return Center(child: Text('$dayNumber', style: TextStyle(
                    fontSize: 12, color: AppPalette.of(context).textMuted.withValues(alpha: .55),
                  )));
                }
                final daySpend = dailyTotals[dayNumber];
                return _buildOriginalDayCell(dayNumber, daySpend, activeDay);
              },
            )); }),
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
              child: FlowHeader(

                children: [
                  Wrap(crossAxisAlignment: WrapCrossAlignment.center,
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
                  Wrap(crossAxisAlignment: WrapCrossAlignment.center,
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
      ),
    );

    // 2. Outflows of Selected Date Card
    final outflowsCard = TourTip(
      6,
      'Selected day',
      'Review the entries that make up the total for the day you selected.',
      child: _buildSelectedDayOutflows(
        context,
        provider,
        year,
        month,
        activeDay,
      ),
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
      onTap: () => setState(() => _calendarDate = DateTime(_calendarDate.year, _calendarDate.month, day)),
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
            if (hasSpend && ReadingLayout.tight(context, MediaQuery.sizeOf(context).width, 340))
              Semantics(label: badgeText, child: Container(width: 6, height: 6,
                decoration: BoxDecoration(shape: BoxShape.circle, color: badgeColor)))
            else if (hasSpend)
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
    required AnalyticsComparison? comparison,
    required List<Expense> previous,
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
          TourTip(
            3,
            'Expense breakdown',
            'Tap a slice for details or a row to see transactions. Collapse the chart to keep just the total and trend.',
            child: _breakdownHeader(
              income: false,
              total: totalSpent,
              expanded: _isExpenseBreakdownExpanded,
              change: comparison?.change(
                rangeExpenses,
                previous,
                income: false,
              ),
              period: comparison?.label,
              toggle:
                  () => setState(
                    () =>
                        _isExpenseBreakdownExpanded =
                            !_isExpenseBreakdownExpanded,
                  ),
            ),
          ),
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
          TourTip(
            4,
            'Income breakdown',
            'Tap a slice for details or a row to see transactions. Collapse the chart to keep just the total and trend.',
            child: _breakdownHeader(
              income: true,
              total: totalIncome,
              expanded: _isIncomeBreakdownExpanded,
              change: comparison?.change(rangeIncomes, previous, income: true),
              period: comparison?.label,
              toggle:
                  () => setState(
                    () =>
                        _isIncomeBreakdownExpanded =
                            !_isIncomeBreakdownExpanded,
                  ),
            ),
          ),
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
              const LegacyIncomeConsent(),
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
    final largeLabels = MediaQuery.textScalerOf(context).scale(10.5) > 14;
    final double centerSpaceRadius = largeLabels ? 58 : 46;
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
                            if (index < 0 || index >= sortedCategories.length) {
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
                            if (isTap || tappedCategory != activeCategory) {
                              unawaited(AppHaptics.chartPulse());
                            }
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
                            sortedCategories.length == 1
                                ? (isIncome ? 'Source' : 'Category')
                                : (isIncome ? 'Sources' : 'Categories'),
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
                ? 'Tap any income source below to see matching transactions'
                : 'Tap any category below to see matching transactions',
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
            final txCount = transactions
                .where((e) => e.category == entry.key)
                .fold<int>(0, (n, e) => n + e.recordCount);

            return InkWell(
              onTap: () {
                _setViewMode(
                  'list',
                  beforeCommit: () {
                    _searchQuery = '';
                    _selectedPaymentFilter = null;
                    _searchController.clear();
                    _searchOpen = false;
                    _sortBy = 'date_desc';
                    _selectedCategoryFilter = entry.key;
                    _selectedCategoryType =
                        isIncome
                            ? TransactionType.income
                            : TransactionType.expense;
                  },
                );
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
