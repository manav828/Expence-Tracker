import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:provider/provider.dart';
import '../providers/family_app_scope.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/family_finance.dart';
import '../services/storage_preference_service.dart';
import '../providers/expense_provider.dart';

class FamilyHome extends StatefulWidget {
  const FamilyHome({super.key, required this.personal, this.finance});
  final FamilyFinance? finance;
  final Widget personal;
  @override
  State<FamilyHome> createState() => _FamilyHomeState();
}

class _FamilyHomeState extends State<FamilyHome> with WidgetsBindingObserver {
  late final service =
      widget.finance ??
      context.read<FamilyAppScope?>()?.finance ??
      FamilyFinance.instance;
  bool family = false, loading = false;
  String? error;
  FamilyMap? report;
  DateTime month = DateTime.now();
  int generation = 0;
  Timer? debounce;
  RealtimeChannel? channel;
  String? watched;
  Future<dynamic>? _memberOptions;
  String? _memberOptionsHousehold;
  void watchRevision() {
    final next = family && service.contributing ? service.selected : null;
    if (next == watched) return;
    if (channel != null) {
      unawaited(Supabase.instance.client.removeChannel(channel!));
    }
    watched = next;
    channel = null;
    if (next != null) {
      channel =
          Supabase.instance.client
              .channel('family-home-$next')
              .onPostgresChanges(
                event: PostgresChangeEvent.update,
                schema: 'public',
                table: 'finance_households',
                filter: PostgresChangeFilter(
                  type: PostgresChangeFilterType.eq,
                  column: 'id',
                  value: next,
                ),
                callback: (_) => changed(),
              )
              .subscribe();
    }
  }

