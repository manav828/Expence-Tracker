import 'settings_heading.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_palette.dart';
import '../screens/family_invitations_screen.dart';
import '../services/family_finance.dart';
import '../providers/family_app_scope.dart';
import 'common/responsive_layout.dart';

class FamilyMemberAvatar extends StatelessWidget {
  const FamilyMemberAvatar({super.key, required this.member});
  final FamilyMap member;
  @override
  Widget build(BuildContext context) {
    final name = (member['name'] as String? ?? '').trim();
    final url = member['avatar'] as String?;
    ImageProvider? photo;
    try {
      if (url != null && url.startsWith('data:image/')) {
        photo = MemoryImage(base64Decode(url.substring(url.indexOf(',') + 1)));
      } else if (url != null && Uri.tryParse(url)?.scheme == 'https') {
        photo = NetworkImage(url);
      }
    } catch (_) {}
    final fallback = Text(
      name.isEmpty ? '?' : name.characters.first.toUpperCase(),
    );
    return CircleAvatar(
      child:
          photo == null
              ? fallback
              : ClipOval(
                child: Image(
                  image: photo,
                  width: 40,
                  height: 40,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Center(child: fallback),
                ),
              ),
    );
  }
}

Future<void> showFamilyMembers(
  BuildContext context,
  FamilyFinance finance, {
  Future<bool> Function()? canInvite,
  VoidCallback? onInvite,
}) async {
  final parentNavigator = Navigator.of(context);
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    isScrollControlled: true,
    builder:
        (_) => SizedBox(
          height: MediaQuery.sizeOf(context).height * .55,
          child: _FamilyMembers(
            finance: finance,
            parentNavigator: parentNavigator,
            canInvite: canInvite,
            onInvite: onInvite,
          ),
        ),
  );
}

class _FamilyMembers extends StatefulWidget {
  const _FamilyMembers({
    required this.finance,
    required this.parentNavigator,
    this.canInvite,
    this.onInvite,
  });
  final FamilyFinance finance;
  final NavigatorState parentNavigator;
  final Future<bool> Function()? canInvite;
  final VoidCallback? onInvite;
  @override
  State<_FamilyMembers> createState() => _FamilyMembersState();
}

class _FamilyMembersState extends State<_FamilyMembers> {
  late Future<dynamic> rows = widget.finance.rpc('individual_members');
  late Future<bool> inviteAllowed = _checkCanInvite();

  Future<bool> _checkCanInvite() async {
    if (widget.canInvite != null) {
      try {
        return await widget.canInvite!();
      } catch (_) {
        return false;
      }
    }
    if (!identical(widget.finance, FamilyFinance.instance)) {
      return false;
    }
    try {
      return (await familyInviteAction('status'))['active'] == true;
    } catch (_) {
      return false;
    }
  }

  void _openInvite() {
    Navigator.of(context).pop();
    if (widget.onInvite != null) {
      widget.onInvite!();
      return;
    }
    unawaited(
      widget.parentNavigator
          .push<void>(
            MaterialPageRoute<void>(
              builder: (_) => const FamilyInvitationsScreen(),
            ),
          )
          .then((_) => widget.finance.discover()),
    );
  }

  Widget _buildInviteButton() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
    child: SizedBox(
      width: double.infinity,
      child: FilledButton.tonalIcon(
        onPressed: _openInvite,
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: const Text('Invite new member'),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text('Family members', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      Expanded(
        child: FutureBuilder<bool>(
          future: inviteAllowed,
          builder: (context, inviteSnap) {
            final allowInvite = inviteSnap.data == true;
            return FutureBuilder<dynamic>(
              future: rows,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed:
                              () => setState(() {
                                rows = widget.finance.rpc('individual_members');
                                inviteAllowed = _checkCanInvite();
                              }),
                          child: const Text('Could not load members. Retry'),
                        ),
                        if (allowInvite) _buildInviteButton(),
                      ],
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final members = List<FamilyMap>.from(snapshot.data as List);
                if (members.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('No family members yet'),
                        if (allowInvite) _buildInviteButton(),
                      ],
                    ),
                  );
                }
                return ListView(
                  children: [
                    for (final member in members)
                      ListTile(
                        leading: FamilyMemberAvatar(member: member),
                        title: Text(
                          '${member['name']}${member['mine'] == true ? ' (You)' : ''}',
                        ),
                        subtitle: Text(
                          member['enabled'] == true
                              ? 'Individual view shared'
                              : 'Individual view private',
                        ),
                      ),
                    if (allowInvite) _buildInviteButton(),
                  ],
                );
              },
            );
          },
        ),
      ),
    ],
  );
}

