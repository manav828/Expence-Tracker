import 'package:expense_tracker/widgets/walkthrough.dart';
import '../widgets/reminder_payment_amount.dart';
import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:flutter/material.dart';
import '../core/utils/responsive.dart';
import '../widgets/common/responsive_layout.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_colors.dart';
import '../models/payment_reminder.dart';
import '../providers/expense_provider.dart';
import '../providers/reminder_provider.dart';
import '../utils/category_icons.dart';
import '../widgets/add_edit_reminder_sheet.dart';

class PaymentRemindersScreen extends StatefulWidget {
  final bool embedded;

  const PaymentRemindersScreen({super.key, this.embedded = false});

  @override
  State<PaymentRemindersScreen> createState() => _PaymentRemindersScreenState();
}

class _PaymentRemindersScreenState extends State<PaymentRemindersScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final _currencyFmt = NumberFormat.currency(symbol: '₹', decimalDigits: 0);

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this)
      ..addListener(_changedTab);
  }

  int _selected = 0;
  void _changedTab() {
    if (_selected != _tabController.index) {
      setState(() => _selected = _tabController.index);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _openAddSheet([PaymentReminder? reminder]) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddEditReminderSheet(reminderToEdit: reminder),
    );
  }

  Widget _buildTabBar(
    List<PaymentReminder> activeReminders,
    List<PaymentReminder> completedReminders,
    List<PaymentReminder> pausedReminders,
  ) {
    return Container(
      color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
      child: TourTip(1, const ['Upcoming bills', 'Paid bills', 'Paused bills'][_selected],
        const [
          'Check due dates here. Mark a bill paid or snooze a reminder. The other tabs show completed and paused bills.',
          'Find completed reminders here and check their details.',
          'Open the menu on a paused reminder and choose Resume Reminder to turn alerts back on.',
        ][_selected], child: TabBar(
        controller: _tabController,
        indicatorColor: AppColors.primary,
        indicatorWeight: 3,
        labelColor: AppColors.primary,
        unselectedLabelColor: AppPalette.adapt(
          context,
          AppColors.textMuted,
          AppColorRole.muted,
        ),
        labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        tabs: [
          Tab(text: 'Upcoming (${activeReminders.length})'),
          Tab(text: 'Completed (${completedReminders.length})'),
          Tab(text: 'Paused (${pausedReminders.length})'),
        ],
      )),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Walkthrough('bills.$_selected', child: Consumer<ReminderProvider>(
      builder: (context, provider, _) {
        final activeReminders = provider.activeReminders;
        final completedReminders = provider.completedReminders;
        final pausedReminders = provider.pausedReminders;
        final monthlyCommitted = provider.totalMonthlyCommittedAmount;

        final bodyContent = Column(
          children: [
            if (widget.embedded) ...[
              ResponsiveCenter(
                maxWidth: 1120,
                padding: EdgeInsets.zero,
                child: _buildTabBar(
                  activeReminders,
                  completedReminders,
                  pausedReminders,
                ),
              ),
            ],
            ResponsiveCenter(
              maxWidth: 1120,
              padding: EdgeInsets.zero,
              child: _buildMonthlySummary(
                monthlyCommitted,
                activeReminders
                    .where((r) => r.frequency != ReminderFrequency.oneTime)
                    .length,
              ),
            ),

            // TabBar View
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  // Tab 1: Active / Due / Upcoming
                  _buildReminderList(
                    activeReminders,
                    provider,
                    isCompletedTab: false,
                  ),

                  // Tab 2: Completed / History
                  _buildReminderList(
                    completedReminders,
                    provider,
                    isCompletedTab: true,
                  ),

                  // Tab 3: Paused
                  _buildReminderList(
                    pausedReminders,
                    provider,
                    isPausedTab: true,
                  ),
                ],
              ),
            ),
          ],
        );

        if (widget.embedded) {
          return Container(
            color: AppPalette.adapt(
              context,
              AppColors.background,
              AppColorRole.background,
            ),
            child: bodyContent,
          );
        }

        return Scaffold(
          backgroundColor: AppPalette.adapt(
            context,
            AppColors.background,
            AppColorRole.background,
          ),
          appBar: AppBar(
            title: const Text(
              'Payment Reminders',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
            ),
            backgroundColor: AppPalette.adapt(
              context,
              Colors.white,
              AppColorRole.surface,
            ),
            foregroundColor: AppPalette.adapt(
              context,
              AppColors.textPrimary,
              AppColorRole.text,
            ),
            elevation: 0,
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(48),
              child: ResponsiveCenter(
                maxWidth: 1120,
                padding: EdgeInsets.zero,
                child: _buildTabBar(
                  activeReminders,
                  completedReminders,
                  pausedReminders,
                ),
              ),
            ),
          ),
          floatingActionButton: TourTip(2, 'Set a reminder', 'Choose a date and frequency. You can leave the amount blank.', enabled: _selected == 0, child: FloatingActionButton.extended(
            onPressed: () => _openAddSheet(),
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add_rounded),
            label: const Text(
              'Add Reminder',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          )),
          body: bodyContent,
        );
      },
    ));
  }

  Widget _buildMonthlySummary(double amount, int recurringCount) {
    final palette = AppPalette.of(context);
    final typography = Theme.of(context).textTheme;
    final recurringLabel = switch (recurringCount) {
      0 => 'No active recurring bills',
      1 => '1 active recurring bill',
      _ => '$recurringCount active recurring bills',
    };
    final addBill = TourTip(2, 'Add a bill', 'Enter a name and due date. Leave the amount blank if the bill changes each month.', enabled: _selected == 0, child: FilledButton.icon(
      onPressed: _openAddSheet,
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: typography.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
      icon: const Icon(Icons.add_rounded, size: 17),
      label: const Text('Add Bill'),
    ));

    return TourTip(3, 'Monthly estimate', 'See your recurring commitments. Bills without an amount cannot contribute to the estimate.', enabled: _selected == 0, child: Container(
      key: const ValueKey('monthly-bills-summary'),
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [
            Color.lerp(palette.surface, palette.accentFill, .55)!,
            palette.surface,
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.border),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final actionInHeader =
              widget.embedded && constraints.maxWidth >= 300 * textScale;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: palette.accentFill,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(
                        Icons.calendar_month_outlined,
                        color: palette.accent,
                        size: 18,
                      ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'Monthly bills estimate',
                      style: typography.titleSmall?.copyWith(
                        color: palette.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (actionInHeader) ...[const SizedBox(width: 12), addBill],
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    _currencyFmt.format(amount),
                    style: typography.headlineMedium?.copyWith(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.8,
                      height: 1.05,
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: palette.surfaceSubtle,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      child: Text(
                        recurringLabel,
                        style: typography.labelMedium?.copyWith(
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Text(
                'Recurring bills plus one-time bills due this month',
                style: typography.bodySmall?.copyWith(color: palette.textMuted),
              ),
              if (widget.embedded && !actionInHeader) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: addBill,
                ),
              ],
            ],
          );
        },
      ),
    ));
  }

  Widget _buildReminderList(
    List<PaymentReminder> list,
    ReminderProvider provider, {
    bool isCompletedTab = false,
    bool isPausedTab = false,
  }) {
    if (list.isEmpty) {
      if (provider.isLoading) {
        return const Center(child: CircularProgressIndicator());
      }

      final isFirstReminder =
          !isCompletedTab && !isPausedTab && provider.reminders.isEmpty;
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isFirstReminder)
                Image.asset(
                  'assets/illustrations/payment-reminder-clock.png',
                  width: 180,
                  height: 144,
                  excludeFromSemantics: true,
                )
              else
                Icon(
                  isCompletedTab
                      ? Icons.task_alt_rounded
                      : isPausedTab
                      ? Icons.pause_circle_outline_rounded
                      : Icons.notifications_off_outlined,
                  size: 54,
                  color: AppPalette.adapt(
                    context,
                    AppColors.textMuted,
                    AppColorRole.muted,
                  ).withValues(alpha: 0.5),
                ),
              const SizedBox(height: 14),
              Text(
                isCompletedTab
                    ? 'No completed bills yet'
                    : isPausedTab
                    ? 'No paused reminders'
                    : isFirstReminder
                    ? 'Add your first bill reminder'
                    : 'No upcoming bills',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppPalette.adapt(
                    context,
                    AppColors.textSecondary,
                    AppColorRole.secondaryText,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                isCompletedTab
                    ? 'When you mark a reminder as paid, it will show up here.'
                    : isPausedTab
                    ? 'Reminders you pause will appear here.'
                    : 'Set a reminder for rent, internet, or another upcoming bill.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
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
      );
    }

    if (Responsive.useWebRail(context)) {
      return SingleChildScrollView(
        padding: Responsive.pagePadding(
          context,
          bottomMobile: widget.embedded ? 16 : 80,
          bottomWeb: 32,
        ),
        child: ResponsiveCenter(
          maxWidth: 1120,
          padding: EdgeInsets.zero,
          child: ResponsiveGrid(
            columns: 2,
            spacing: 12,
            runSpacing: 10,
            children: [
              for (final reminder in list)
                _buildReminderCard(context, reminder, provider, isCompletedTab),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: EdgeInsets.fromLTRB(16, 8, 16, widget.embedded ? 16 : 80),
      itemCount: list.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, idx) {
        final reminder = list[idx];
        return _buildReminderCard(context, reminder, provider, isCompletedTab);
      },
    );
  }

  Widget _buildReminderCard(
    BuildContext context,
    PaymentReminder reminder,
    ReminderProvider provider,
    bool isCompletedTab,
  ) {
    final isOverdue = reminder.isOverdue;
    final isDueToday = reminder.isDueToday;

    Color tagColor;
    Color tagBg;
    if (reminder.isCompleted) {
      tagColor = AppColors.success;
      tagBg = AppColors.accentMint.withValues(alpha: 0.2);
    } else if (isOverdue) {
      tagColor = AppPalette.adapt(
        context,
        AppColors.error,
        AppColorRole.danger,
      );
      tagBg = AppPalette.adapt(
        context,
        AppColors.errorContainer,
        AppColorRole.dangerFill,
      );
    } else if (isDueToday) {
      tagColor = const Color(0xFFA74D1B);
      tagBg = AppPalette.adapt(
        context,
        const Color(0xFFFCE8D2),
        AppColorRole.warningFill,
      );
    } else {
      tagColor = AppColors.secondary;
      tagBg = AppPalette.adapt(
        context,
        const Color(0xFFEDE9FE),
        AppColorRole.subtle,
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color:
              isOverdue
                  ? AppPalette.adapt(
                    context,
                    AppColors.error,
                    AppColorRole.danger,
                  ).withValues(alpha: 0.3)
                  : const Color(0x0F000000),
          width: isOverdue ? 1.5 : 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _openAddSheet(reminder),
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: Category Icon, Title, Amount & Menu
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppPalette.adapt(
                          context,
                          AppColors.surfaceSubtle,
                          AppColorRole.subtle,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Center(
                        child: Icon(
                          CategoryIcons.get(reminder.category),
                          color: AppPalette.adapt(
                            context,
                            AppColors.primary,
                            AppColorRole.accent,
                          ),
                          size: 24,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),

                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            reminder.title,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppPalette.adapt(
                                context,
                                AppColors.textPrimary,
                                AppColorRole.text,
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Wrap(
                            spacing: 6,
                            runSpacing: 2,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                reminder.frequency.label,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppPalette.adapt(
                                    context,
                                    AppColors.textMuted,
                                    AppColorRole.muted,
                                  ),
                                ),
                              ),
                              if (reminder.splitGroupId != null)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.group_rounded,
                                      size: 14,
                                      color: AppPalette.adapt(
                                        context,
                                        AppColors.secondary,
                                        AppColorRole.secondary,
                                      ),
                                    ),
                                    SizedBox(width: 2),
                                    Text(
                                      'Split',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppPalette.adapt(
                                          context,
                                          AppColors.secondary,
                                          AppColorRole.secondary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          reminder.amount > 0
                              ? _currencyFmt.format(reminder.amount)
                              : 'Amount pending',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppPalette.adapt(
                              context,
                              AppColors.textPrimary,
                              AppColorRole.text,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        // Status Badge
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: tagBg,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            reminder.dueStatusText,
                            style: TextStyle(
                              color: tagColor,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),

                    PopupMenuButton<String>(
                      icon: Icon(
                        Icons.more_vert_rounded,
                        color: AppPalette.adapt(
                          context,
                          AppColors.textMuted,
                          AppColorRole.muted,
                        ),
                        size: 20,
                      ),
                      onSelected: (action) async {
                        if (action == 'edit') {
                          _openAddSheet(reminder);
                        } else if (action == 'toggle') {
                          await provider.toggleReminderActive(reminder.id);
                        } else if (action == 'delete') {
                          final confirm = await showDialog<bool>(
                            context: context,
                            builder:
                                (ctx) => AlertDialog(
                                  title: const Text('Delete Reminder?'),
                                  content: Text(
                                    'Are you sure you want to delete "${reminder.title}"?',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed:
                                          () => Navigator.pop(ctx, false),
                                      child: const Text('Cancel'),
                                    ),
                                    TextButton(
                                      onPressed: () => Navigator.pop(ctx, true),
                                      child: const Text(
                                        'Delete',
                                        style: TextStyle(color: Colors.red),
                                      ),
                                    ),
                                  ],
                                ),
                          );
                          if (confirm == true) {
                            await provider.deleteReminder(reminder.id);
                          }
                        }
                      },
                      itemBuilder:
                          (ctx) => [
                            const PopupMenuItem(
                              value: 'edit',
                              child: Text('Edit Reminder'),
                            ),
                            PopupMenuItem(
                              value: 'toggle',
                              child: Text(
                                reminder.isActive
                                    ? 'Pause Reminder'
                                    : 'Resume Reminder',
                              ),
                            ),
                            const PopupMenuItem(
                              value: 'delete',
                              child: Text(
                                'Delete',
                                style: TextStyle(color: Colors.red),
                              ),
                            ),
                          ],
                    ),
                  ],
                ),

                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 10),

                // Bottom Row: Due Date display & 1-Tap "Mark Paid" button
                Row(
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      size: 15,
                      color:
                          isOverdue
                              ? AppPalette.adapt(
                                context,
                                AppColors.error,
                                AppColorRole.danger,
                              )
                              : AppPalette.adapt(
                                context,
                                AppColors.textMuted,
                                AppColorRole.muted,
                              ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        reminder.isCompleted && reminder.lastPaidDate != null
                            ? 'Paid on ${DateFormat('d MMM yyyy').format(reminder.lastPaidDate!)}'
                            : 'Due on ${DateFormat('EEE, d MMM yyyy').format(reminder.nextDueDate)}',
                        style: TextStyle(
                          fontSize: 12,
                          color:
                              isOverdue
                                  ? AppPalette.adapt(
                                    context,
                                    AppColors.error,
                                    AppColorRole.danger,
                                  )
                                  : AppPalette.adapt(
                                    context,
                                    AppColors.textMuted,
                                    AppColorRole.muted,
                                  ),
                          fontWeight:
                              isOverdue ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),

                    if (!reminder.isCompleted && reminder.isActive)
                      ElevatedButton(
                        onPressed: () async {
                          final expenseProvider =
                              context.read<ExpenseProvider>();
                          final paidAmount = await resolveReminderPaymentAmount(
                            context,
                            title: reminder.title,
                            amount: reminder.amount,
                          );
                          if (paidAmount == null || !context.mounted) return;
                          PaymentReminder? paid;
                          try {
                            paid = await provider.markAsPaid(
                              reminder.id,
                              expenseProvider: expenseProvider,
                              paidAmount: paidAmount,
                            );
                          } catch (error) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context)
                                ..hideCurrentSnackBar()
                                ..showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      formatReminderPaymentError(error),
                                    ),
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                            }
                            return;
                          }
                          if (context.mounted && paid != null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Paid ${_currencyFmt.format(paidAmount)} for ${reminder.title}. Logged to expenses.',
                                ),
                                backgroundColor: AppColors.primary,
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          iconColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          minimumSize: const Size(0, 36),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.check, size: 16, color: Colors.white),
                            SizedBox(width: 6),
                            Text(
                              'Mark Paid',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
