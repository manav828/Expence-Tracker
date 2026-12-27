import 'package:expense_tracker/core/theme/app_theme.dart';
import 'package:expense_tracker/models/split_models.dart';
import 'package:expense_tracker/providers/split_provider.dart';
import 'package:expense_tracker/screens/split/split_screen.dart';
import 'package:expense_tracker/services/auth_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Groups extends SplitProvider {
  _Groups() : super(autoFetch: false);
  @override
  Future<void> loadGroups({bool isBackgroundRefresh = false}) async {}
  @override
  final groups = List.generate(
    6,
    (i) => SplitGroup(
      id: '$i',
      name: 'Trip $i',
      createdBy: 'Demo',
      inviteCode: '12345678',
      createdAt: DateTime.now().subtract(Duration(days: i)),
    ),
  );
}

void main() {
  for (final (width, scale) in [(384.0, 1.0), (320.0, 2.0)]) {
    testWidgets('group actions scroll above search at $width and $scale', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      await AuthService.instance.initUserCache();
      await tester.runAsync(() async {
        final fonts = FontLoader('Inter');
        for (final name in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
          fonts.addFont(rootBundle.load('assets/fonts/Inter-$name.ttf'));
        }
        await fonts.load();
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 660);
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        ChangeNotifierProvider<SplitProvider>(
          create: (_) => _Groups(),
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const SplitScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final create = find.ancestor(
        of: find.text('Create Group'),
        matching: find.byWidgetPredicate((w) => w is ElevatedButton),
      );
      final join = find.ancestor(
        of: find.text('Join Group'),
        matching: find.byWidgetPredicate((w) => w is ElevatedButton),
      );
      final search = find.byType(TextField);
      expect(tester.getRect(create).right, lessThan(tester.getRect(join).left));
      expect(tester.getRect(create).top, tester.getRect(join).top);
      expect(
        tester.getRect(create).bottom,
        lessThan(tester.getRect(search).top),
      );
      expect(find.byType(FloatingActionButton), findsNothing);
      await tester.fling(
        find.byType(ListView).first,
        const Offset(0, -1400),
        3500,
      );
      await tester.pumpAndSettle();
      expect(find.text('Trip 5').hitTestable(), findsOneWidget);
      expect(create.hitTestable(), findsNothing);
      expect(join.hitTestable(), findsNothing);
    });
  }
}
