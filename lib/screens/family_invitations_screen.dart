import 'package:expense_tracker/widgets/walkthrough.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/family_finance.dart';
import '../services/family_invite_links.dart';
import '../widgets/family_member_controls.dart';

Future<Map<String, dynamic>> familyInviteAction(
  String action, {
  String? token,
  String? person,
  String? seat,
}) async => Map<String, dynamic>.from(
  await Supabase.instance.client.rpc(
    'family_invites',
    params: {
      'action': action,
      if (token != null) 'invite_token': token,
      if (person != null) 'person': person,
      if (seat != null) 'seat_email': seat,
    },
  ),
);

class FamilyInvitationsScreen extends StatefulWidget {
  const FamilyInvitationsScreen({super.key});
  @override
  State<FamilyInvitationsScreen> createState() =>
      _FamilyInvitationsScreenState();
}

class _FamilyInvitationsScreenState extends State<FamilyInvitationsScreen> {
  late Future<Map<String, dynamic>> data = _loadStatus();
  bool busy = false;
  bool _refreshing = false;
  Map<String, dynamic>? _shown;
  Map<String, String> _memberAvatars = const {};
  Timer? _refreshTimer;

  Future<Map<String, dynamic>> _loadStatus() async {
    final status = await familyInviteAction('status');
    await _loadMemberAvatars();
    return status;
  }

