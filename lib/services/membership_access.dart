import '../widgets/membership_welcome_dialog.dart';
import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../screens/membership_screen.dart';
import '../core/theme/app_colors.dart';

enum ProfilePlan {
  free('Free'),
  personal('Personal'),
  trial('Personal · Free trial'),
  family('Family');

  const ProfilePlan(this.label);
  final String label;
}

/// The owner enables the web pilot after configuring and testing checkout.
class MembershipAccess {
  static bool _showing = false;

  static Future<ProfilePlan?> profilePlan() async {
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentUser == null) return null;
      try {
        final periods = await client.rpc('membership_access_period') as Map?;
        final current = periods?['current'] as Map?;
        return switch (current?['kind']) {
          'family' => ProfilePlan.family,
          'personal' when current?['source'] == 'trial' => ProfilePlan.trial,
          'personal' => ProfilePlan.personal,
          _ => periods == null ? null : ProfilePlan.free,
        };
      } on PostgrestException catch (error) {
        if (error.code != 'PGRST202') rethrow;
      }

      final status = await client.rpc(
        'membership_launch',
        params: {'action': 'status'},
      );
      if (status['plan'] == 'Free') return ProfilePlan.free;
      if (status['plan'] != 'Plus') return null;
      final households =
          await client.rpc('family_finance', params: {'action': 'discover'})
              as List;
      return households.any((home) => home['readOnly'] != true)
          ? ProfilePlan.family
          : ProfilePlan.personal;
    } catch (_) {
      return null;
    }
  }

  static Future<bool> allowPlus(BuildContext context, String feature) async {
    if (!kIsWeb) return true;
    late final String? userId;
    late final bool showOffer;
    try {
      final client = Supabase.instance.client;
      userId = client.auth.currentUser?.id;
      final status = await client.rpc(
        'membership_launch',
        params: {'action': 'status'},
      );
      final expiry = DateTime.tryParse(status['rewardUntil']?.toString() ?? '');
      showOffer =
          status['firstMonthOffer'] == true ||
          status['rewardAvailable'] == true ||
          (expiry?.isAfter(DateTime.now()) ?? false);
      if (status['enabled'] != true || status['plan'] == 'Plus') return true;
    } catch (_) {
      return true;
    }
    if (!context.mounted || _showing) return false;
    _showing = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!context.mounted) return false;
      final key = 'membership.preview.$userId';
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - (prefs.getInt(key) ?? 0) <
          const Duration(days: 7).inMilliseconds) {
        final messenger = ScaffoldMessenger.of(context);
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            content: Text('$feature is included with Personal.'),
            action: SnackBarAction(
              label: 'View plans',
              onPressed: () => open(context),
            ),
          ),
        );
        return false;
      }
      await prefs.setInt(key, now);
      if (!context.mounted) return false;
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        useSafeArea: true,
        isScrollControlled: true,
        constraints: const BoxConstraints(maxWidth: 480),
        builder:
            (sheet) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Chip(
                      avatar: Icon(
                        Icons.auto_awesome,
                        size: 16,
                        color: AppPalette.adapt(
                          context,
                          AppColors.primary,
                          AppColorRole.accent,
                        ),
                      ),
                      label: Text('ExpenCircle Personal'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    feature,
                    style: Theme.of(sheet).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(switch (feature) {
                    'Spending calendar' =>
                      'See what you spent on each day of the month.',
                    'Group photo boost' =>
                      'Add 5 GB to this group for 48 hours with an included boost.',
                    _ =>
                      'Track more than three recurring bills and keep their due dates together.',
                  }),
                  if (showOffer)
                    Container(
                      margin: const EdgeInsets.only(top: 16),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppPalette.adapt(
                          context,
                          const Color(0xffe6f6ec),
                          AppColorRole.subtle,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        'First purchase offer · 10% off one month of Personal',
                        style: TextStyle(
                          color: AppPalette.adapt(
                            context,
                            Color(0xff184d39),
                            AppColorRole.accent,
                          ),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: () {
                      Navigator.pop(sheet);
                      open(context);
                    },
                    child: const Text('View plans and offers'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(sheet),
                    child: const Text('Continue on Free'),
                  ),
                ],
              ),
            ),
      );
    } finally {
      _showing = false;
    }
    return false;
  }

  static Future<void> open(BuildContext context) async {
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => const MembershipScreen()));
  }

  static Future<void> showLaunchMessage(BuildContext context) async {
    if (!kIsWeb) return;
    late final Map<String, dynamic> status;
    late final bool welcome;
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentUser == null) return;
      status = await client.rpc(
        'membership_launch',
        params: {'action': 'start'},
      );
      if (!context.mounted || ModalRoute.of(context)?.isCurrent != true) return;
      welcome = status['showWelcome'] == true;
      if (!welcome && status['showRewardPrompt'] != true) return;
      final claim = await client.rpc(
        'membership_launch',
        params: {'action': welcome ? 'welcome' : 'prompt'},
      );
      if (claim['claimed'] != true) return;
    } catch (_) {
      return;
    }
    if (!context.mounted) return;

    final ends = DateTime.tryParse(status['trialEnds']?.toString() ?? '');
    final accessThrough =
        ends == null
            ? null
            : MaterialLocalizations.of(
              context,
            ).formatMediumDate(ends.toLocal());
    final explore = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) =>
              welcome
                  ? MembershipWelcomeDialog(accessThrough: accessThrough)
                  : AlertDialog(
                    icon: Icon(
                      Icons.card_giftcard_rounded,
                      color: Theme.of(dialogContext).colorScheme.primary,
                      size: 46,
                    ),
                    title: const Text('Your thank-you reward is ready'),
                    content: const Text(
                      'Reveal a one-time offer for your next month of Personal.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
                        child: const Text('Later'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(dialogContext, true),
                        child: const Text('Reveal reward'),
                      ),
                    ],
                  ),
    );
    if (explore == true && context.mounted) await open(context);
  }
}
