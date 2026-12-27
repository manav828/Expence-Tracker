import 'package:expense_tracker/services/usage_metrics.dart';
import 'package:flutter/foundation.dart';
import '../services/gmail_mailbox.dart';
import 'package:expense_tracker/widgets/walkthrough.dart';
import 'gmail_consent.dart';
import 'add_expense_sheet.dart';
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
                      ? '${alerts.accounts.length} connected'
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
  @override
  void initState() {
    super.initState();
    UsageMetrics.record(UsageEvent.gmail);
  }

  final alerts = GmailAlerts.instance;
  bool saving = false;
  int daysBack = 7;
  bool get android => defaultTargetPlatform == TargetPlatform.android;

  Future<void> connect([GmailMailbox? current]) async {
    final owner = alerts.user;
    if (owner == null) return;
    var initialDays = daysBack;
    String? picked = current?.email;
    if (current == null && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final selected = await GmailAlerts.channel.invokeMethod<String>(
          'chooseMailbox',
        );
        if (selected == null) return;
        picked = mailboxAddress(selected);
      } catch (_) {
        if (mounted && alerts.user == owner) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Google account picker unavailable. Check Google Play services and try again.',
              ),
            ),
          );
        }
        return;
      }
    }
    if (!mounted || alerts.user != owner) return;
    final address =
        picked ??
        await showDialog<String>(
          context: context,
          builder:
              (_) => _AddressDialog(
                initial:
                    alerts.accounts.isEmpty
                        ? AuthService.instance.currentUser?.email ?? ''
                        : '',
              ),
        );
    if (!mounted || owner != alerts.user || address == null) return;
    if (current == null && alerts.accounts.any((a) => a.email == address)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This mailbox is already connected.')),
      );
      return;
    }
    if (!android) {
      final accepted = await GmailConsent.show(
        context,
        address,
        onDaysChanged: current == null ? (days) => initialDays = days : null,
      );
      if (!mounted || owner != alerts.user || accepted != true) return;
    }
    await alerts.check(
      connect: true,
      address: address,
      initialDays: initialDays,
    );
  }

  Widget mailbox(GmailMailbox box, bool locked) {
    final last = box.lastSync;
    final status =
        box.paused
            ? 'Paused'
            : box.issue ??
                (last == null
                    ? 'Connected'
                    : 'Last synced ${DateFormat('d MMM, h:mm a').format(last.toLocal())}');
    return Card(
      child: Column(
        children: [
          ListTile(
            title: Text(
              box.email,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(status),
            trailing: PopupMenuButton<String>(
              enabled: !locked,
              tooltip: 'Manage ${box.email}',
              itemBuilder:
                  (_) => [
                    if (!box.paused)
                      const PopupMenuItem(
                        value: 'sync',
                        child: Text('Sync now'),
                      ),
                    PopupMenuItem(
                      value: 'pause',
                      child: Text(box.paused ? 'Resume' : 'Pause sync'),
                    ),
                    const PopupMenuItem(
                      value: 'reconnect',
                      child: Text('Reconnect'),
                    ),
                    const PopupMenuItem(
                      value: 'remove',
                      child: Text('Disconnect'),
                    ),
                  ],
              onSelected: (action) async {
                if (!alerts.accounts.contains(box)) return;
                if (action == 'sync') {
                  await alerts.check(force: true, address: box.email);
                }
                if (action == 'reconnect') await connect(box);
                if (action == 'pause') {
                  await alerts.manage(box);
                  if (!box.paused && alerts.accounts.contains(box)) {
                    await alerts.check(force: true, address: box.email);
                  }
                }
                if (action == 'remove' && mounted) {
                  final yes = await showDialog<bool>(
                    context: context,
                    builder:
                        (ctx) => AlertDialog(
                          title: const Text('Disconnect Gmail?'),
                          content: Text(
                            'Stop checking ${box.email} on this device. Existing entries and your ExpenCircle login stay unchanged. You can also revoke access in your Google Account.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('Cancel'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('Disconnect'),
                            ),
                          ],
                        ),
                  );
                  if (yes == true) await alerts.manage(box, remove: true);
                }
              },
            ),
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          GmailSyncSummary(box),
        ],
      ),
    );
  }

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
                      const Text(
                        'Possible duplicate. Check the existing payment and save only if this is a separate expense.',
                      ),
                      const SizedBox(height: 12),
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
                      child: const Text('Save separately'),
                    ),
                  ],
                ),
          ),
    );
    if (!mounted || confirmed != true || !alerts.items.contains(debit)) return;
    setState(() => saving = true);
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      final owner = alerts.user;
      if (owner == null || alerts.busy) return;
      final saved = await ledger.addBankDebit(
        Expense(
          userId: owner,
          amount: debit.amount,
          category: category!,
          paymentMethod: method!,
          expenseDate: debit.date.millisecondsSinceEpoch,
          createdAt: now,
          updatedAt: now,
          familyHidden: hidden,
        ),
        owner,
        const Duration(minutes: 15),
        reference: debit.referenceDigest,
        confirmed: true,
      );
      await alerts.dismiss(debit, logged: saved != null);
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
  Widget build(BuildContext context) => Walkthrough(
    'gmail',
    child: Scaffold(
      appBar: AppBar(
        title: TourTip(
          1,
          'Automatic expense detection',
          'With your permission, supported bank emails are checked when you open or return to the app.',
          child: const Text('Bank alerts from Gmail'),
        ),
      ),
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
              if (!alerts.enabled)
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
                'ExpenCircle login: ${AuthService.instance.currentUser?.email ?? ''}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              if (alerts.enabled)
                const Text(
                  'All accounts use your personal ledger. SMS matches and Gmail saves cover the past 7 days on this device. Reviews show what’s pending.',
                ),
              const SizedBox(height: 12),
              if (!alerts.enabled) ...[
                const Text(
                  'Google grants read-only access to the whole mailbox. ExpenCircle checks bank emails on this device and saves supported debits. Confirmed duplicates are skipped. Only possible duplicates need review.',
                ),
                const SizedBox(height: 8),
                const Text(
                  'Saved expenses follow your backup, export and Family settings. Disconnect anytime here.',
                ),
                const SizedBox(height: 12),
              ],
              if (alerts.error != null) ...[
                Text(alerts.error!),
                const SizedBox(height: 16),
              ],
              if (alerts.enabled) ...[
                Text(
                  'Connected accounts (${alerts.accounts.length})',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 8),
                for (final box in alerts.accounts) mailbox(box, locked),
                const SizedBox(height: 8),
              ],
              if (android) ...[
                if (alerts.enabled)
                  const Text(
                    'Connecting gives read-only access to the selected mailbox. We automatically save supported debits from bank emails on this device. Saved expenses follow your backup, export and Family settings.',
                  ),
                const SizedBox(height: 12),
                FirstSyncDays(
                  daysBack: daysBack,
                  enabled: !locked,
                  onDaysChanged: (days) => setState(() => daysBack = days),
                ),
                const SizedBox(height: 6),
                Text(
                  'Applies to the next mailbox. Earlier emails stay excluded. Your login stays the same.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
              ],
              OutlinedButton.icon(
                onPressed: locked ? null : () => connect(),
                icon: const Icon(Icons.add),
                label: Text(
                  alerts.enabled
                      ? 'Add another Gmail account'
                      : 'Connect Gmail',
                ),
              ),
              if (alerts.busy) GmailCheckStatus(connecting: !alerts.enabled),
              if (alerts.enabled) ...[
                const SizedBox(height: 8),
                TourTip(
                  2,
                  'Manage checks',
                  'Sync active accounts together or use the menu beside an address to manage just that account.',
                  child: FilledButton(
                    onPressed:
                        locked || alerts.accounts.every((a) => a.paused)
                            ? null
                            : () => alerts.check(force: true),
                    child: _GmailActionLabel(
                      busy: locked,
                      label: 'Sync all accounts',
                      progress: saving ? 'Saving...' : 'Checking...',
                    ),
                  ),
                ),
                if (alerts.items.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Text(
                    'Needs review',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ] else if (!locked &&
                    alerts.error == null &&
                    alerts.accounts.any((a) => !a.paused) &&
                    alerts.accounts.every((a) => a.issue == null) &&
                    logged.isEmpty)
                  const GmailCheckStatus(complete: true),
                for (final item in alerts.items)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '₹${item.amount.toStringAsFixed(2)} · ${item.bank}',
                    ),
                    subtitle: Text(
                      '${DateFormat('d MMM, h:mm a').format(item.date)} · ${alerts.source(item)?.email ?? 'SMS'}',
                    ),
                    onTap: locked ? null : () => review(item),
                    trailing: IconButton(
                      tooltip: 'Skip this alert',
                      onPressed: locked ? null : () => alerts.dismiss(item),
                      icon: const Icon(Icons.close),
                    ),
                  ),
                if (logged.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Text(
                    'Automatically logged',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  for (final expense in logged)
                    ListTile(
                      onTap: locked
                          ? null
                          : () => AddExpenseSheet.showToEdit(context, expense),
                      trailing: const Icon(Icons.chevron_right),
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
              ],
            ],
          );
        },
      ),
    ),
  );
}

