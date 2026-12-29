import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/constants/app_constants.dart';

class SplitInvite {
  final String name, code, creator;
  final String? inviter, groupId;
  const SplitInvite(
    this.name,
    this.code,
    this.creator,
    this.inviter, [
    this.groupId,
  ]);

  String get byline {
    final sender = inviter?.trim();
    if (sender != null && sender.isNotEmpty) return 'Invited by $sender';
    if (creator.trim().isNotEmpty) {
      return 'Created by $creator · Sender unavailable';
    }
    return 'Group invite · Sender unavailable';
  }

  static final pending = ValueNotifier<String?>(null);
  static final valid = RegExp(r'^[A-Z0-9]{8}$');

  static String? nativeCode(Uri uri) {
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (uri.scheme != 'https' ||
        uri.host != 'www.expencircle.com' ||
        segments.length != 2 ||
        segments.first != 'join') {
      return null;
    }
    final value = segments.last.toUpperCase();
    return valid.hasMatch(value) ? value : null;
  }

  static Future<void> remember(String code) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(AppConstants.keyPendingInviteCode, code);
    pending.value = code;
  }

  static Future<String> shareCode(String groupId, String original) async {
    try {
      final result = await Supabase.instance.client
          .rpc('split_share_code', params: {'p_group': groupId})
          .timeout(const Duration(seconds: 5));
      if (result is String && valid.hasMatch(result)) return result;
    } catch (_) {
      // Offline or pre-migration servers still support the group code.
    }
    return original;
  }

  static Future<SplitInvite?> preview(String code) async {
    final db = Supabase.instance.client;
    try {
      final row = await db.rpc(
        'split_invite_preview',
        params: {'p_code': code},
      );
      if (row == null) return null;
      return SplitInvite(
        row['name'],
        code,
        row['creator'],
        row['inviter'],
        row['id'],
      );
    } on PostgrestException catch (e) {
      if (e.code != 'PGRST202') rethrow;
      final rows = await db.rpc(
        'get_group_by_invite_code',
        params: {'p_code': code},
      );
      if (rows is! List || rows.isEmpty) return null;
      return SplitInvite(
        rows.first['name'],
        code,
        rows.first['created_by'],
        null,
        rows.first['id'],
      );
    }
  }
}
