import 'package:expense_tracker/core/config/app_config.dart';
import 'package:expense_tracker/main.dart' as app;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Notification receipt upload fails closed without a configured store or image',
    () async {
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
      expect(
        calls,
        AppConfig.hasR2Configured ? ['image', 'complete'] : ['unconfigured'],
      );
    },
  );
}
