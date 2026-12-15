import 'package:supabase_flutter/supabase_flutter.dart';

enum CloudEligibility { allowed, paidPlanRequired, unavailable }

class PersonalCloudAccess {
  static String? _user;
  static DateTime? _checkedAt;
  static Future<CloudEligibility>? _result;

  static Future<bool> allowed({bool refresh = false}) async =>
      await eligibility(refresh: refresh) == CloudEligibility.allowed;

  static Future<CloudEligibility> eligibility({bool refresh = false}) async {
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid == null) return CloudEligibility.paidPlanRequired;
      final now = DateTime.now();
      if (refresh ||
          uid != _user ||
          _checkedAt == null ||
          now.difference(_checkedAt!) >= const Duration(minutes: 2)) {
        _user = uid;
        _checkedAt = now;
        _result = _check(client);
      }
      final result = await _result!;
      if (result == CloudEligibility.unavailable) {
        _checkedAt = null;
        _result = null;
      }
      return client.auth.currentUser?.id == uid
          ? result
          : CloudEligibility.paidPlanRequired;
    } catch (_) {
      return CloudEligibility.unavailable;
    }
  }

  static Future<CloudEligibility> _check(SupabaseClient client) async {
    try {
      return await client
                  .rpc('personal_cloud_available')
                  .timeout(const Duration(seconds: 8)) ==
              true
          ? CloudEligibility.allowed
          : CloudEligibility.paidPlanRequired;
    } catch (_) {
      return CloudEligibility.unavailable;
    }
  }
}
