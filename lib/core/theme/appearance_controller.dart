import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppearanceController extends ChangeNotifier {
  static final instance = AppearanceController();
  static const preferenceKey = 'app_appearance_v1';
  ThemeMode _mode = ThemeMode.system;
  Future<void> _writes = Future.value();
  ThemeMode get mode => _mode;
  String get label => switch (_mode) {
    ThemeMode.system => 'System',
    ThemeMode.light => 'Light',
    ThemeMode.dark => 'Dark',
  };

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.get(preferenceKey);
    final saved = value is String ? value : null;
    _mode = ThemeMode.values.firstWhere(
      (m) => m.name == saved,
      orElse: () => ThemeMode.system,
    );
    notifyListeners();
  }

  Future<void> setMode(ThemeMode value) {
    if (_mode != value) {
      _mode = value;
      notifyListeners();
    }
    _writes = _writes.catchError((_) {}).then((_) async {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setString(preferenceKey, value.name)) {
        throw StateError('Could not save appearance preference.');
      }
    });
    return _writes;
  }
}