class FamilyIndividualSharingTile extends StatefulWidget {
  const FamilyIndividualSharingTile({super.key, this.finance});
  final FamilyFinance? finance;
  @override
  State<FamilyIndividualSharingTile> createState() =>
      _FamilyIndividualSharingTileState();
}

class _FamilyIndividualSharingTileState
    extends State<FamilyIndividualSharingTile> {
  late final finance = widget.finance ?? FamilyFinance.instance;
  bool? enabled;
  bool limitedHistory = false;
  bool busy = false;
  String? error;
  String? identity;
  int generation = 0;
  @override
  void initState() {
    super.initState();
    finance.addListener(changed);
    changed();
  }

  void changed() {
    final next = '${finance.uid}/${finance.selected}/${finance.contributing}';
    if (next == identity) return;
    identity = next;
    generation++;
    enabled = null;
    error = null;
    if (finance.contributing) load();
    if (mounted) setState(() {});
  }

  Future<void> load() async {
    final token = ++generation;
    try {
      final rows = List<FamilyMap>.from(
        await finance.rpc('individual_members'),
      );
      if (!mounted || token != generation) return;
      setState(() {
        final own = rows.where((m) => m['mine'] == true).firstOrNull;
        enabled = own?['enabled'] == true;
        limitedHistory = enabled == true && own?['from'] != null;
        error = null;
      });
    } catch (_) {
      if (mounted && token == generation) {
        setState(
          () => error = 'Could not load sharing preference. Tap to retry.',
        );
      }
    }
  }

  Future<void> save(bool value) async {
    final household = finance.selected;
    setState(() => busy = true);
    try {
      await finance.rpc(
        'individual_settings',
        household: household,
        p: {'enabled': value, 'history': 'available_history'},
      );
      if (!mounted || household != finance.selected) return;
      setState(() {
        enabled = value;
        limitedHistory = false;
      });
      await finance.discover();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save sharing preference. Please retry.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    generation++;
    finance.removeListener(changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!finance.contributing) return const SizedBox.shrink();
    final iconColor = AppPalette.adapt(
      context,
      AppColors.primary,
      AppColorRole.accent,
    );
    if (error != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Divider(height: 1, indent: 56),
          ListTile(
            leading: Icon(Icons.manage_accounts_outlined, color: iconColor),
            title: const Text(
              'Individual view access',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(error!),
            trailing: const Icon(Icons.refresh_rounded),
            onTap: load,
          ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Divider(height: 1, indent: 56),
        ListTile(
          leading: Icon(Icons.manage_accounts_outlined, color: iconColor),
          title: SettingsHeading(
            'Individual view access',
            limitedHistory
                ? 'Sharing is on for newer transactions only.'
                : 'Let family members see your past and future synced transactions. Hidden details stay private. Income and spending count toward family totals.',
            illustration: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.asset(
                'screen/individual_view_illustration.png',
                height: 140,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
          ),
          trailing: Switch(
            value: enabled ?? false,
            onChanged: busy || enabled == null ? null : save,
          ),
        ),
        if (limitedHistory)
          TextButton(
            onPressed: busy ? null : () => save(true),
            child: const Text('Share all synced history'),
          ),
      ],
    );
  }
}

class FamilyMemberFilter extends StatefulWidget {
  const FamilyMemberFilter({super.key});
  @override
  State<FamilyMemberFilter> createState() => _FamilyMemberFilterState();
}

class _FamilyMemberFilterState extends State<FamilyMemberFilter> {
  Future<dynamic>? rows;
  String? identity;
  @override
  Widget build(BuildContext context) {
    final scope = context.watch<FamilyAppScope?>();
    if (scope == null || !scope.active) return const SizedBox.shrink();
    final next =
        '${scope.finance.uid}/${scope.finance.selected}/${scope.memberListRevision}';
    if (next != identity) {
      identity = next;
      rows = scope.finance.rpc('individual_members');
    }
    return FutureBuilder<dynamic>(
      future: rows,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (scope.selectedMember != null)
                TextButton(
                  onPressed: () => scope.selectMember(null),
                  child: const Text('Entire family'),
                ),
              TextButton(
                onPressed: () => setState(() => identity = null),
                child: const Text('Retry member filter'),
              ),
            ],
          );
        }
        final members =
            snapshot.connectionState == ConnectionState.done && snapshot.hasData
                ? List<FamilyMap>.from(snapshot.data as List)
                : <FamilyMap>[];
        final available =
            members
                .where((m) => m['enabled'] == true && m['mine'] != true)
                .toList();
        final selected =
            available
                .where((m) => scope.selectedMembers.contains(m['id']))
                .toList();
        final label =
            scope.selectedMembers.isEmpty
                ? 'Entire family'
                : selected.length != scope.selectedMembers.length
                ? 'Member access unavailable'
                : selected.length == 1
                ? selected.single['name'] as String
                : '${selected.length} members selected';
        return ResponsiveCenter(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed:
                      snapshot.hasData
                          ? () async {
                            final draft = {
                              for (final member in selected)
                                member['id'] as String,
                            };
                            final picked = await showDialog<Set<String>>(
                              context: context,
                              builder:
                                  (dialog) => StatefulBuilder(
                                    builder:
                                        (context, update) => AlertDialog(
                                          title: const Text(
                                            'View transactions',
                                          ),
                                          content: SizedBox(
                                            width: 370,
                                            child: SingleChildScrollView(
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  CheckboxListTile(
                                                    title: const Text(
                                                      'Entire family',
                                                    ),
                                                    value: draft.isEmpty,
                                                    onChanged:
                                                        (_) =>
                                                            update(draft.clear),
                                                  ),
                                                  for (final member
                                                      in available)
                                                    CheckboxListTile(
                                                      title: Text(
                                                        member['name']
                                                            as String,
                                                      ),
                                                      value: draft.contains(
                                                        member['id'],
                                                      ),
                                                      onChanged:
                                                          (value) => update(() {
                                                            final id =
                                                                member['id']
                                                                    as String;
                                                            if (value == true) {
                                                              draft.add(id);
                                                            } else {
                                                              draft.remove(id);
                                                            }
                                                          }),
                                                    ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed:
                                                  () => Navigator.pop(dialog),
                                              child: const Text('Cancel'),
                                            ),
                                            FilledButton(
                                              onPressed:
                                                  () => Navigator.pop(
                                                    dialog,
                                                    draft,
                                                  ),
                                              child: const Text('Apply'),
                                            ),
                                          ],
                                        ),
                                  ),
                            );
                            if (context.mounted && picked != null) {
                              await scope.selectMembers(picked);
                            }
                          }
                          : null,
                  child: Row(
                    children: [
                      const Icon(Icons.group_outlined, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(label, overflow: TextOverflow.ellipsis),
                      ),
                      const Icon(Icons.expand_more, size: 18),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// Earlier versions stored the same false value for defaults and explicit
// opt-outs. Only the member can authorize sharing their existing history.
class LegacyIncomeConsent extends StatelessWidget {
  const LegacyIncomeConsent({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = context.watch<FamilyAppScope?>();
    if (scope == null ||
        !scope.active ||
        !scope.writable ||
        scope.finance.home?['income'] != false) {
      return const SizedBox.shrink();
    }
    final finance = scope.finance;
    final household = finance.selected;
    final user = finance.uid;
    return TextButton(
      child: const Text('Include my previously excluded income'),
      onPressed: () async {
        final allow = await showDialog<bool>(
          context: context,
          builder:
              (dialog) => AlertDialog(
                title: const Text('Include income in Family?'),
                content: const Text(
                  'Your past and future synced income will count toward family totals. Your family can see shared entries. Hidden transaction details stay private.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialog),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(dialog, true),
                    child: const Text('Include income'),
                  ),
                ],
              ),
        );
        if (allow != true ||
            !context.mounted ||
            household != finance.selected ||
            user != finance.uid) {
          return;
        }
        try {
          await finance.rpc(
            'preferences',
            household: household,
            p: {'income': true, 'hidden': finance.home?['hidden'] == true},
          );
          await finance.discover();
          if (context.mounted && scope.active) await scope.refresh();
        } catch (_) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Could not include income. Please retry.'),
              ),
            );
          }
        }
      },
    );
  }
}