  String money(dynamic v) => NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  ).format((v as num) / 100);
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    service.addListener(changed);
    service.discover();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    service.removeListener(changed);
    if (channel != null) {
      unawaited(Supabase.instance.client.removeChannel(channel!));
    }
    debounce?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) service.discover();
  }

  void changed() {
    if (!mounted) return;
    watchRevision();
    setState(() {
      _memberOptions = null;
      if (!service.joined) report = null;
    });
    debounce?.cancel();
    if (family && service.joined) {
      debounce = Timer(const Duration(milliseconds: 200), refresh);
    }
  }

  String get period => FamilyFinance.date(DateTime(month.year, month.month));
  Future<void> refresh() async {
    final token = ++generation;
    final user = service.uid, household = service.selected;
    if (!family || !service.joined) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final r = await service.rpc('summary', p: {'month': period});
      if (mounted &&
          generation == token &&
          service.uid == user &&
          service.selected == household) {
        setState(() => report = FamilyMap.from(r));
      }
    } catch (_) {
      if (mounted && token == generation) {
        setState(() {
          report = null;
          error = 'Could not load family finances. Pull down to retry.';
        });
      }
    } finally {
      if (mounted && token == generation) setState(() => loading = false);
    }
  }

  Future<void> perform(String action, FamilyMap p) async {
    try {
      await service.rpc(action, p: p);
      await service.discover();
      await refresh();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not save: $e')));
      }
    }
  }

  Future<void> individualSharing() async {
    try {
      final rows = List<FamilyMap>.from(
        await service.rpc('individual_members'),
      );
      final mine = rows.where((m) => m['mine'] == true).firstOrNull;
      if (!mounted || mine == null) return;
      var enabled = mine['enabled'] == true;
      var history =
          enabled && mine['from'] == null ? 'available_history' : 'from_today';
      final saved = await showDialog<bool>(
        context: context,
        builder:
            (ctx) => StatefulBuilder(
              builder:
                  (ctx, update) => AlertDialog(
                    title: const Text('Individual view access'),
                    content: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Allow family members to view your shared transactions and spending analysis separately. Hidden transactions are never shown. Other members cannot edit your entries.',
                          ),
                          SwitchListTile(
                            title: const Text('Allow individual view'),
                            value: enabled,
                            onChanged: (v) => update(() => enabled = v),
                          ),
                          if (enabled) ...[
                            RadioListTile<String>(
                              title: const Text('From today'),
                              value: 'from_today',
                              groupValue: history,
                              onChanged: (v) => update(() => history = v!),
                            ),
                            RadioListTile<String>(
                              title: const Text('Available family history'),
                              subtitle: const Text(
                                'Shared transactions already synced to this family.',
                              ),
                              value: 'available_history',
                              groupValue: history,
                              onChanged: (v) => update(() => history = v!),
                            ),
                          ],
                        ],
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Save'),
                      ),
                    ],
                  ),
            ),
      );
      if (saved != true) return;
      await service.rpc(
        'individual_settings',
        p: {'enabled': enabled, 'history': history},
      );
      if (mounted) setState(() => _memberOptions = null);
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Individual view preference saved.')),
        );
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not update individual access. Please try again.',
            ),
          ),
        );
    }
  }

  Future<void> settings({bool join = false}) async {
    var income = service.home?['income'] == true,
        hidden = service.home?['hidden'] == true;
    String name = '';
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder:
                (ctx, update) => AlertDialog(
                  title: Text(
                    join ? 'Join Family Finance' : 'Sharing preferences',
                  ),
                  content: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'From today, recorded expenses count toward household spending. Hidden details stay private. Other members may infer amounts from changes in totals.',
                        ),
                        if (join)
                          const Padding(
                            padding: EdgeInsets.only(top: 12),
                            child: Text(
                              'Family Finance requires personal expenses to sync to the cloud on every change.',
                            ),
                          ),
                        if (join)
                          TextField(
                            decoration: const InputDecoration(
                              labelText: 'Your display name',
                            ),
                            onChanged: (v) => name = v,
                          ),
                        SwitchListTile(
                          title: const Text('Share future income'),
                          value: income,
                          onChanged: (v) => update(() => income = v),
                        ),
                        SwitchListTile(
                          title: const Text('Hide details by default'),
                          value: hidden,
                          onChanged: (v) => update(() => hidden = v),
                        ),
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(join ? 'Join' : 'Save'),
                    ),
                  ],
                ),
          ),
    );
    if (ok == true) {
      if (join && !await enableFamilyCloud()) return;
      await perform(join ? 'join' : 'preferences', {
        'label': name,
        'income': income,
        'hidden': hidden,
      });
    }
  }

  Future<bool> enableFamilyCloud() async {
    if (!identical(service, FamilyFinance.instance)) return true;
    try {
      final provider =
          context.read<FamilyAppScope?>()?.personalExpenses ??
          context.read<ExpenseProvider>();
      await StoragePreferenceService.setMode(StorageMode.cloud);
      await StoragePreferenceService.setBackupSchedule(
        CloudBackupSchedule.onEveryChange,
      );
      await provider.syncAndReconcileCloud();
      return true;
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not sync your personal expenses. Please check your connection and try again.',
            ),
          ),
        );
      return false;
    }
  }

  List<FamilyMap> get members => List<FamilyMap>.from(report?['members'] ?? []);
  String memberName(dynamic id) =>
      members.where((m) => m['id'] == id).firstOrNull?['name'] ?? 'Member';
  Future<void> form(String action) async {
    final me = report!['me'];
    String scope = 'household', label = '', amount = '', kind = 'expense';
    String? person =
        action == 'transfer'
            ? (members.where((m) => m['id'] != me).firstOrNull?['id'])
            : me;
    var entryDate = DateTime.now();
    bool private = service.home?['hidden'] == true;
    String? validation;
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder: (ctx, update) {
              final choices =
                  members
                      .where(
                        (m) =>
                            action == 'transfer'
                                ? m['id'] != me
                                : action == 'managed'
                                ? m['mine'] == true
                                : m['id'] != null,
                      )
                      .toList();
              if (action == 'managed' &&
                  !choices.any((m) => m['id'] == person)) {
                person = choices.firstOrNull?['id'];
              }
              return AlertDialog(
                title: Text(switch (action) {
                  'budget' => 'Set monthly budget',
                  'transfer' => 'Record family transfer',
                  'dependant' => 'Add managed member',
                  'refund' => 'Record family refund',
                  _ => 'Record for a dependant',
                }),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (action == 'budget')
                        DropdownButtonFormField<String>(
                          value: scope,
                          items: const [
                            DropdownMenuItem(
                              value: 'household',
                              child: Text('Household'),
                            ),
                            DropdownMenuItem(
                              value: 'category',
                              child: Text('Category'),
                            ),
                            DropdownMenuItem(
                              value: 'member',
                              child: Text('Member'),
                            ),
                          ],
                          onChanged: (v) => update(() => scope = v!),
                        ),
                      if (action == 'managed')
                        DropdownButtonFormField<String>(
                          value: kind,
                          items: const [
                            DropdownMenuItem(
                              value: 'expense',
                              child: Text('Expense'),
                            ),
                            DropdownMenuItem(
                              value: 'refund',
                              child: Text('Refund'),
                            ),
                          ],
                          onChanged: (v) => update(() => kind = v!),
                        ),
                      if (scope == 'member' ||
                          action == 'transfer' ||
                          action == 'managed')
                        DropdownButtonFormField<String>(
                          value: person,
                          decoration: InputDecoration(
                            labelText:
                                action == 'transfer' ? 'Recipient' : 'Member',
                          ),
                          items:
                              choices
                                  .map(
                                    (m) => DropdownMenuItem<String>(
                                      value: m['id'],
                                      child: Text(m['name']),
                                    ),
                                  )
                                  .toList(),
                          onChanged: (v) => update(() => person = v),
                        ),
                      if (action == 'refund' ||
                          scope == 'category' ||
                          action == 'dependant' ||
                          action == 'managed')
                        TextField(
                          decoration: InputDecoration(
                            labelText:
                                action == 'dependant'
                                    ? 'Member name'
                                    : 'Category',
                          ),
                          onChanged: (v) => label = v.trim(),
                        ),
                      if (action != 'dependant')
                        TextField(
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Amount (₹)',
                          ),
                          onChanged: (v) => amount = v.trim(),
                        ),
                      if (['managed', 'refund', 'transfer'].contains(action))
                        ListTile(
                          title: const Text('Date'),
                          subtitle: Text(FamilyFinance.date(entryDate)),
                          onTap: () async {
                            final date = await showDatePicker(
                              context: ctx,
                              initialDate: entryDate,
                              firstDate: DateTime(2000),
                              lastDate: DateTime.now(),
                            );
                            if (date != null && ctx.mounted) {
                              update(() => entryDate = date);
                            }
                          },
                        ),
                      if (action == 'managed' || action == 'refund')
                        SwitchListTile(
                          title: const Text('Hide this transaction'),
                          subtitle: const Text(
                            'Only the amount counts toward family totals.',
                          ),
                          value: private,
                          onChanged: (v) => update(() => private = v),
                        ),
                      if (validation != null) Text(validation!),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: () {
                      if ((action != 'dependant' &&
                              (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(amount) ||
                                  (double.tryParse(amount) ?? 0) <= 0)) ||
                          ((action == 'refund' ||
                                  scope == 'category' ||
                                  action == 'dependant' ||
                                  action == 'managed') &&
                              label.isEmpty) ||
                          ((action == 'managed' || action == 'transfer') &&
                              person == null)) {
                        update(() => validation = 'Complete the fields above.');
                        return;
                      }
                      Navigator.pop(ctx, true);
                    },
                    child: const Text('Save'),
                  ),
                ],
              );
            },
          ),
    );
    if (ok != true) return;
    final n = ((double.tryParse(amount) ?? 0) * 100).round();
    if (action == 'dependant') {
      await perform(action, {'label': label});
      return;
    }
    if (action == 'budget') {
      await perform(action, {
        'month': period,
        'scope': scope,
        'target':
            scope == 'member'
                ? person
                : scope == 'category'
                ? label
                : '',
        'paise': n,
      });
      return;
    }
    final day = FamilyFinance.date(entryDate);
    await perform('save', {
      'operation': service.uuid.v4(),
      'id': service.uuid.v4(),
      'version': 0,
      'day': day,
      'month': day,
      'member': action == 'managed' ? person : me,
      'kind':
          action == 'transfer'
              ? 'transfer'
              : action == 'refund'
              ? 'refund'
              : kind,
      'recipient': action == 'transfer' ? person : null,
      'hidden': action != 'transfer' && private,
      if (!private) 'category': label,
      'paise': n,
    });
  }

  @override
  Widget build(BuildContext context) {
    final scope = context.watch<FamilyAppScope?>();
    final selected = scope?.active ?? family;
    if (selected &&
        scope != null &&
        (_memberOptions == null ||
            _memberOptionsHousehold != service.selected)) {
      _memberOptionsHousehold = service.selected;
      _memberOptions = service.rpc('individual_members');
    }
    if (service.homes.isEmpty) return widget.personal;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: SegmentedButton<bool>(
                      expandedInsets: EdgeInsets.zero,
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: false, label: Text('Personal')),
                        ButtonSegment(value: true, label: Text('Family')),
                      ],
                      style: ButtonStyle(
                        backgroundColor: WidgetStateProperty.resolveWith(
                          (states) =>
                              states.contains(WidgetState.selected)
                                  ? Theme.of(context).colorScheme.primary
                                  : AppPalette.adapt(
                                    context,
                                    Colors.white,
                                    AppColorRole.surface,
                                  ),
                        ),
                        foregroundColor: WidgetStateProperty.resolveWith(
                          (states) =>
                              states.contains(WidgetState.selected)
                                  ? Theme.of(context).colorScheme.onPrimary
                                  : Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      selected: {selected},
                      onSelectionChanged: (value) async {
                        final next = value.first;
                        if (next && !service.joined) {
                          await settings(join: true);
                          if (!service.joined) return;
                        } else if (next &&
                            identical(service, FamilyFinance.instance) &&
                            (!await StoragePreferenceService.isCloud() ||
                                await StoragePreferenceService.getBackupSchedule() !=
                                    CloudBackupSchedule.onEveryChange)) {
                          if (!context.mounted) return;
                          final proceed = await showDialog<bool>(
                            context: context,
                            builder:
                                (ctx) => AlertDialog(
                                  title: const Text('Sync family finances'),
                                  content: const Text(
                                    'Family Finance requires personal expenses to sync to the cloud on every change. Hidden transactions remain private.',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed:
                                          () => Navigator.pop(ctx, false),
                                      child: const Text('Not now'),
                                    ),
                                    FilledButton(
                                      onPressed: () => Navigator.pop(ctx, true),
                                      child: const Text('Sync and continue'),
                                    ),
                                  ],
                                ),
                          );
                          if (proceed != true ||
                              !mounted ||
                              !await enableFamilyCloud())
                            return;
                        }
                        if (!mounted) return;
                        setState(() => family = next);
                        if (scope != null) await scope.select(next);
                        if (next && scope == null) await refresh();
                      },
                    ),
                  ),
                ),
              ),
              if (selected && service.homes.length > 1)
                PopupMenuButton<String>(
                  tooltip: 'Choose household',
                  icon: const Icon(Icons.home_work_outlined),
                  onSelected: (id) => service.selectHome(id),
                  itemBuilder:
                      (_) => [
                        for (final home in service.homes)
                          PopupMenuItem(
                            value: home['id'] as String,
                            child: Text(home['label'] ?? 'Family'),
                          ),
                      ],
                ),
              if (selected)
                IconButton(
                  tooltip: 'Family sharing and management',
                  icon: const Icon(Icons.people_outline),
                  onPressed: () async {
                    family = true;
                    await refresh();
                    if (!context.mounted || report == null) return;
                    await showModalBottomSheet<void>(
                      context: context,
                      builder:
                          (ctx) => SafeArea(
                            child: ListView(
                              shrinkWrap: true,
                              children: [
                                ListTile(
                                  title: const Text('Sharing preferences'),
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    settings();
                                  },
                                ),
                                ListTile(
                                  title: const Text('Individual view access'),
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    individualSharing();
                                  },
                                ),
                                ListTile(
                                  title: const Text('Members & access'),
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    manageMembers();
                                  },
                                ),
                                if (service.home?['readOnly'] != true) ...[
                                  ListTile(
                                    title: const Text('Record family transfer'),
                                    onTap: () {
                                      Navigator.pop(ctx);
                                      form('transfer');
                                    },
                                  ),
                                  if (report?['manager'] == true)
                                    ListTile(
                                      title: const Text(
                                        'Set household or member budget',
                                      ),
                                      onTap: () {
                                        Navigator.pop(ctx);
                                        form('budget');
                                      },
                                    ),
                                  if (report?['manager'] == true)
                                    ListTile(
                                      title: const Text('Add managed member'),
                                      onTap: () {
                                        Navigator.pop(ctx);
                                        form('dependant');
                                      },
                                    ),
                                ],
                              ],
                            ),
                          ),
                    );
                  },
                ),
            ],
          ),
        ),
        if (selected && scope != null)
          FutureBuilder<dynamic>(
            future: _memberOptions,
            builder: (context, snapshot) {
              if (!snapshot.hasData || snapshot.data is! List)
                return const SizedBox.shrink();
              final available =
                  List<FamilyMap>.from(snapshot.data as List)
                      .where((m) => m['enabled'] == true && m['mine'] != true)
                      .toList();
              if (available.isEmpty && scope.selectedMember == null)
                return const SizedBox.shrink();
              final valid = available.any(
                (m) => m['id'] == scope.selectedMember,
              );
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: DropdownButton<String>(
                  isExpanded: true,
                  value:
                      valid
                          ? scope.selectedMember
                          : (scope.selectedMember == null
                              ? ''
                              : '__unavailable'),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('Entire family'),
                    ),
                    if (!valid && scope.selectedMember != null)
                      const DropdownMenuItem(
                        value: '__unavailable',
                        enabled: false,
                        child: Text('Member access unavailable'),
                      ),
                    for (final member in available)
                      DropdownMenuItem(
                        value: member['id'] as String,
                        child: Text(member['name'] as String),
                      ),
                  ],
                  onChanged:
                      (value) => scope.selectMember(value == '' ? null : value),
                ),
              );
            },
          ),
        if (selected && scope?.loading == true) const LinearProgressIndicator(),
        if (selected && scope?.error != null)
          ListTile(
            title: Text(scope!.error!),
            trailing: TextButton(
              onPressed: scope.refresh,
              child: const Text('Retry'),
            ),
          ),
        if (selected && service.home?['readOnly'] == true)
          const ListTile(title: Text('Family history · read only')),
        if (selected)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              scope?.selectedMember == null
                  ? 'Includes private monthly amounts. Daily views show shared details.'
                  : 'Read-only member view. Hidden transactions are excluded.',
              style: const TextStyle(fontSize: 11),
            ),
          ),
        Expanded(child: widget.personal),
      ],
    );
  }

  Future<void> manageMembers() async {
    await showModalBottomSheet<void>(
      context: context,
      builder:
          (ctx) => SafeArea(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final m in members)
                  ListTile(
                    title: Text(m['name']),
                    subtitle: Text(
                      m['managed'] == true
                          ? 'Managed profile'
                          : m['active'] == true
                          ? 'Contributing'
                          : 'Participation paused',
                    ),
                    trailing:
                        m['mine'] == true
                            ? TextButton(
                              child: const Text('Link email'),
                              onPressed: () async {
                                String email = '';
                                final ok = await showDialog<bool>(
                                  context: ctx,
                                  builder:
                                      (d) => AlertDialog(
                                        title: const Text(
                                          'Link a paid family seat',
                                        ),
                                        content: TextField(
                                          keyboardType:
                                              TextInputType.emailAddress,
                                          onChanged: (v) => email = v,
                                          decoration: const InputDecoration(
                                            labelText: 'Invited member email',
                                          ),
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () => Navigator.pop(d),
                                            child: const Text('Cancel'),
                                          ),
                                          FilledButton(
                                            onPressed:
                                                () => Navigator.pop(d, true),
                                            child: const Text('Link'),
                                          ),
                                        ],
                                      ),
                                );
                                if (ok == true && ctx.mounted) {
                                  Navigator.pop(ctx);
                                  await perform('link', {
                                    'member': m['id'],
                                    'email': email,
                                  });
                                }
                              },
                            )
                            : report?['owner'] == true &&
                                m['account'] != null &&
                                m['account'] != service.uid
                            ? TextButton(
                              child: Text(
                                m['manager'] == true
                                    ? 'Remove manager'
                                    : 'Make manager',
                              ),
                              onPressed: () {
                                Navigator.pop(ctx);
                                perform('manager', {
                                  'member': m['id'],
                                  'enabled': m['manager'] != true,
                                });
                              },
                            )
                            : null,
                  ),
                ListTile(
                  title: const Text('Stop contributing'),
                  subtitle: const Text(
                    'Previous contributions remain in historical reports.',
                  ),
                  onTap: () async {
                    final ok = await showDialog<bool>(
                      context: ctx,
                      builder:
                          (d) => AlertDialog(
                            title: const Text('Stop sharing future entries?'),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(d),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(d, true),
                                child: const Text('Stop sharing'),
                              ),
                            ],
                          ),
                    );
                    if (ok == true && ctx.mounted) {
                      Navigator.pop(ctx);
                      await perform('leave', {});
                    }
                  },
                ),
              ],
            ),
          ),
    );
  }

  void changeMonth(int n) {
    setState(() {
      month = DateTime(month.year, month.month + n);
      report = null;
    });
    refresh();
  }
}
