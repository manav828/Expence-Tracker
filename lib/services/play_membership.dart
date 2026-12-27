import 'package:expense_tracker/services/usage_metrics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PlayMembership {
  static bool get android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static const channel = MethodChannel('expencircle/play');

  static Future<Map<String, String>> catalog() async {
    if (!android) return {};
    try {
      return await channel
              .invokeMapMethod<String, String>('offers')
              .timeout(const Duration(seconds: 12)) ??
          {};
    } catch (_) {
      return {};
    }
  }

  static Future<bool> sync({String? product}) async {
    if (!android) return false;
    final client = Supabase.instance.client;
    final uid = client.auth.currentUser?.id;
    if (uid == null) return false;
    final tokens = <String>[];
    try {
      if (product == null) {
        tokens.addAll(
          await channel
                  .invokeListMethod<String>('restore')
                  .timeout(const Duration(seconds: 15)) ??
              [],
        );
      } else {
        final token = await channel.invokeMethod<String>('purchase', {
          'product': product,
          'user': uid,
        });
        if (token == null) return false;
        tokens.add(token);
      }
    } on PlatformException catch (e) {
      throw StateError(
        e.code == 'pending'
            ? 'Payment pending. Access begins after Play confirms payment.'
            : 'Google Play is unavailable. Check your purchases before retrying.',
      );
    }
    var restored = false;
    for (final token in tokens) {
      if (client.auth.currentUser?.id != uid) return false;
      try {
        final response = await client.functions.invoke(
          'play-membership',
          body: {'token': token},
        );
        if (response.data['active'] == true) restored = true;
      } catch (_) {
        if (product != null) {
          throw StateError(
            'Payment could not be verified. Use Restore purchases before trying again.',
          );
        }
      }
    }
    if (!restored && tokens.isNotEmpty) {
      throw StateError(
        'No verified purchase for this account. Check your ExpenCircle and Play accounts and try Restore purchases again.',
      );
    }
    if (restored && product != null) {
      UsageMetrics.record(UsageEvent.membershipActivated);
    }
    return restored;
  }

  static Future<void> recover() async {
    try {
      await sync();
    } catch (_) {
      // Opening the ledger must remain possible while offline.
    }
  }
}