class GmailCheckStatus extends StatelessWidget {
  const GmailCheckStatus({
    super.key,
    this.connecting = false,
    this.complete = false,
  });
  final bool connecting;
  final bool complete;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Semantics(
      liveRegion: true,
      child: Text(
        complete
            ? 'Nothing needs review. Automatically saved expenses appear in your ledger.'
            : connecting
            ? 'Waiting for Google to connect your account. This may take a moment.'
            : 'Looking for bank alerts. You can use the rest of the app while we check.',
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.5),
      ),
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

class _AddressDialog extends StatefulWidget {
  const _AddressDialog({required this.initial});
  final String initial;
  @override
  State<_AddressDialog> createState() => _AddressDialogState();
}

class _AddressDialogState extends State<_AddressDialog> {
  late final controller = TextEditingController(text: widget.initial);
  bool invalid = false;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void submit() {
    final address = mailboxAddress(controller.text);
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(address)) {
      setState(() => invalid = true);
      return;
    }
    Navigator.pop(context, address);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Add Gmail account'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Enter the Google address that receives bank alerts. Your ExpenCircle login stays the same.',
        ),
        const SizedBox(height: 12),
        TextField(
          controller: controller,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          onSubmitted: (_) => submit(),
          decoration: InputDecoration(
            labelText: 'Gmail address',
            errorText: invalid ? 'Enter a valid email address' : null,
          ),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: submit, child: const Text('Continue')),
    ],
  );
}

class GmailSyncSummary extends StatelessWidget {
  const GmailSyncSummary(this.box, {super.key});
  final GmailMailbox box;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final metrics = [
      ('SMS matched', box.smsCount),
      ('Gmail logged', box.loggedCount),
      ('To review', box.pending),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      child: LayoutBuilder(
        builder: (context, bounds) {
          final stacked =
              bounds.maxWidth <
              MediaQuery.textScalerOf(
                    context,
                  ).scale(theme.labelMedium?.fontSize ?? 12) *
                  21;
          return Flex(
            direction: stacked ? Axis.vertical : Axis.horizontal,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (label, count) in metrics)
                if (stacked)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    child: Row(
                      children: [
                        Expanded(child: Text(label, style: theme.labelMedium)),
                        Text('$count', style: theme.titleMedium),
                      ],
                    ),
                  )
                else
                  Expanded(
                    child: MergeSemantics(
                      child: Column(
                        children: [
                          Text('$count', style: theme.titleMedium),
                          Text(
                            label,
                            style: theme.labelMedium,
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}
