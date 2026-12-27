import '../widgets/common/reading_layout.dart';
import 'package:expense_tracker/widgets/walkthrough.dart';
import 'package:expense_tracker/core/theme/app_palette.dart';
import '../widgets/common/animated_progress.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../services/membership_access.dart';
import '../services/gmail_alerts.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/expense.dart';
import '../providers/expense_provider.dart';
import '../providers/family_app_scope.dart';
import '../widgets/add_expense_sheet.dart';
import '../widgets/receipt_attachment_sheet.dart';
import '../providers/budget_provider.dart';
import 'budget_screen.dart';
import 'analytics_screen.dart';
import 'category_detail_screen.dart';
import '../utils/category_icons.dart';
import '../widgets/reminder_carousel_banner.dart';
import '../widgets/dashboard_shimmer.dart';
import '../providers/split_provider.dart';
import '../models/split_models.dart';
import 'split/split_group_detail_screen.dart';
import '../core/theme/app_colors.dart';
import '../core/utils/responsive.dart';
import '../widgets/common/responsive_layout.dart';

class DashboardScreen extends StatefulWidget {
  final void Function(String analyticsMode)? onOpenAnalytics;
  final VoidCallback? onOpenReminders;
  final VoidCallback? onOpenBudgets;

  const DashboardScreen({
    super.key,
    this.onOpenAnalytics,
    this.onOpenReminders,
    this.onOpenBudgets,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _isSafeguardsDismissed = false;
  bool _isPullRefreshing = false;
  Timer? _dayChangeTimer;

  void _openAnalytics(BuildContext context, String mode) {
    if (widget.onOpenAnalytics != null) {
      widget.onOpenAnalytics!(mode);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder:
            (_) => Scaffold(
              appBar: AppBar(
                title: Text(switch (mode) {
                  'chart' => 'Breakdown',
                  'calendar' => 'Calendar',
                  _ => 'Ledger',
                }),
                backgroundColor: AppPalette.adapt(
                  context,
                  Colors.white,
                  AppColorRole.surface,
                ),
                foregroundColor: AppPalette.adapt(
                  context,
                  const Color(0xFF212510),
                  AppColorRole.text,
                ),
                elevation: 0,
              ),
              body: AnalyticsScreen(initialViewMode: mode),
            ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _scheduleDayRefresh();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<ExpenseProvider>().prepareHome();
    });
    _loadDismissedState();
  }

  void _scheduleDayRefresh() {
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    _dayChangeTimer?.cancel();
    _dayChangeTimer = Timer(tomorrow.difference(now), () {
      if (!mounted) return;
      setState(() {});
      _scheduleDayRefresh();
    });
  }

  @override
  void dispose() {
    _dayChangeTimer?.cancel();
    super.dispose();
  }

  String get _dismissedPrefKey {
    final now = DateTime.now();
    return 'budget_safeguards_dismissed_${now.year}_${now.month}';
  }

  Future<void> _loadDismissedState() async {
    final prefs = await SharedPreferences.getInstance();
    final dismissed = prefs.getBool(_dismissedPrefKey) ?? false;
    if (mounted && dismissed) {
      setState(() {
        _isSafeguardsDismissed = true;
      });
    }
  }

  Future<void> _setSafeguardsDismissed(bool dismissed) async {
    setState(() {
      _isSafeguardsDismissed = dismissed;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_dismissedPrefKey, dismissed);
  }

  void _dismissSafeguards(BuildContext context) {
    _setSafeguardsDismissed(true);

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text(
          'Budget Safeguards alert dismissed',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        action: SnackBarAction(
          label: 'Undo',
          textColor: AppPalette.adapt(
            context,
            AppColors.primaryLight,
            AppColorRole.accentFill,
          ),
          onPressed: () => _setSafeguardsDismissed(false),
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  String _formatPercent(double p) {
    if (p < 100.0 && p >= 99.95) {
      return '99.9';
    }
    final s = p.toStringAsFixed(1);
    if (s.endsWith('.0')) {
      return p.toStringAsFixed(0);
    }
    return s;
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ExpenseProvider>(
      builder: (context, provider, child) {
        if (provider.isLoading && provider.expenses.isEmpty) {
          return const DashboardShimmer();
        }

        final isDesktop = Responsive.isDesktop(context);
        final pagePad = Responsive.pagePadding(context, bottomMobile: 16);

        Widget? activeTripBanner;
        SplitProvider? sp;
        try {
          sp = Provider.of<SplitProvider>(context);
        } catch (_) {}
        final activeGroup = sp?.activeTripGroup;
        if (sp != null && sp.isTripModeActive && activeGroup != null) {
          activeTripBanner = _buildTripModeBanner(context, activeGroup, sp);
        }

        return RefreshIndicator(
          onRefresh: () async {
            if (mounted) setState(() => _isPullRefreshing = true);
            try {
              await provider.refreshFromPull();
              if (mounted && GmailAlerts.instance.enabled) {
                await GmailAlerts.instance.check(force: true);
              }
            } finally {
              if (mounted) setState(() => _isPullRefreshing = false);
            }
          },
          color: Colors.transparent,
          backgroundColor: Colors.transparent,
          elevation: 0,
          displacement: 12,
          strokeWidth: 1.0,
          child: ListView(
            padding: pagePad,
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              ResponsiveCenter(
                maxWidth: isDesktop ? AppBreakpoints.contentMaxWidth : 820,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AnimatedSize(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      child:
                          _isPullRefreshing
                              ? _buildPremiumSyncBanner(context, provider)
                              : const SizedBox.shrink(),
                    ),
                    // 1. Executive Header & Greeting Pill
                    _buildGreetingRow(context),
                    const SizedBox(height: 14),

                    if (activeTripBanner != null) activeTripBanner,

                    if (provider.analysisExpenses.isEmpty) ...[
                      TourTip(4, 'Stay ahead of bills', 'Mark a bill paid or snooze it for later. Use the arrows to see other reminders.', child: ReminderCarouselBanner(
                        margin: const EdgeInsets.only(bottom: 10),
                        onTapBanner: widget.onOpenReminders,
                      )),
                      _buildBudgetSnapshotCard(context, provider),
                      if (context.watch<FamilyAppScope?>()?.selectedMember !=
                          null)
                        const Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'No shared transactions to show for this member.',
                          ),
                        )
                      else
                        TourTip(6, 'Start your ledger', 'Once you add a transaction, Home shows your spending and recent entries here.', child: _buildFirstTransactionCard(context)),
                    ] else if (isDesktop) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 7,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                TourTip(2, 'Your monthly spending', 'See how much you have spent this month and how many purchases make up the total.', child: _buildTopSpendHeroCard(context, provider)),
                                const SizedBox(height: 14),
                                _buildBudgetSnapshotCard(context, provider),
                                TourTip(5, 'Where your money goes', 'Compare categories by colour. Open View All to explore the breakdown.', child: _buildWhereYouSpendCard(context, provider)),
                              ],
                            ),
                          ),
                          const SizedBox(width: 20),
                          Expanded(
                            flex: 5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                TourTip(4, 'Stay ahead of bills', 'Mark a bill paid or snooze it for later. Use the arrows to see other reminders.', child: ReminderCarouselBanner(
                                  margin: const EdgeInsets.only(bottom: 14),
                                  onTapBanner: widget.onOpenReminders,
                                )),
                                TourTip(6, 'Today’s transactions', 'Review recent entries here. Tap one to check the details or make a correction.', child: _buildVerifiedLedgerSection(context, provider)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ] else ...[
                      TourTip(2, 'Your monthly spending', 'See how much you have spent this month and how many purchases make up the total.', child: _buildTopSpendHeroCard(context, provider)),
                      const SizedBox(height: 10),
                      TourTip(4, 'Stay ahead of bills', 'Mark a bill paid or snooze it for later. Use the arrows to see other reminders.', child: ReminderCarouselBanner(
                        margin: const EdgeInsets.only(bottom: 10),
                        onTapBanner: widget.onOpenReminders,
                      )),
                      _buildBudgetSnapshotCard(context, provider),
                      TourTip(5, 'Where your money goes', 'Compare categories by colour. Open View All to explore the breakdown.', child: _buildWhereYouSpendCard(context, provider)),
                      const SizedBox(height: 16),
                      TourTip(6, 'Today’s transactions', 'Review recent entries here. Tap one to check the details or make a correction.', child: _buildVerifiedLedgerSection(context, provider)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPremiumSyncBanner(
    BuildContext context,
    ExpenseProvider provider,
  ) {
    final accent = AppPalette.adapt(
      context,
      AppColors.primary,
      AppColorRole.accent,
    );
    final label =
        provider.isFamilyScope
            ? 'Refreshing family ledger…'
            : 'Syncing latest transactions…';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        color: AppPalette.adapt(
          context,
          AppColors.primary.withValues(alpha: 0.08),
          AppColorRole.subtle,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accent.withValues(alpha: 0.22),
          width: 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(Icons.sync_rounded, size: 16, color: accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppPalette.adapt(
                      context,
                      AppColors.textPrimary,
                      AppColorRole.text,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              minHeight: 3,
              backgroundColor: accent.withValues(alpha: 0.14),
              valueColor: AlwaysStoppedAnimation<Color>(accent),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTripModeBanner(
    BuildContext context,
    SplitGroup group,
    SplitProvider sp,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF414C1B), AppColors.primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x24586524),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => SplitGroupDetailScreen(group: group),
              ),
            );
          },
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.flight_takeoff_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              'Trip Mode: ${group.name}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 14.5,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: Color(0xFFA0BC78),
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'New expenses route to this split group • Tap to view',
                        style: TextStyle(
                          color: AppPalette.adapt(
                            context,
                            Color(0xFFEEF1DA),
                            AppColorRole.muted,
                          ),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppPalette.adapt(
                      context,
                      Colors.white,
                      AppColorRole.surface,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Open',
                    style: TextStyle(
                      color: AppPalette.adapt(
                        context,
                        AppColors.primary,
                        AppColorRole.accent,
                      ),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // --- 1. Executive Header & Greeting Pill ---
  Widget _buildGreetingRow(BuildContext context) {
    final now = DateTime.now();
    final firstDay = DateTime(now.year, now.month, 1);
    final lastDay = DateTime(now.year, now.month + 1, 0);
    final dateRangeStr =
        '${DateFormat('MMM 1').format(firstDay)} – ${DateFormat('MMM d').format(lastDay)}';

    final hour = now.hour;
    final timeGreeting =
        hour < 12
            ? 'Good morning'
            : hour < 17
            ? 'Good afternoon'
            : 'Good evening';

    return ReadingPair(minimum: 337, leading: Text(
            timeGreeting,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: AppPalette.adapt(
                context,
                const Color(0xFF212510),
                AppColorRole.text,
              ),
              letterSpacing: -0.5,
            ),
          ), trailing:
        TourTip(3, 'Explore a day', 'Tap the date range to open the spending calendar and check individual days.', child: Semantics(
          button: true,
          label: 'Open calendar',
          child: GestureDetector(
            onTap: () async {
              if (await MembershipAccess.allowPlus(context, 'Spending calendar') &&
                  context.mounted) {
                _openAnalytics(context, 'calendar');
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppPalette.adapt(
                  context,
                  const Color(0xFFF2F3FF),
                  AppColorRole.subtle,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x08000000),
                    blurRadius: 4,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.calendar_today,
                    size: 14,
                    color: Color(0xFF006577),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    dateRangeStr,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF484D33),
                        AppColorRole.secondaryText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        )),

    );
  }

  // --- 2. Monthly Category Budget Snapshot Card ---
  Widget _buildBudgetSnapshotCard(
    BuildContext context,
    ExpenseProvider provider,
  ) {
    if (_isSafeguardsDismissed) return const SizedBox.shrink();

    final budgetProvider = context.watch<BudgetProvider>();
    final budgets = budgetProvider.budgets;
    if (budgets.isEmpty) return const SizedBox.shrink();

    final allProgress = budgetProvider.getAllBudgetProgress(
      provider.budgetExpenses,
    );
    final alerts =
        allProgress
            .where(
              (p) =>
                  p.limit > 0
                      ? p.spentThisMonth >= p.limit * 0.8
                      : p.spentThisMonth > 0,
            )
            .toList()
          ..sort((a, b) => b.percentage.compareTo(a.percentage));
    if (alerts.isEmpty) return const SizedBox.shrink();
    final overspent = alerts.where((p) => p.isOverspent).toList();
    final topThree = alerts.take(3).toList();

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: TourTip(7, 'Check your budgets', 'Compare spending with your limits. Open Plan to adjust your budgets.', child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color:
                overspent.isNotEmpty
                    ? AppPalette.adapt(
                      context,
                      const Color(0xFFFFCDD2),
                      AppColorRole.dangerFill,
                    )
                    : const Color(0x0A000000),
            width: overspent.isNotEmpty ? 1.5 : 1,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x06000000),
              blurRadius: 10,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FlowHeader(

              children: [
                Row(mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.account_balance_wallet_outlined,
                        color: AppPalette.adapt(
                          context,
                          AppColors.primary,
                          AppColorRole.accent,
                        ),
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(child: Text(
                      'Budget Safeguards',
                      style: TextStyle(
                        fontSize: ReadingLayout.section,
                        fontWeight: FontWeight.w700,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF212510),
                          AppColorRole.text,
                        ),
                      ),
                    )),
                  ],
                ),
                Row(mainAxisSize: MainAxisSize.min,
                  children: [
                    InkWell(
                      onTap: () {
                        if (widget.onOpenBudgets != null) {
                          widget.onOpenBudgets!();
                        } else {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const BudgetScreen(),
                            ),
                          );
                        }
                      },
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Row(
                          children: [
                            Text(
                              'Manage',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: AppPalette.adapt(
                                  context,
                                  AppColors.primary,
                                  AppColorRole.accent,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.chevron_right,
                              size: 16,
                              color: AppPalette.adapt(
                                context,
                                AppColors.primary,
                                AppColorRole.accent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Tooltip(
                      message: 'Dismiss',
                      child: InkWell(
                        onTap: () => _dismissSafeguards(context),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: AppPalette.adapt(
                              context,
                              const Color(0xFFF2F4F7),
                              AppColorRole.subtle,
                            ),
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0x10000000)),
                          ),
                          child: Icon(
                            Icons.close,
                            size: 15,
                            color: AppPalette.adapt(
                              context,
                              Color(0xFF6D7A72),
                              AppColorRole.muted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),

            for (var p in topThree) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FlowHeader(

                      children: [
                        Text(
                          p.category,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppPalette.adapt(
                              context,
                              Color(0xFF212510),
                              AppColorRole.text,
                            ),
                          ),
                        ),
                        Text(
                          '₹${p.spentThisMonth.toStringAsFixed(0)} / ₹${p.limit.toStringAsFixed(0)} (${_formatPercent(p.percentage)}%)',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color:
                                p.isOverspent
                                    ? AppPalette.adapt(
                                      context,
                                      const Color(0xFFA63832),
                                      AppColorRole.danger,
                                    )
                                    : p.isNearLimit
                                    ? AppPalette.adapt(
                                      context,
                                      const Color(0xFFE65100),
                                      AppColorRole.warning,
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
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: SizedBox(
                        height: 6,
                        child: AnimatedProgress(
                          value: (p.percentage / 100).clamp(0.0, 1.0),
                          backgroundColor: AppPalette.adapt(
                            context,
                            const Color(0xFFF2F4F7),
                            AppColorRole.subtle,
                          ),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            p.isOverspent
                                ? AppPalette.adapt(
                                  context,
                                  const Color(0xFFA63832),
                                  AppColorRole.danger,
                                )
                                : p.isNearLimit
                                ? AppPalette.adapt(
                                  context,
                                  const Color(0xFFE65100),
                                  AppColorRole.warning,
                                )
                                : AppPalette.adapt(
                                  context,
                                  const Color(0xFF657635),
                                  AppColorRole.accent,
                                ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      )),
    );
  }

  // Palette for compact "Where you spend" segmented bar (matches mockup)
  static const List<Color> _spendSegmentPalette = [
    Color(0xFF4884A9),
    Color(0xFF99A96A),
    Color(0xFFC56436),
    Color(0xFFA86980),
  ];

  // --- 2. Top Spend Summary & Trend Graph Hero Card ---
  Widget _buildTopSpendHeroCard(
    BuildContext context,
    ExpenseProvider provider,
  ) {
    final now = DateTime.now();
    final monthlyExpenses =
        provider
            .getExpensesForMonth(now.year, now.month)
            .where((expense) => expense.isExpense)
            .toList();
    final thisMonthSpend = provider.expensesThisMonth;
    final prevMonth = DateTime(now.year, now.month - 1);
    final prevMonthSpend = provider
        .getExpensesForMonth(prevMonth.year, prevMonth.month)
        .where((expense) => expense.isExpense)
        .fold(0.0, (sum, expense) => sum + expense.amount);
    final currency = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: thisMonthSpend % 1 == 0 &&
          ReadingLayout.tight(context, MediaQuery.sizeOf(context).width, 320) ? 0 : 2,
    );

    final String comparisonText;
    final IconData comparisonIcon;
    if (prevMonthSpend > 0) {
      final change =
          ((thisMonthSpend - prevMonthSpend) / prevMonthSpend * 100).round();
      comparisonText = '${change.abs()}% vs last month total';
      comparisonIcon =
          change == 0
              ? Icons.remove_rounded
              : change < 0
              ? Icons.arrow_downward_rounded
              : Icons.arrow_upward_rounded;
    } else if (monthlyExpenses.isNotEmpty) {
      final quantity = monthlyExpenses.fold<int>(
        0,
        (n, e) => n + e.recordCount,
      );
      final noun = provider.isFamilyScope ? 'shared expense' : 'expense';
      final entry = quantity == 1 ? noun : '${noun}s';
      comparisonText = '$quantity $entry this month';
      comparisonIcon = Icons.receipt_long_outlined;
    } else {
      comparisonText = 'No expenses this month';
      comparisonIcon = Icons.check_circle_outline_rounded;
    }

    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          "THIS MONTH'S SPEND",
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.7,
            color: AppPalette.adapt(
              context,
              AppColors.textMuted,
              AppColorRole.muted,
            ),
          ),
        ),
        const SizedBox(height: 5),
        SingleChildScrollView(scrollDirection: Axis.horizontal, child: Text(
          currency.format(thisMonthSpend),
          style: TextStyle(
            fontSize: 36,
            fontWeight: FontWeight.w700,
            color: AppPalette.adapt(
              context,
              AppColors.textPrimary,
              AppColorRole.text,
            ),
            letterSpacing: -0.6,
          ),
        )),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: AppPalette.adapt(
              context,
              AppColors.primaryLight,
              AppColorRole.accentFill,
            ),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                comparisonIcon,
                size: 14,
                color: AppPalette.adapt(
                  context,
                  AppColors.primaryDeep,
                  AppColorRole.accent,
                ),
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  comparisonText,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppPalette.adapt(
                      context,
                      AppColors.primaryDeep,
                      AppColorRole.accent,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(24),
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
            blurRadius: 22,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: summary,
    );
  }

  // --- 3. Compact "Where you spend" Horizontal Segmented Card ---
  Widget _buildWhereYouSpendCard(
    BuildContext context,
    ExpenseProvider provider,
  ) {
    final double totalOutflow = provider.expensesThisMonth;
    final categoryMap = provider.categoryTotalsThisMonth;
    final sortedEntries =
        categoryMap.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));

    final List<_CategorySpendSegment> segments = [];
    if (totalOutflow > 0 && sortedEntries.isNotEmpty) {
      final topCount = math.min(4, sortedEntries.length);
      for (int i = 0; i < topCount; i++) {
        final entry = sortedEntries[i];
        segments.add(
          _CategorySpendSegment(
            label: entry.key,
            amount: entry.value,
            color: _spendSegmentPalette[i % _spendSegmentPalette.length],
            isOthers: false,
          ),
        );
      }
      if (sortedEntries.length > 4) {
        final othersAmount = sortedEntries
            .skip(4)
            .fold(0.0, (sum, e) => sum + e.value);
        if (othersAmount > 0) {
          segments.add(
            _CategorySpendSegment(
              label: 'Others',
              amount: othersAmount,
              color: AppPalette.adapt(
                context,
                Color(0xFFE2E8F0),
                AppColorRole.subtle,
              ),
              isOthers: true,
            ),
          );
        }
      }
    }

    final inrFmt = NumberFormat.currency(
      symbol: '₹',
      decimalDigits: 0,
      locale: 'en_IN',
    );

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0x0D000000), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08131B2E),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader(
              context,
              Icons.pie_chart,
              'Where you spend',
              'chart',
            ),
            const SizedBox(height: 14),
            if (segments.isEmpty)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 16,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: AppPalette.adapt(
                        context,
                        const Color(0xFFF1F5F9),
                        AppColorRole.subtle,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'No expenses recorded this month. Tap + to add one.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF6D7A72),
                        AppColorRole.muted,
                      ),
                    ),
                  ),
                ],
              )
            else ...[
              // Horizontal Proportional Segmented Bar
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  height: 16,
                  child: Row(
                    children: [
                      for (int i = 0; i < segments.length; i++) ...[
                        if (i > 0) const SizedBox(width: 2),
                        Expanded(
                          flex: math.max(
                            1,
                            ((segments[i].amount / totalOutflow) * 1000)
                                .round(),
                          ),
                          child: Container(color: segments[i].color),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              // Compact Horizontal Breakdown Columns
                ResponsiveGrid(columns: segments.length, spacing: 6,

                children: [
                  for (int i = 0; i < segments.length; i++) ...[


                      InkWell(
                        onTap: () {
                          if (segments[i].isOthers) {
                            _openAnalytics(context, 'chart');
                          } else {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder:
                                    (_) => CategoryDetailScreen(
                                      initialCategory: segments[i].label,
                                    ),
                              ),
                            );
                          }
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: segments[i].color,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    segments[i].label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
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
                            const SizedBox(height: 3),
                            Text(
                              '${((segments[i].amount / totalOutflow) * 100).round()}%',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w500,
                                color: AppPalette.adapt(
                                  context,
                                  Color(0xFF6D7A72),
                                  AppColorRole.muted,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,

                              child: Text(
                                inrFmt.format(segments[i].amount),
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
                            ),
                          ],
                        ),
                      ),

                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(
    BuildContext context,
    IconData icon,
    String title,
    String analyticsMode,
  ) {
    return ReadingPair(minimum: 290, leading: Row(children: [
        Icon(
          icon,
          size: 19,
          color: AppPalette.adapt(
            context,
            AppColors.primary,
            AppColorRole.accent,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontSize: ReadingLayout.section,
              fontWeight: FontWeight.w700,
              color: AppPalette.adapt(
                context,
                AppColors.textPrimary,
                AppColorRole.text,
              ),
            ),
          ),
        ),
        ]), trailing:
        InkWell(
          onTap: () => _openAnalytics(context, analyticsMode),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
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
                Text(
                  'View All',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppPalette.adapt(
                      context,
                      AppColors.textSecondary,
                      AppColorRole.secondaryText,
                    ),
                  ),
                ),
                SizedBox(width: 2),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 15,
                  color: AppPalette.adapt(
                    context,
                    AppColors.textSecondary,
                    AppColorRole.secondaryText,
                  ),
                ),
              ],
            ),
          ),
        ),

    );
  }

  Widget _buildFirstTransactionCard(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppPalette.adapt(
          context,
          AppColors.surface,
          AppColorRole.surface,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: AppPalette.adapt(
            context,
            AppColors.borderSubtle,
            AppColorRole.border,
          ),
        ),
      ),
      child: Column(
        children: [
          Image.asset(
            'assets/illustrations/first-transaction.webp',
            width: 136,
            height: 136,
            excludeFromSemantics: true,
          ),
          const SizedBox(height: 8),
          Text(
            'No transactions yet',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            'Start with something simple, like a coffee, a bill, or your salary.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppPalette.adapt(
                context,
                AppColors.textSecondary,
                AppColorRole.secondaryText,
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => AddExpenseSheet.showForNewEntry(context),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add your first transaction'),
          ),
        ],
      ),
    );
  }

  // --- 4. Recent Transactions Ledger ---
  Widget _buildVerifiedLedgerSection(
    BuildContext context,
    ExpenseProvider provider,
  ) {
    final today = DateTime.now();
    final recentItems =
        provider.expenses
            .where(
              (expense) =>
                  expense.hasExactDate &&
                  DateUtils.isSameDay(expense.dateTime, today),
            )
            .toList()
          ..sort((a, b) => b.expenseDate.compareTo(a.expenseDate));
    final todaysItems = recentItems.take(5).toList();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0x0D000000), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08131B2E),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader(
              context,
              Icons.swap_horiz_rounded,
              "Today's transactions",
              'list',
            ),
            const SizedBox(height: 14),

            if (todaysItems.isEmpty) ...[
              Center(
                child: Image.asset(
                  'assets/illustrations/first-transaction.webp',
                  height: 96,
                  excludeFromSemantics: true,
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: Text(
                  provider.isFamilyScope
                      ? 'No shared transactions today.'
                      : 'No transactions today.',
                ),
              ),
            ],
            for (int i = 0; i < todaysItems.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 16,
                  thickness: 0.7,
                  color: AppPalette.adapt(
                    context,
                    Color(0xFFF1F5F9),
                    AppColorRole.subtle,
                  ),
                ),
              _buildTransactionRow(context, todaysItems[i]),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTransactionRow(BuildContext context, Expense expense) {
    final canEdit = context.read<ExpenseProvider>().canEditExpense(expense);
    final owner = context.read<ExpenseProvider>().ownerLabel(expense);
    final dateStr =
        owner == null
            ? DateFormat('MMM d, hh:mm a').format(expense.dateTime)
            : '$owner · ${DateFormat('MMM d').format(expense.dateTime)}';
    final title =
        expense.comment != null && expense.comment!.isNotEmpty
            ? expense.comment!
            : expense.category;
    final isInc = expense.isIncome;
    final iconColor =
        isInc ? AppColors.primary : _colorForCategory(expense.category);
    final amountStr =
        isInc
            ? '+₹${expense.amount.toStringAsFixed(2)}'
            : '₹${expense.amount.toStringAsFixed(2)}';

    return InkWell(
      onTap:
          !canEdit ? null : () => AddExpenseSheet.showToEdit(context, expense),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                CategoryIcons.get(expense.category),
                color: iconColor,
                size: 19,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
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
                    '$dateStr • ${expense.paymentMethod}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF6D7A72),
                        AppColorRole.muted,
                      ),
                    ),
                  ),
                  if (expense.receiptUrl != null &&
                      expense.receiptUrl!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    GestureDetector(
                      onTap:
                          () => FullScreenReceiptViewer.show(
                            context,
                            imageUrl: expense.receiptUrl!,
                            title: '$title Receipt',
                          ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.receipt_long,
                            size: 12,
                            color: AppPalette.adapt(
                              context,
                              AppColors.primary,
                              AppColorRole.accent,
                            ),
                          ),
                          SizedBox(width: 3),
                          Text(
                            'Bill Attached',
                            style: TextStyle(
                              fontSize: 10.5,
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
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              amountStr,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color:
                    isInc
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
  }

  Color _colorForCategory(String category) {
    final lower = category.toLowerCase();
    if (lower.contains('food') || lower.contains('dining')) {
      return const Color(0xFF95A76A);
    }
    if (lower.contains('bill') || lower.contains('utilit')) {
      return const Color(0xFF426F8C);
    }
    if (lower.contains('transport') || lower.contains('travel')) {
      return const Color(0xFFAC6981);
    }
    if (lower.contains('rent') || lower.contains('home')) {
      return const Color(0xFFC66737);
    }
    return AppColors.primary;
  }
}

class _CategorySpendSegment {
  final String label;
  final double amount;
  final Color color;
  final bool isOthers;

  const _CategorySpendSegment({
    required this.label,
    required this.amount,
    required this.color,
    required this.isOthers,
  });
}
