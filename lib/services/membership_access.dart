import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../screens/membership_screen.dart';
import '../core/theme/app_colors.dart';

/// The owner enables the web pilot after configuring and testing checkout.
class MembershipAccess {
  static bool _showing = false;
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
                    'Custom date range' =>
                      'Pick the exact dates you want to review.',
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
    final expiry =
        ends == null
            ? ''
            : ' Your access lasts through ${MaterialLocalizations.of(context).formatMediumDate(ends.toLocal())}.';
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final explore = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            icon: TweenAnimationBuilder<double>(
              tween: Tween(begin: reduceMotion ? 1 : .65, end: 1),
              duration:
                  reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 450),
              curve: Curves.easeOutBack,
              builder:
                  (_, scale, child) =>
                      Transform.scale(scale: scale, child: child),
              child: Icon(
                welcome
                    ? Icons.celebration_rounded
                    : Icons.card_giftcard_rounded,
                color: AppPalette.adapt(
                  context,
                  AppColors.primary,
                  AppColorRole.accent,
                ),
                size: 46,
              ),
            ),
            title: Text(
              welcome
                  ? 'Your free month is active'
                  : 'Your thank-you reward is ready',
            ),
            content: Text(
              welcome
                  ? 'Enjoy Personal for one month. No card required and no automatic charge.$expiry'
                  : 'Reveal a one-time offer for your next month of Personal.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(welcome ? 'Go to Home' : 'Later'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(welcome ? 'Explore Personal' : 'Reveal reward'),
              ),
            ],
          ),
    );
    if (explore == true && context.mounted) await open(context);
  }
}
