import 'package:expense_tracker/main.dart' as app;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Notification receipt upload completes without a URL when no image is provided',
    () async {
      SharedPreferences.setMockInitialValues({});
      const channel = MethodChannel('expencircle/receipt');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        expect(call.arguments, isNull);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      await app.uploadNotificationReceipt();
      addTearDown(() => Supabase.instance.dispose());
      expect(calls, ['image', 'complete']);
    },
  );
}
