import 'package:expense_tracker/widgets/walkthrough.dart';
import '../widgets/reminder_payment_amount.dart';
import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_colors.dart';
import '../models/app_notification.dart';
import '../models/payment_reminder.dart';
import '../providers/budget_provider.dart';
import '../providers/expense_provider.dart';
import '../providers/reminder_provider.dart';
import '../services/announcement_service.dart';
import '../utils/category_icons.dart';

/// Notification center opened by the app bar bell.
/// Combines urgent Payment Reminders, Budget Alerts (>=80% / Over Budget),
/// and promotional/update messages from [AnnouncementService].
class NotificationsScreen extends StatelessWidget {
  final void Function(String route)? onNavigateRoute;

  const NotificationsScreen({super.key, this.onNavigateRoute});

  static int computeBadgeCount({
    required ReminderProvider reminderProvider,
    required BudgetProvider budgetProvider,
    required ExpenseProvider expenseProvider,
    required AnnouncementService announcementService,
  }) {
    final urgentBills = reminderProvider.notificationBadgeCount;
    final budgetAlerts =
        budgetProvider
            .getAllBudgetProgress(expenseProvider.expenses)
            .where((p) => p.isOverspent || p.isNearLimit)
            .length;
    final promoUnread = announcementService.unreadCount;
    return urgentBills + budgetAlerts + promoUnread;
  }

