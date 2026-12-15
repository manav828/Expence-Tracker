import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth_service.dart';

typedef FamilyMap = Map<String, dynamic>;

/// Manages Family Finance household discovery, active selection, and RPC calls.
/// Personal transactions stay solely in `user_expenses` without duplicate writes.
class FamilyFinance extends ChangeNotifier {
  FamilyFinance._();
  static final instance = FamilyFinance._();
  static const enabled = bool.fromEnvironment(
    'ENABLE_FAMILY_FINANCE',
    defaultValue: true,
  );

  String? _identity;
  List<FamilyMap> _homes = [];
  String? selected;
  String? get uid => AuthService.instance.currentUser?.id;
  List<FamilyMap> get homes => uid == _identity ? _homes : [];
  FamilyMap? get home => homes.where((e) => e['id'] == selected).firstOrNull;
  bool get joined => home?['joined'] == true;
  bool get contributing => joined && home?['readOnly'] != true;
  bool get requiresCloud => homes.any((home) => home['readOnly'] != true);

  Future<dynamic> rpc(
    String action, {
    FamilyMap p = const {},
    String? household,
  }) => Supabase.instance.client
      .rpc(
        'family_finance',
        params: {'action': action, 'h': household ?? selected, 'p': p},
      )
      .timeout(const Duration(seconds: 15));

  Future<void> discover() async {
    if (!enabled) return;
    final user = uid;
    if (user != _identity) {
      _homes = [];
      selected = null;
      _identity = user;
    }
    if (user == null) {
      await (await SharedPreferences.getInstance()).remove('quickEditFamily');
      notifyListeners();
      return;
    }
    try {
      final rows = List<FamilyMap>.from(await rpc('discover'));
      if (uid != user) return;
      _homes = rows;
      if (!rows.any((e) => e['id'] == selected)) {
        selected =
            rows.where((e) => e['joined'] == true).firstOrNull?['id'] ??
            rows.firstOrNull?['id'];
      }
      final prefs = await SharedPreferences.getInstance();
      final active = home;
      if (active != null && joined && active['readOnly'] != true) {
        await prefs.setString('family.participation.$user', jsonEncode(active));
      } else {
        await prefs.remove('family.participation.$user');
      }
      await prefs.setBool('quickEditFamily', requiresCloud);
      notifyListeners();
    } catch (error) {
      if (uid != user) return;
      final prefs = await SharedPreferences.getInstance();
      if (uid != user) return;
      // Only recover the user's own sharing controls offline. Financial reports
      // still require a successful permission-checked read.
      final cached = prefs.getString('family.participation.$user');
      if (cached != null &&
          error is! PostgrestException &&
          error is! AuthException) {
        final saved = FamilyMap.from(jsonDecode(cached));
        _homes = [saved];
        await prefs.setBool('quickEditFamily', requiresCloud);
        selected = saved['id'];
      } else {
        _homes = [];
        selected = null;
        if (error is AuthException) {
          await prefs.remove('family.participation.$user');
          await prefs.remove('quickEditFamily');
        }
      }
      notifyListeners();
    }
  }

  Future<void> selectHome(String? id) async {
    selected = id;
    final user = uid;
    if (user == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (joined && home?['readOnly'] != true) {
      await prefs.setString('family.participation.$user', jsonEncode(home));
    } else {
      await prefs.remove('family.participation.$user');
    }
    notifyListeners();
  }

  static String date(DateTime d) => d.toIso8601String().substring(0, 10);
}
