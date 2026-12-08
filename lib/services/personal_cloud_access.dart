import 'package:supabase_flutter/supabase_flutter.dart';

class PersonalCloudAccess {
  static String? _user;
  static DateTime? _checkedAt;
  static Future<bool>? _result;

  static Future<bool> allowed({bool refresh = false}) async {
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid == null) return false;
      final now = DateTime.now();
      if (refresh ||
          uid != _user ||
          _checkedAt == null ||
          now.difference(_checkedAt!) >= const Duration(minutes: 2)) {
        _user = uid;
        _checkedAt = now;
        _result = _check(client);
      }
      final allowed = await _result!;
      return client.auth.currentUser?.id == uid && allowed;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _check(SupabaseClient client) async {
    try {
      return await client.rpc('personal_cloud_available') == true;
    } catch (_) {
      return false;
    }
  }
}
