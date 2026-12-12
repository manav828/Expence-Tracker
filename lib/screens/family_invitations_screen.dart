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
  late Future<Map<String, dynamic>> data = familyInviteAction('status');
  bool busy = false;
  bool _refreshing = false;
  Map<String, dynamic>? _shown;
  Timer? _refreshTimer;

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
    final request = familyInviteAction('status');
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
  Widget build(BuildContext context) => Scaffold(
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
                Card(
                  margin: EdgeInsets.zero,
                  elevation: 0,
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.group_add_outlined,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Invite your family',
                                style: Theme.of(context).textTheme.titleMedium,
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
                        const SizedBox(height: 4),
                        Text('$available of ${seats.length} seats available'),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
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
                            ),
                            if (link != null)
                              TextButton.icon(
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
                        if (link != null && expiry != null)
                          Text(
                            'Link expires ${MaterialLocalizations.of(context).formatMediumDate(expiry.toLocal())}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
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
                Text('Members', style: Theme.of(context).textTheme.titleMedium),
                for (final seat in seats.where(
                  (seat) =>
                      seat['assigned'] == true || seat['reserved'] == true,
                ))
                  ListTile(
                    leading: const Icon(Icons.person_outline),
                    title: Text(seat['name'] as String? ?? 'Available seat'),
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
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );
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

Future<void> openFamilyInviteFromLink(BuildContext context) async {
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

  Future<void> request() async {
    setState(() => busy = true);
    try {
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Join a Family')),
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
              'You’re invited',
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
                complete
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
  );
}
