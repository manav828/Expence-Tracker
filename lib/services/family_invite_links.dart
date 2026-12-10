import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';

class FamilyInviteLinks {
  static const _key = 'pending_family_invite';
  static const host = 'expencircle.doneone.in';
  static const _path = 'family-invite';
  static final _uuid = RegExp(
    r'^[0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$',
  );

  static final pending = ValueNotifier<String?>(null);

  static Uri shareUri(String token) =>
      Uri(scheme: 'https', host: host, pathSegments: [_path, token]);

  static String? tokenFrom(Uri uri) {
    try {
      final segments = uri.pathSegments;
      final token =
          segments.length == 2 && segments.first == _path
              ? segments.last
              : uri.queryParameters['familyInvite'];
      return token != null && _uuid.hasMatch(token)
          ? token.toLowerCase()
          : null;
    } on FormatException {
      return null;
    }
  }

  static Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    pending.value = prefs.getString(_key);
  }

  static Future<void> remember(Uri uri) async {
    final token = tokenFrom(uri);
    if (token == null || pending.value == token) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, token);
    await prefs.setBool(AppConstants.keyOnboardingCompleted, true);
    pending.value = token;
  }

  static Future<void> clear(String token) async {
    if (pending.value != token) return;
    final prefs = await SharedPreferences.getInstance();
    if (pending.value != token) return;
    await prefs.remove(_key);
    if (pending.value == token) pending.value = null;
  }

  static bool isAndroidAppLink(Uri uri) =>
      uri.host == host &&
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.pathSegments.firstOrNull == _path;
}
