import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:permission_handler/permission_handler.dart';

/// Local-only, optional daily nudge. No expense amounts leave the device.
class DailyCheckInService extends ChangeNotifier {
  static final instance = DailyCheckInService();
  static const channel = MethodChannel('com.manav.expense/daily_check_in');
  static const preferencePrefix = 'evening_check_in_v1.';
  final openEntry = ValueNotifier<bool>(false);
  String? _account;
  bool _accountLoaded = false;
  bool _enabled = false;
  int _minutes = 19 * 60 + 30;
  Future<void> _operations = Future.value();
  bool get enabled => _enabled;
  int get minutes => _minutes;
  bool get supported =>
      !kIsWeb &&
      [
        TargetPlatform.android,
        TargetPlatform.iOS,
      ].contains(defaultTargetPlatform);

  Future<bool> requestPermission() async {
    if (!supported) return false;
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return await channel.invokeMethod<bool>('requestPermission') ?? false;
    }
    return (await Permission.notification.request()).isGranted;
  }

  Future<void> initialize() async {
    if (!supported) return;
    channel.setMethodCallHandler((call) async {
      if (call.method == 'openEntry') openEntry.value = true;
    });
    try {
      openEntry.value =
          await channel.invokeMethod<bool>('consumeLaunch') ?? false;
    } on MissingPluginException {
      /* Preview builds have no native bridge. */
    }
  }

  Future<void> _serialize(Future<void> Function() operation) {
    _operations = _operations.catchError((_) {}).then((_) => operation());
    return _operations;
  }

  Future<void> activateAccount(String? account) => _serialize(() async {
    if (_accountLoaded && _account == account) return;
    _accountLoaded = true;
    _account = account;
    _enabled = false;
    _minutes = 19 * 60 + 30;
    if (account != null) {
      final prefs = await SharedPreferences.getInstance();
      try {
        final value = jsonDecode(
          prefs.getString('$preferencePrefix$account') ?? '{}',
        );
        if (value is Map) {
          _enabled = value['enabled'] == true;
          final time = value['minutes'];
          if (time is int && time >= 0 && time < 1440) _minutes = time;
        }
      } catch (_) {
        /* A corrupt preference falls back to off at 7:30 PM. */
      }
    } else {
      openEntry.value = false;
    }
    try {
      await _apply();
    } on PlatformException catch (error) {
      debugPrint('Daily check-in restore: ${error.code}');
    } on MissingPluginException {
      /* Unit and browser previews. */
    }
    notifyListeners();
  });

  Future<void> update({required bool enabled, required int minutes}) {
    final expectedAccount = _account;
    return _serialize(() async {
      if (_account != expectedAccount) throw StateError('Account changed.');
      if (minutes < 0 || minutes >= 1440) {
        throw ArgumentError.value(minutes, 'minutes');
      }
      final account = _account;
      if (account == null) throw StateError('Open your account first.');
      if (!supported) {
        throw UnsupportedError('Daily notifications are available on phones.');
      }
      // Commit the preference only once the OS accepts the schedule.
      await channel.invokeMethod<void>('configure', {
        'enabled': enabled,
        'hour': minutes ~/ 60,
        'minute': minutes % 60,
      });
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setString(
        '$preferencePrefix$account',
        jsonEncode({'enabled': enabled, 'minutes': minutes}),
      )) {
        // Return native scheduling to the last saved state on a failed disk write.
        await _apply();
        throw StateError('Could not save the reminder.');
      }
      _enabled = enabled;
      _minutes = minutes;
      notifyListeners();
    });
  }

  Future<void> _apply() async {
    if (!supported) return;
    await channel.invokeMethod<void>('configure', {
      'enabled': _account != null && _enabled,
      'hour': _minutes ~/ 60,
      'minute': _minutes % 60,
    });
  }
}
