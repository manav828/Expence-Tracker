import 'gmail_consent.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/expense.dart';
import '../providers/expense_provider.dart';
import '../services/gmail_alerts.dart';
import '../services/auth_service.dart';
import '../services/family_finance.dart';
import 'package:intl/intl.dart';

class GmailTile extends StatelessWidget {
  const GmailTile({super.key});

  @override
  Widget build(BuildContext context) {
    final alerts = GmailAlerts.instance;
    if (!GmailAlerts.supported ||
        AuthService.instance.currentUser?.email == null) {
      return const SizedBox.shrink();
    }
    return ListenableBuilder(
      listenable: alerts,
      builder:
          (context, _) => ListTile(
            leading: const Icon(Icons.mark_email_read_outlined),
            title: const Text(
              'Bank alerts from Gmail',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              alerts.enabled
                  ? alerts.items.isEmpty
                      ? 'Connected'
                      : '${alerts.items.length} to review'
                  : 'Connect Gmail to find missed expenses',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap:
                () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const _Inbox()),
                ),
          ),
    );
  }
}

class _Inbox extends StatefulWidget {
  const _Inbox();
  @override
  State<_Inbox> createState() => _InboxState();
}

class _InboxState extends State<_Inbox> {
  final alerts = GmailAlerts.instance;
  bool saving = false;