  Future<void> _loadMemberAvatars() async {
    try {
      final finance = FamilyFinance.instance;
      if (finance.homes.isEmpty) await finance.discover();
      if (finance.selected == null) return;
      final summary = await finance.rpc('summary');
      final members = List<Map>.from((summary as Map)['members'] as List? ?? []);
      final avatars = <String, String>{};
      for (final m in members) {
        final name = (m['name'] as String? ?? '').trim().toLowerCase();
        final avatar = m['avatar'] as String?;
        if (name.isNotEmpty && avatar != null && avatar.isNotEmpty) {
          avatars[name] = avatar;
        }
      }
      if (mounted) _memberAvatars = avatars;
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    _refreshTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (ModalRoute.isCurrentOf(context) == true &&
          (lifecycle == null || lifecycle == AppLifecycleState.resumed)) {
        unawaited(_refresh(silent: true));
      }
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _refresh({bool silent = false}) async {
    if (busy || _refreshing) return;
    _refreshing = true;
    final previous = data;
    final request = _loadStatus();
    if (!silent) {
      setState(() {
        data = request;
      });
    }
    try {
      final status = await request;
      if (silent &&
          mounted &&
          !busy &&
          identical(data, previous) &&
          jsonEncode(status) != jsonEncode(_shown)) {
        setState(() {
          data = Future.value(status);
        });
      }
    } catch (_) {
      // Keep the last successful list during background refresh failures.
    } finally {
      _refreshing = false;
    }
  }

  Future<void> change(String action, {String? person, String? seat}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final result = await familyInviteAction(
        action,
        person: person,
        seat: seat,
      );
      if (mounted) {
        setState(() {
          data = Future.value(result);
        });
      }
    } on PostgrestException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not update invitations. Try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> remove(Map seat) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: Text(
              seat['assigned'] == true
                  ? 'Remove this member?'
                  : 'Cancel this invitation?',
            ),
            content: const Text(
              'This frees the seat so you can approve someone else.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Keep seat'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Free up seat'),
              ),
            ],
          ),
    );
    if (confirmed == true && mounted) {
      await change('remove', seat: seat['key'] as String);
    }
  }

  @override
  Widget build(BuildContext context) => Walkthrough('family.invites', child: Scaffold(
    appBar: AppBar(
      title: const Text('Family invitations'),
      actions: [
        IconButton(
          tooltip: 'Refresh requests',
          onPressed: busy ? null : _refresh,
          icon: const Icon(Icons.refresh, semanticLabel: 'Refresh requests'),
        ),
      ],
    ),
    body: FutureBuilder<Map<String, dynamic>>(
      future: data,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: _refresh,
              child: const Text('Could not load invitations. Retry'),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final status = snapshot.data!;
        _shown = status;
        if (status['active'] != true) {
          return const Center(
            child: Text('An active Family plan is required.'),
          );
        }
        final seats = (status['seats'] as List).cast<Map>();
        final requests = (status['requests'] as List).cast<Map>();
        final available =
            seats
                .where((s) => s['assigned'] != true && s['reserved'] != true)
                .length;
        final token = status['token'] as String?;
        final link = token == null ? null : FamilyInviteLinks.shareUri(token);
        final expiry = DateTime.tryParse(status['expiresAt']?.toString() ?? '');
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 380),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Image.asset(
                        'screen/family_invite_illustration.png',
                        height: 156,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder:
                            (_, __, ___) =>
                                const FamilyInvitationIllustration(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  margin: EdgeInsets.zero,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(
                      color: Theme.of(
                        context,
                      ).colorScheme.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: Theme.of(
                                  context,
                                ).colorScheme.primary.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.group_add_outlined,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Invite your family',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '$available of ${seats.length} seats available',
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            if (link != null)
                              PopupMenuButton<String>(
                                tooltip: 'Link options',
                                enabled: !busy,
                                onSelected: (_) => change('link'),
                                itemBuilder:
                                    (_) => const [
                                      PopupMenuItem(
                                        value: 'replace',
                                        child: Text('Replace link'),
                                      ),
                                    ],
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            TourTip(1, 'Invite your family', 'Create or share an invitation link. You decide which requests to approve.', child: FilledButton.icon(
                              onPressed:
                                  busy
                                      ? null
                                      : link == null
                                      ? () => change('link')
                                      : () => SharePlus.instance.share(
                                        ShareParams(uri: link),
                                      ),
                              icon: Icon(
                                link == null
                                    ? Icons.link
                                    : Icons.share_outlined,
                              ),
                              label: Text(
                                link == null
                                    ? 'Create invite link'
                                    : 'Share link',
                              ),
                            )),
                            if (link != null)
                              OutlinedButton.icon(
                                onPressed:
                                    busy
                                        ? null
                                        : () async {
                                          await Clipboard.setData(
                                            ClipboardData(
                                              text: link.toString(),
                                            ),
                                          );
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'Invitation link copied',
                                                ),
                                              ),
                                            );
                                          }
                                        },
                                icon: const Icon(Icons.copy_outlined, size: 18),
                                label: const Text('Copy link'),
                              ),
                          ],
                        ),
                        if (link != null && expiry != null) ...[
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest
                                  .withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.schedule_rounded,
                                  size: 15,
                                  color: Theme.of(
                                    context,
                                  ).textTheme.bodySmall?.color,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Link expires ${MaterialLocalizations.of(context).formatMediumDate(expiry.toLocal())}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                if (requests.isEmpty)
                  Text(
                    'No pending requests',
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                else
                  Text(
                    'Join requests',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                for (final request in requests)
                  Card(
                    child: ListTile(
                      title: Text('${request['name']}'),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (request['contact'] != null)
                            Text('${request['contact']}'),
                          Wrap(
                            spacing: 8,
                            children: [
                              TextButton(
                                onPressed:
                                    busy || available == 0
                                        ? null
                                        : () => change(
                                          'approve',
                                          person: request['id'] as String,
                                        ),
                                child: const Text('Approve'),
                              ),
                              TextButton(
                                onPressed:
                                    busy
                                        ? null
                                        : () => change(
                                          'decline',
                                          person: request['id'] as String,
                                        ),
                                child: const Text('Decline'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 24),
                TourTip(2, 'Manage family seats', 'Review who has joined and remove a member when you need to free a seat.', child: Text('Members', style: Theme.of(context).textTheme.titleMedium)),
                for (final seat in seats.where(
                  (seat) =>
                      seat['assigned'] == true || seat['reserved'] == true,
                ))
                  Builder(
                    builder: (context) {
                      final seatName =
                          (seat['name'] as String? ?? 'Available seat').trim();
                      final seatAvatar =
                          (seat['avatar'] ??
                                  seat['avatar_url'] ??
                                  seat['photo_url'] ??
                                  _memberAvatars[seatName.toLowerCase()])
                              ?.toString();
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading:
                            seat['assigned'] == true
                                ? FamilyMemberAvatar(
                                  member: {
                                    'name': seatName,
                                    if (seatAvatar != null)
                                      'avatar': seatAvatar,
                                  },
                                )
                                : const CircleAvatar(
                                  child: Icon(Icons.mail_outline),
                                ),
                        title: Text(seatName),
                        subtitle: Text(
                          seat['assigned'] == true
                              ? 'Member'
                              : seat['reserved'] == true
                              ? 'Email invite pending'
                              : 'Ready to assign',
                        ),
                        trailing: PopupMenuButton<String>(
                          tooltip: 'Member options',
                          enabled: !busy,
                          onSelected: (_) => remove(seat),
                          itemBuilder:
                              (_) => const [
                                PopupMenuItem(
                                  value: 'remove',
                                  child: Text('Remove'),
                                ),
                              ],
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        );
      },
    ),
  ));
}

class FamilyInvitationIllustration extends StatelessWidget {
  const FamilyInvitationIllustration({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      image: true,
      label: 'A shared invitation connects three family members',
      child: Container(
        height: 144,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            colors: [Color(0xFF232D16), Color(0xFF596C32)],
          ),
        ),
        child: Center(
          child: SizedBox(
            width: 238,
            height: 130,
            child: Stack(
              children: [
                Positioned(
                  left: 33,
                  top: 55,
                  child: Transform.rotate(
                    angle: -.18,
                    child: Container(
                      width: 162,
                      height: 34,
                      decoration: BoxDecoration(
                        color: const Color(0xFFC6D99B).withValues(alpha: .30),
                        borderRadius: BorderRadius.circular(35),
                      ),
                    ),
                  ),
                ),
                const Positioned(
                  left: 20,
                  top: 51,
                  child: CircleAvatar(
                    radius: 27,
                    backgroundColor: Color(0xFFC6D99B),
                    foregroundColor: Color(0xFF232D16),
                    child: Icon(Icons.person_rounded, size: 32),
                  ),
                ),
                const Positioned(
                  right: 20,
                  top: 27,
                  child: CircleAvatar(
                    radius: 27,
                    backgroundColor: Color(0xffffdfa6),
                    foregroundColor: Color(0xFF232D16),
                    child: Icon(Icons.person_rounded, size: 32),
                  ),
                ),
                Positioned(
                  left: 86,
                  top: 35,
                  child: Transform.rotate(
                    angle: -.12,
                    child: Container(
                      width: 73,
                      height: 80,
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Icon(
                        Icons.mail_outline_rounded,
                        size: 34,
                        color: colors.primary,
                      ),
                    ),
                  ),
                ),
                const Positioned(
                  right: 46,
                  bottom: 12,
                  child: Icon(Icons.auto_awesome, color: Color(0xFFC6D99B)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String? parseFamilyInviteToken(String value) {
  final uri = Uri.tryParse(value.trim());
  return uri == null ? null : FamilyInviteLinks.tokenFrom(uri);
}

Future<String?> checkExistingFamilyMembership() async {
  try {
    final finance = FamilyFinance.instance;
    if (finance.homes.isEmpty && finance.uid != null) {
      await finance.discover();
    }
    final uid = finance.uid;
    for (final h in finance.homes) {
      if (h['readOnly'] == true) continue;
      if (uid != null && h['id'] == uid) {
        return 'You already own a Family plan. End your current Family plan before joining another family.';
      }
      if (h['joined'] == true) {
        return "You're already in another family. Leave your current family first to join a new one.";
      }
    }
  } catch (_) {}
  return null;
}

Future<void> openFamilyInviteFromLink(BuildContext context) async {
  final existingMessage = await checkExistingFamilyMembership();
  if (!context.mounted) return;
  if (existingMessage != null) {
    await showDialog<void>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Already in a family'),
            content: Text(existingMessage),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Got it'),
              ),
            ],
          ),
    );
    return;
  }
  String value = '';
  final token = await showDialog<String>(
    context: context,
    builder: (ctx) {
      final form = GlobalKey<FormState>();
      return AlertDialog(
        title: const Text('Join with an invitation link'),
        content: Form(
          key: form,
          child: TextFormField(
            autofocus: true,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'Family invitation link',
            ),
            onChanged: (text) => value = text,
            validator:
                (_) =>
                    parseFamilyInviteToken(value) == null
                        ? 'Paste the full ExpenCircle invitation link'
                        : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate())
                Navigator.pop(ctx, parseFamilyInviteToken(value));
            },
            child: const Text('Continue'),
          ),
        ],
      );
    },
  );
  if (token != null && context.mounted) {
    await _openFamilyJoinScreen(context, token);
  }
}

Future<void> showPendingFamilyInvite(BuildContext context) async {
  final token = FamilyInviteLinks.pending.value;
  if (token == null ||
      !context.mounted ||
      Supabase.instance.client.auth.currentUser == null) {
    return;
  }
  final route = _openFamilyJoinScreen(context, token);
  await FamilyInviteLinks.clear(token);
  await route;
}

Future<void> _openFamilyJoinScreen(BuildContext context, String token) async {
  await Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => _FamilyJoinScreen(token: token)),
  );
  if (context.mounted) await FamilyFinance.instance.discover();
}

class _FamilyJoinScreen extends StatefulWidget {
  const _FamilyJoinScreen({required this.token});
  final String token;
  @override
  State<_FamilyJoinScreen> createState() => _FamilyJoinScreenState();
}

class _FamilyJoinScreenState extends State<_FamilyJoinScreen> {
  bool busy = false;
  String? message;
  bool complete = false;
  bool blockedByExistingFamily = false;

  @override
  void initState() {
    super.initState();
    unawaited(_checkExistingFamily());
  }

  Future<void> _checkExistingFamily() async {
    final existingMessage = await checkExistingFamilyMembership();
    if (existingMessage != null && mounted) {
      setState(() {
        blockedByExistingFamily = true;
        complete = true;
        message = existingMessage;
      });
    }
  }

  Future<void> request() async {
    setState(() => busy = true);
    try {
      final existingMessage = await checkExistingFamilyMembership();
      if (existingMessage != null) {
        if (mounted) {
          setState(() {
            blockedByExistingFamily = true;
            complete = true;
            message = existingMessage;
          });
        }
        return;
      }
      final status = await familyInviteAction('request', token: widget.token);
      if (status['state'] == 'member') await FamilyFinance.instance.discover();
      if (mounted) {
        setState(() {
          complete = true;
          message =
              status['state'] == 'member'
                  ? 'You already have this Family seat.'
                  : 'Request sent. The Family owner needs to approve your seat.';
        });
      }
    } on PostgrestException catch (error) {
      if (mounted) setState(() => message = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => message = 'Could not send the request. Try again.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Walkthrough('family.join', child: Scaffold(
    appBar: AppBar(title: TourTip(1, 'Joining a family', 'Review what is shared before requesting access. The family owner approves new members.', child: const Text('Join a Family'))),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(24),
          children: [
            const FamilyInvitationIllustration(),
            const SizedBox(height: 20),
            Text(
              blockedByExistingFamily ? 'Already in a family' : 'You’re invited',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              message ??
                  'Once approved, your synced income and expenses count toward family totals. Members can view your shared transactions by default. Hidden details stay private. You can change individual view access in Settings.',
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed:
                  busy
                      ? null
                      : complete
                      ? () => Navigator.pop(context)
                      : request,
              child: Text(
                blockedByExistingFamily
                    ? 'Got it'
                    : complete
                    ? 'Done'
                    : busy
                    ? 'Sending…'
                    : 'Request to join',
              ),
            ),
            if (kIsWeb)
              TextButton(
                onPressed:
                    () => launchUrl(
                      Uri.parse('https://www.expencircle.com/'),
                      mode: LaunchMode.externalApplication,
                    ),
                child: const Text('Get the app'),
              ),
          ],
        ),
      ),
    ),
  ));
}
