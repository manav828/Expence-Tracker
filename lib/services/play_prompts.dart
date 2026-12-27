import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/theme/app_palette.dart';

/// Google Play controls availability. The console only supplies copy and a
/// preferred flow for an exact target version, never a download URL.
class PlayPrompts {
  static const _channel = MethodChannel('expencircle/play_prompts');
  static bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static bool _prompted = false;
  static bool _current = false;
  static bool _checking = false;
  static bool _restartVisible = false;
  static int _saves = 0;
  static int get saves => _saves;

  // A successful manual save, without any transaction data.
  static void saved() {
    if (!_android) return;
    _saves++;
  }

  static bool _ready(BuildContext context) =>
      context.mounted &&
      ModalRoute.of(context)?.isCurrent == true &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  static void attach(BuildContext context) {
    if (!_android) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'downloaded' && context.mounted) _restart(context);
    });
  }

  static void detach() {
    if (_android) _channel.setMethodCallHandler(null);
  }

  static void _restart(BuildContext context) {
    if (_restartVisible || !_ready(context)) return;
    _prompted = true;
    _restartVisible = true;
    ScaffoldMessenger.of(context)
        .showSnackBar(
          SnackBar(
            content: const Text('Update downloaded. Restart to finish.'),
            duration: const Duration(seconds: 12),
            action: SnackBarAction(
              label: 'Restart',
              onPressed: () async {
                try {
                  await _channel.invokeMethod<bool>('complete');
                } on PlatformException {
                  // Play keeps the downloaded update for the next resume.
                }
              },
            ),
          ),
        )
        .closed
        .whenComplete(() => _restartVisible = false);
  }

  static Future<void> check(
    BuildContext context, {
    bool resumeOnly = false,
  }) async {
    if (!_android || _checking || !_ready(context)) return;
    _checking = true;
    _current = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now().millisecondsSinceEpoch;
      if (!prefs.containsKey('play.firstOpen')) {
        await prefs.setInt('play.firstOpen', now);
      }
      final info = await _channel
          .invokeMapMethod<String, dynamic>('check')
          .timeout(const Duration(seconds: 6));
      if (info == null || !context.mounted || !_ready(context)) return;
      final state = info['state'];
      _current = state == 'current';
      if (state == 'downloaded') {
        _restart(context);
        return;
      }
      final code = info['code'] as int?;
      if (code == null || code < 1) return;
      if (state == 'resume') {
        _prompted = true;
        await _channel.invokeMethod('start', {'code': code, 'immediate': true});
        return;
      }
      if (state != 'available' || resumeOnly || _prompted) return;
      final last = prefs.getInt('play.promptAt') ?? 0;
      if (prefs.getInt('play.promptCode') == code &&
          now - last < const Duration(days: 1).inMilliseconds) {
        return;
      }
      Map<String, dynamic>? copy;
      try {
        final raw = await Supabase.instance.client
            .rpc('play_update_message', params: {'p_code': code})
            .timeout(const Duration(seconds: 3));
        if (raw is Map && raw['active'] == false) return;
        if (raw is Map &&
            raw['active'] == true &&
            raw['version_code'] == code) {
          copy = Map<String, dynamic>.from(raw);
        }
      } catch (_) {
        // A missing migration or network failure should not block Play updates.
      }
      final immediate =
          copy?['mode'] == 'immediate' && info['immediate'] == true;
      if (!immediate && info['flexible'] != true) return;
      if (!context.mounted || !_ready(context) || _prompted) return;
      _prompted = true;
      final result = showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: AppPalette.of(context).surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        builder: (context) => _UpdateSheet(copy: copy, immediate: immediate),
      );
      await prefs.setInt('play.promptCode', code);
      await prefs.setInt('play.promptAt', now);
      if (await result != true || !context.mounted || !_ready(context)) return;
      final started = await _channel.invokeMethod<bool>('start', {
        'code': code,
        'immediate': immediate,
      });
      if (started != true && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not start the update. Try Google Play.'),
          ),
        );
      }
    } catch (_) {
      // No Play Store, unavailable account or offline. Never block app use.
    } finally {
      _checking = false;
    }
  }

  static Future<void> afterSave(BuildContext context, int before) async {
    if (!_android || _saves <= before) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final count = (prefs.getInt('play.manualSaves') ?? 0) + _saves - before;
      await prefs.setInt('play.manualSaves', count.clamp(0, 10));
      final now = DateTime.now().millisecondsSinceEpoch;
      if (count < 10 ||
          now - (prefs.getInt('play.firstOpen') ?? now) <
              const Duration(days: 7).inMilliseconds ||
          now - (prefs.getInt('play.reviewAt') ?? 0) <
              const Duration(days: 90).inMilliseconds) {
        return;
      }
      await Future<void>.delayed(const Duration(seconds: 5));
      if (!context.mounted ||
          !_ready(context) ||
          _checking ||
          !_current ||
          _prompted) {
        return;
      }
      _prompted = true;
      await prefs.setInt('play.reviewAt', now);
      await prefs.setInt('play.manualSaves', 0);
      if (context.mounted && _ready(context)) {
        await _channel.invokeMethod('review');
      }
    } catch (_) {
      // Reviews are optional and quota-limited by Play.
    }
  }
}

class _UpdateSheet extends StatelessWidget {
  const _UpdateSheet({required this.copy, required this.immediate});
  final Map<String, dynamic>? copy;
  final bool immediate;
  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: palette.border,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            if (copy?['illustration'] != 'none')
              Image.asset(
                'assets/illustrations/update-rocket.png',
                height: 136,
                cacheWidth: 612,
              ),
            const SizedBox(height: 12),
            Text(
              copy?['title'] ?? 'Update available',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              copy?['message'] ?? 'A new version of ExpenCircle is ready.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                height: 1.45,
                color: palette.textSecondary,
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () => Navigator.pop(context, true),
                child: Text(immediate ? 'Update in Google Play' : 'Update now'),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Maybe later'),
            ),
          ],
        ),
      ),
    );
  }
}