  Future<void> review(BankDebit debit) async {
    final ledger = context.read<ExpenseProvider>();
    final categories = ledger.categories;
    String? category =
        categories
            .where((c) => c.toLowerCase() == debit.category.toLowerCase())
            .firstOrNull;
    String? method =
        ledger.paymentMethods
            .where((m) => m.toLowerCase() == 'upi')
            .firstOrNull;
    bool hidden = FamilyFinance.instance.home?['hidden'] == true;
    final duplicate = ledger.expenses.any(
      (e) =>
          e.isExpense &&
          e.amount == debit.amount &&
          e.dateTime.difference(debit.date).abs().inHours < 24,
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => StatefulBuilder(
            builder:
                (context, update) => AlertDialog(
                  scrollable: true,
                  title: Text('₹${debit.amount.toStringAsFixed(2)}'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (duplicate)
                        const Text(
                          'Possible duplicate. A similar amount appears in your ledger within 24 hours. Save only if this is a separate payment.',
                        ),
                      DropdownButtonFormField<String>(
                        value: category,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Category',
                        ),
                        items:
                            categories
                                .map(
                                  (c) => DropdownMenuItem(
                                    value: c,
                                    child: Text(c),
                                  ),
                                )
                                .toList(),
                        onChanged: (v) => update(() => category = v),
                      ),
                      DropdownButtonFormField<String>(
                        value: method,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Payment method',
                        ),
                        items:
                            ledger.paymentMethods
                                .map(
                                  (c) => DropdownMenuItem(
                                    value: c,
                                    child: Text(c),
                                  ),
                                )
                                .toList(),
                        onChanged: (v) => update(() => method = v),
                      ),
                      if (FamilyFinance.instance.requiresCloud)
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Hide this transaction'),
                          value: hidden,
                          onChanged: (v) => update(() => hidden = v),
                        ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed:
                          category == null || method == null
                              ? null
                              : () => Navigator.pop(context, true),
                      child: Text(
                        duplicate ? 'Save separately' : 'Save expense',
                      ),
                    ),
                  ],
                ),
          ),
    );
    if (!mounted || confirmed != true || !alerts.items.contains(debit)) return;
    setState(() => saving = true);
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      await ledger.addExpense(
        Expense(
          amount: debit.amount,
          category: category!,
          paymentMethod: method!,
          expenseDate: debit.date.millisecondsSinceEpoch,
          createdAt: now,
          updatedAt: now,
          familyHidden: hidden,
        ),
        familyHidden: hidden,
      );
      await alerts.dismiss(debit);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Check your ledger before retrying this entry.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Bank alerts from Gmail')),
    body: ListenableBuilder(
      listenable: alerts,
      builder: (context, _) {
        final locked = alerts.busy || saving;
        final logged = alerts.recentEntries(
          context.watch<ExpenseProvider>().expenses,
        );
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Image.asset(
                    'screen/gmail_alerts_illustration.png',
                    height: 168,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              AuthService.instance.currentUser?.email ?? '',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            const Text(
              'Google grants read access to your mailbox. ExpenCircle searches for bank alerts and reads matching messages on this phone. New alerts log automatically with a notification; older alerts can be reviewed or skipped below. Logged entries follow your backup, export and Family sharing settings.',
            ),
            const SizedBox(height: 12),
            const Text(
              'Checks up to 50 recent matching emails from the last 7 days when you open or return to the app. Dates use email arrival time. Some bank formats may be missed.',
            ),
            const SizedBox(height: 16),
            if (alerts.error != null) Text(alerts.error!),
            if (!alerts.enabled || alerts.error != null)
              FilledButton(
                onPressed:
                    locked
                        ? null
                        : () async {
                          final owner = alerts.user;
                          final email = AuthService.instance.currentUser?.email;
                          if (email == null || owner == null) return;
                          final accepted = await GmailConsent.show(
                            context,
                            email,
                          );
                          await GmailAlerts.recordChoice(owner, accepted);
                          if (accepted == true &&
                              context.mounted &&
                              alerts.user == owner) {
                            await alerts.check(connect: true);
                          }
                        },
                child: _GmailActionLabel(
                  busy: locked && !alerts.enabled,
                  label: 'Connect Gmail',
                  progress: 'Connecting…',
                ),
              ),
            if (alerts.enabled) ...[
              Wrap(
                spacing: 12,
                children: [
                  OutlinedButton(
                    onPressed: locked ? null : () => alerts.check(force: true),
                    child: _GmailActionLabel(
                      busy: locked,
                      label: 'Check now',
                      progress: saving ? 'Saving…' : 'Checking…',
                    ),
                  ),
                  TextButton(
                    onPressed:
                        locked ? null : () => alerts.stop(declined: true),
                    child: const Text('Stop checking'),
                  ),
                ],
              ),
              if (logged.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text(
                  'Automatically logged',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                for (final expense in logged)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.check_circle_outline),
                    title: Text(
                      '₹${expense.amount.toStringAsFixed(2)} · ${expense.category}',
                    ),
                    subtitle: Text(
                      '${DateFormat('d MMM, h:mm a').format(expense.dateTime)} · ${expense.paymentMethod}',
                    ),
                  ),
              ],
              if (alerts.items.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text(
                  'Needs review',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ] else if (!locked && alerts.error == null)
                const Text(
                  'Nothing needs review. Automatically saved expenses appear in your ledger.',
                ),
              for (final item in alerts.items)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '₹${item.amount.toStringAsFixed(2)} · ${item.bank}',
                  ),
                  subtitle: Text(
                    '${DateFormat('d MMM, h:mm a').format(item.date)} · Review',
                  ),
                  onTap: locked ? null : () => review(item),
                  trailing: IconButton(
                    tooltip: 'Skip this alert',
                    onPressed: locked ? null : () => alerts.dismiss(item),
                    icon: const Icon(Icons.close),
                  ),
                ),
            ],
          ],
        );
      },
    ),
  );
}

class _GmailActionLabel extends StatelessWidget {
  const _GmailActionLabel({
    required this.busy,
    required this.label,
    required this.progress,
  });

  final bool busy;
  final String label;
  final String progress;

  @override
  Widget build(BuildContext context) => IndexedStack(
    alignment: Alignment.center,
    index: busy ? 1 : 0,
    children: [
      Text(label),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: 15,
            child:
                busy && !MediaQuery.disableAnimationsOf(context)
                    ? CircularProgressIndicator.adaptive(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation(
                        Theme.of(context).colorScheme.primary,
                      ),
                    )
                    : const Icon(Icons.sync_rounded, size: 15),
          ),
          const SizedBox(width: 8),
          Text(progress),
        ],
      ),
    ],
  );
}
