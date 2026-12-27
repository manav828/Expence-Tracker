import '../services/usage_metrics.dart';
import '../widgets/common/reading_layout.dart';
import 'package:expense_tracker/widgets/walkthrough.dart';
import 'package:expense_tracker/core/theme/app_palette.dart';
import '../core/theme/app_motion.dart';
import 'package:flutter/material.dart';
import '../widgets/common/responsive_layout.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_colors.dart';
import '../providers/budget_provider.dart';
import '../providers/expense_provider.dart';
import '../providers/reminder_provider.dart';
import 'budget_screen.dart';
import 'payment_reminders_screen.dart';

/// Unified Monthly Planning hub combining Category Budgets (sub-tab 0)
/// and Bills & Payment Reminders (sub-tab 1) under Tab 4 ("Plan").
class PlanScreen extends StatefulWidget {
  final int initialSubTab;
  final ValueNotifier<int>? subTabNotifier;

  const PlanScreen({super.key, this.initialSubTab = 0, this.subTabNotifier});

  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> {
  late int _activeSubTab;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<ExpenseProvider>().prepareHome();
    });
    _activeSubTab = (widget.subTabNotifier?.value ?? widget.initialSubTab)
        .clamp(0, 1);
    widget.subTabNotifier?.addListener(_onExternalTabChanged);
    UsageMetrics.plan(_activeSubTab);
  }

  @override
  void dispose() {
    widget.subTabNotifier?.removeListener(_onExternalTabChanged);
    super.dispose();
  }

  void _onExternalTabChanged() {
    final next = widget.subTabNotifier?.value;
    if (next != null && next != _activeSubTab && mounted) {
      setState(() => _activeSubTab = next.clamp(0, 1));
      UsageMetrics.plan(_activeSubTab);
    }
  }

  void _selectSubTab(int idx) {
    if (idx != _activeSubTab) UsageMetrics.plan(idx);
    setState(() => _activeSubTab = idx);
    if (widget.subTabNotifier != null && widget.subTabNotifier!.value != idx) {
      widget.subTabNotifier!.value = idx;
    }
  }

  @override
  Widget build(BuildContext context) {
    final remProvider = context.watch<ReminderProvider>();
    final budgetProvider = context.watch<BudgetProvider>();
    final expenseProvider = context.watch<ExpenseProvider>();

    final urgentBillsCount = remProvider.notificationBadgeCount;
    final budgetAlertCount =
        budgetProvider
            .getAllBudgetProgress(expenseProvider.budgetExpenses)
            .where((p) => p.isOverspent || p.isNearLimit)
            .length;

    return ColoredBox(
      color: AppPalette.adapt(
        context,
        AppColors.background,
        AppColorRole.background,
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            decoration: BoxDecoration(
              color: AppPalette.adapt(
                context,
                Colors.white,
                AppColorRole.surface,
              ),
              border: Border(
                bottom: BorderSide(
                  color: AppPalette.adapt(
                    context,
                    Color(0x0D000000),
                    AppColorRole.border,
                  ),
                  width: 1,
                ),
              ),
            ),
            child: ResponsiveCenter(
              maxWidth: 460,
              padding: EdgeInsets.zero,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppPalette.adapt(
                    context,
                    const Color(0xFFF1F5F9),
                    AppColorRole.subtle,
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 4,
                      child: _buildSubTabChip(
                        index: 0,
                        icon: Icons.account_balance_wallet_outlined,
                        label: 'Budgets',
                        badgeCount: budgetAlertCount,
                        badgeColor: const Color(0xFFA74D1B),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(flex: 6,
                      child: _buildSubTabChip(
                        index: 1,
                        icon: Icons.receipt_long_outlined,
                        label: 'Bills & Reminders',
                        badgeCount: urgentBillsCount,
                        badgeColor: AppPalette.adapt(
                          context,
                          AppColors.error,
                          AppColorRole.danger,
                        ),
                      ),
                    ),
                  ],
                )),
              ),
            ),
          ),
          Expanded(
            child: AppPageTransition(
              identity: _activeSubTab,
              child: IndexedStack(
                index: _activeSubTab,
                children: [
                  TourGate(enabled: TourGate.open(context) && _activeSubTab == 0, child: const BudgetScreen()),
                  TourGate(enabled: TourGate.open(context) && _activeSubTab == 1, child: const PaymentRemindersScreen(embedded: true)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubTabChip({
    required int index,
    required IconData icon,
    required String label,
    required int badgeCount,
    required Color badgeColor,
  }) {
    final isSelected = _activeSubTab == index;
    final compact = ReadingLayout.tight(context, MediaQuery.sizeOf(context).width, 345);
    return InkWell(
      onTap: () => _selectSubTab(index),
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: AppMotion.duration(context),
        curve: AppMotion.curve,
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow:
              isSelected
                  ? [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.22),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                  : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (!compact) Icon(
              icon,
              size: 16,
              color:
                  isSelected
                      ? Colors.white
                      : AppPalette.adapt(
                        context,
                        const Color(0xFF475569),
                        AppColorRole.secondaryText,
                      ),
            ),
            if (!compact) const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: ReadingLayout.tab,
                  fontWeight: FontWeight.w700,
                  color:
                      isSelected
                          ? Colors.white
                          : AppPalette.adapt(
                            context,
                            const Color(0xFF334155),
                            AppColorRole.secondaryText,
                          ),
                ),
              ),
            ),
            if (badgeCount > 0 && compact)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Semantics(
                  label: '$badgeCount alerts',
                  child: Container(
                    width: 7, height: 7,
                    decoration: BoxDecoration(
                      color: isSelected ? Colors.white : badgeColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            if (badgeCount > 0 && !compact) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 1.5,
                ),
                decoration: BoxDecoration(
                  color:
                      isSelected
                          ? Colors.white.withValues(alpha: 0.25)
                          : badgeColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  badgeCount > 9 ? '9+' : '$badgeCount',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    height: 1.1,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
