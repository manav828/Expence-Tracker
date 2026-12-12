import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Triggers short tactile feedback for interactive UI controls such as charts.
class AppHaptics {
  static const MethodChannel _channel = MethodChannel('expencircle/haptics');

  /// Emits a brief physical vibration pulse on Android (using the hardware
  /// Vibrator so subtle `selectionClick` taps are not swallowed by system
  /// touch-feedback settings) and falls back to [HapticFeedback.mediumImpact].
  static Future<void> selectionPulse() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final vibrated = await _channel.invokeMethod<bool>(
          'vibrate',
          const <String, Object>{'durationMs': 30},
        );
        if (vibrated == true) return;
      } on PlatformException {
        // Fall back to Flutter's haptic feedback below.
      } on MissingPluginException {
        // Widget tests or unattached platform channels fall back cleanly.
      }
    }
    await HapticFeedback.mediumImpact();
  }
}