  static Future<void> show(
    BuildContext context, {
    void Function(String route)? onNavigateRoute,
  }) {
    AnnouncementService.instance.refresh();
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/notifications'),
        builder: (_) => NotificationsScreen(onNavigateRoute: onNavigateRoute),
      ),
    );
  }

  void _handleRoute(BuildContext context, String route) {
    Navigator.of(context).pop();
    onNavigateRoute?.call(route);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AnnouncementService.instance,
      builder: (context, _) {
        final remProvider = context.watch<ReminderProvider>();
        final budgetProvider = context.watch<BudgetProvider>();
        final expenseProvider = context.watch<ExpenseProvider>();
        final annService = AnnouncementService.instance;

        final urgentReminders = [
          ...remProvider.overdueReminders,
          ...remProvider.dueTodayReminders,
          ...remProvider.dueTomorrowReminders,
        ];
        final budgetAlerts =
            budgetProvider
                .getAllBudgetProgress(expenseProvider.expenses)
                .where((p) => p.isOverspent || p.isNearLimit)
                .toList()
              ..sort((a, b) => b.percentage.compareTo(a.percentage));
        final announcements = annService.activeAnnouncements;

        final totalCount =
            urgentReminders.length + budgetAlerts.length + announcements.length;
        final currencyFmt = NumberFormat.currency(
          symbol: '₹',
          decimalDigits: 0,
          locale: 'en_IN',
        );

        return Walkthrough('notifications', child: Scaffold(
          backgroundColor: AppPalette.adapt(
            context,
            AppColors.background,
            AppColorRole.background,
          ),
          appBar: AppBar(
            title: TourTip(1, 'Your updates', 'Check upcoming bills, budget alerts and app announcements in one place.', child: const Text('Notifications')),
            backgroundColor: AppPalette.adapt(
              context,
              AppColors.surface,
              AppColorRole.surface,
            ),
            foregroundColor: AppPalette.adapt(
              context,
              AppColors.textPrimary,
              AppColorRole.text,
            ),
            actions: [
              if (annService.unreadCount > 0)
                TourTip(2, 'Clear unread updates', 'Mark announcements as read when you have caught up.', child: TextButton(
                  onPressed: annService.markAllRead,
                  child: const Text('Mark read'),
                )),
              const SizedBox(width: 8),
            ],
          ),
          body: SafeArea(
            top: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child:
                    totalCount == 0
                        ? SingleChildScrollView(
                          child: _buildEmptyState(context),
                        )
                        : ListView(
                          padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: Text(
                                '$totalCount active ${totalCount == 1 ? 'alert' : 'alerts'}',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            if (urgentReminders.isNotEmpty) ...[
                              _buildSectionHeader(
                                context,
                                'BILL REMINDERS (${urgentReminders.length})',
                                actionLabel: 'Manage Bills',
                                onAction: () => _handleRoute(context, 'plan:1'),
                              ),
                              const SizedBox(height: 8),
                              ...urgentReminders.map(
                                (r) => _buildReminderNotificationTile(
                                  context,
                                  r,
                                  remProvider,
                                  expenseProvider,
                                  currencyFmt,
                                ),
                              ),
                              const SizedBox(height: 16),
                            ],
                            if (budgetAlerts.isNotEmpty) ...[
                              _buildSectionHeader(
                                context,
                                'BUDGET ALERTS (${budgetAlerts.length})',
                                actionLabel: 'View Budgets',
                                onAction: () => _handleRoute(context, 'plan:0'),
                              ),
                              const SizedBox(height: 8),
                              ...budgetAlerts.map(
                                (p) => _buildBudgetNotificationTile(
                                  context,
                                  p,
                                  currencyFmt,
                                ),
                              ),
                              const SizedBox(height: 16),
                            ],
                            if (announcements.isNotEmpty) ...[
                              _buildSectionHeader(
                                context,
                                'UPDATES & OFFERS (${announcements.length})',
                              ),
                              const SizedBox(height: 8),
                              ...announcements.map(
                                (a) => _buildAnnouncementTile(
                                  context,
                                  a,
                                  annService,
                                ),
                              ),
                            ],
                          ],
                        ),
              ),
            ),
          ),
        ));
      },
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: AppPalette.adapt(
                  context,
                  AppColors.primaryLight,
                  AppColorRole.accentFill,
                ),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.notifications_none_rounded,
                size: 32,
                color: AppPalette.adapt(
                  context,
                  AppColors.primary,
                  AppColorRole.accent,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'You’re all caught up',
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
            const SizedBox(height: 6),
            Text(
              'Due bill reminders, budget limit warnings, and special updates will appear here.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: AppPalette.adapt(
                  context,
                  AppColors.textMuted,
                  AppColorRole.muted,
                ),
                height: 1.4,
              ),
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: () => _handleRoute(context, 'plan:1'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppPalette.adapt(
                  context,
                  AppColors.primary,
                  AppColorRole.accent,
                ),
                side: BorderSide(
                  color: AppPalette.adapt(
                    context,
                    AppColors.primaryBorder,
                    AppColorRole.accentBorder,
                  ),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
              ),
              icon: const Icon(Icons.event_note_outlined, size: 18),
              label: const Text(
                'Open Budgets & Bills',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(
    BuildContext context,
    String title, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.7,
            color: AppPalette.adapt(
              context,
              Color(0xFF64748B),
              AppColorRole.muted,
            ),
          ),
        ),
        if (actionLabel != null && onAction != null)
          InkWell(
            onTap: onAction,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(
                actionLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppPalette.adapt(
                    context,
                    AppColors.primary,
                    AppColorRole.accent,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildReminderNotificationTile(
    BuildContext context,
    PaymentReminder reminder,
    ReminderProvider remProvider,
    ExpenseProvider expProvider,
    NumberFormat fmt,
  ) {
    final isOverdue = reminder.isOverdue;
    final badgeBg =
        isOverdue
            ? AppPalette.adapt(
              context,
              const Color(0xFFFFEDED),
              AppColorRole.dangerFill,
            )
            : AppPalette.adapt(
              context,
              const Color(0xFFFFF4E5),
              AppColorRole.warningFill,
            );
    final badgeFg =
        isOverdue
            ? AppPalette.adapt(
              context,
              const Color(0xFFD92D20),
              AppColorRole.danger,
            )
            : AppPalette.adapt(
              context,
              const Color(0xFFB45309),
              AppColorRole.warning,
            );
    final dueText =
        reminder.isDueTomorrow
            ? 'Due tomorrow'
            : (reminder.isDueToday ? 'Due today' : reminder.dueStatusText);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color:
              isOverdue
                  ? AppPalette.adapt(
                    context,
                    const Color(0xFFE9B2A5),
                    AppColorRole.dangerFill,
                  )
                  : AppPalette.adapt(
                    context,
                    const Color(0xFFE2E8F0),
                    AppColorRole.subtle,
                  ),
        ),
      ),
      child: InkWell(
        onTap: () => _handleRoute(context, 'plan:1'),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: badgeBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  CategoryIcons.get(reminder.category),
                  color: badgeFg,
                  size: 20,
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
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppPalette.adapt(
                          context,
                          AppColors.textPrimary,
                          AppColorRole.text,
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          reminder.amount > 0
                              ? fmt.format(reminder.amount)
                              : 'Amount pending',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppPalette.adapt(
                              context,
                              AppColors.textPrimary,
                              AppColorRole.text,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            dueText,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: badgeFg,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: () async {
                  final paidAmount = await resolveReminderPaymentAmount(
                    context,
                    title: reminder.title,
                    amount: reminder.amount,
                  );
                  if (paidAmount == null || !context.mounted) return;
                  try {
                    await remProvider.markAsPaid(
                      reminder.id,
                      expenseProvider: expProvider,
                      paidAmount: paidAmount,
                    );
                  } catch (error) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          SnackBar(
                            content: Text(formatReminderPaymentError(error)),
                          ),
                        );
                    }
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  minimumSize: const Size(64, 44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text(
                  'Mark Paid',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBudgetNotificationTile(
    BuildContext context,
    BudgetProgress progress,
    NumberFormat fmt,
  ) {
    final isOver = progress.isOverspent;
    final bg =
        isOver
            ? AppPalette.adapt(
              context,
              const Color(0xFFFFEDED),
              AppColorRole.dangerFill,
            )
            : AppPalette.adapt(
              context,
              const Color(0xFFFCE8D2),
              AppColorRole.warningFill,
            );
    final fg =
        isOver
            ? AppPalette.adapt(
              context,
              const Color(0xFFA63832),
              AppColorRole.danger,
            )
            : AppPalette.adapt(
              context,
              const Color(0xFFB45309),
              AppColorRole.warning,
            );
    final statusText =
        isOver
            ? 'Over Budget (${progress.percentage.toStringAsFixed(0)}%)'
            : 'Near Limit (${progress.percentage.toStringAsFixed(0)}%)';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color:
              isOver
                  ? AppPalette.adapt(
                    context,
                    const Color(0xFFE9B2A5),
                    AppColorRole.dangerFill,
                  )
                  : AppPalette.adapt(
                    context,
                    const Color(0xFFEAC3A1),
                    AppColorRole.warningFill,
                  ),
        ),
      ),
      child: InkWell(
        onTap: () => _handleRoute(context, 'plan:0'),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
                child: Icon(
                  isOver
                      ? Icons.warning_amber_rounded
                      : Icons.trending_up_rounded,
                  color: fg,
                  size: 21,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      progress.category,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppPalette.adapt(
                          context,
                          AppColors.textPrimary,
                          AppColorRole.text,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${fmt.format(progress.spentThisMonth)} spent of ${fmt.format(progress.limit)} limit',
                      style: TextStyle(
                        fontSize: 12,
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
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAnnouncementTile(
    BuildContext context,
    AppAnnouncement item,
    AnnouncementService service,
  ) {
    final IconData icon;
    final String badge;
    final Color accent;
    final Color accentBg;
    switch (item.category) {
      case AnnouncementCategory.update:
        icon = Icons.auto_awesome_rounded;
        badge = 'UPDATE';
        accent = const Color(0xFF426F8C);
        accentBg = AppPalette.adapt(
          context,
          const Color(0xFFEEF2FF),
          AppColorRole.subtle,
        );
        break;
      case AnnouncementCategory.tip:
        icon = Icons.lightbulb_outline_rounded;
        badge = 'TIP';
        accent = const Color(0xFF587986);
        accentBg = AppPalette.adapt(
          context,
          const Color(0xFFE0F7FA),
          AppColorRole.subtle,
        );
        break;
      case AnnouncementCategory.promo:
        icon = Icons.local_offer_outlined;
        badge = 'OFFER';
        accent = AppColors.primary;
        accentBg = AppPalette.adapt(
          context,
          AppColors.primaryLight,
          AppColorRole.accentFill,
        );
        break;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppPalette.adapt(
            context,
            const Color(0xFFE2E8F0),
            AppColorRole.subtle,
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: accentBg, shape: BoxShape.circle),
            child: Icon(icon, color: accent, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: accentBg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        badge,
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item.title,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppPalette.adapt(
                            context,
                            AppColors.textPrimary,
                            AppColorRole.text,
                          ),
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () => service.dismissAnnouncement(item.id),
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: EdgeInsets.all(2),
                        child: Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: AppPalette.adapt(
                            context,
                            AppColors.textMuted,
                            AppColorRole.muted,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  item.message,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppPalette.adapt(
                      context,
                      AppColors.textSecondary,
                      AppColorRole.secondaryText,
                    ),
                    height: 1.35,
                  ),
                ),
                if (item.ctaLabel != null &&
                    item.ctaLabel!.isNotEmpty &&
                    item.ctaRoute != null &&
                    item.ctaRoute!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () {
                      service.dismissAnnouncement(item.id);
                      _handleRoute(context, item.ctaRoute!);
                    },
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      backgroundColor: accentBg,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: Text(
                      item.ctaLabel!,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
