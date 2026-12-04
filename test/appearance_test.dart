import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:expense_tracker/core/theme/app_theme.dart';
import 'package:expense_tracker/core/theme/appearance_controller.dart';
import 'package:expense_tracker/widgets/appearance_picker.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test(
    'new installations follow the device; corrupt preferences fall back',
    () async {
      final controller = AppearanceController();
      await controller.load();
      expect(controller.mode, ThemeMode.system);
      for (final invalid in ['unknown', 7]) {
        SharedPreferences.setMockInitialValues({
          AppearanceController.preferenceKey: invalid,
        });
        await controller.load();
        expect(controller.mode, ThemeMode.system);
      }
      controller.dispose();
    },
  );

  test(
    'rapid selections persist the last choice across controller reloads',
    () async {
      final controller = AppearanceController();
      final writes = [
        controller.setMode(ThemeMode.dark),
        controller.setMode(ThemeMode.light),
        controller.setMode(ThemeMode.system),
        controller.setMode(ThemeMode.dark),
      ];
      await Future.wait(writes);
      final reopened = AppearanceController();
      await reopened.load();
      expect(reopened.mode, ThemeMode.dark);
      expect(reopened.label, 'Dark');
      controller.dispose();
      reopened.dispose();
    },
  );

  test(
    'dark labels have readable contrast on base, cards and elevated panels',
    () {
      const p = AppPalette.dark;
      double contrast(Color a, Color b) {
        final luminance = [a.computeLuminance(), b.computeLuminance()]..sort();
        return (luminance.last + .05) / (luminance.first + .05);
      }

      for (final surface in [
        p.background,
        p.surface,
        p.elevated,
        p.accentFill,
      ]) {
        expect(contrast(p.textPrimary, surface), greaterThanOrEqualTo(7));
        for (final foreground in [
          p.textSecondary,
          p.textMuted,
          p.accent,
          p.danger,
        ]) {
          expect(contrast(foreground, surface), greaterThanOrEqualTo(4.5));
        }
      }
    },
  );

  testWidgets('appearance follows OS, respects overrides and preserves forms', (
    tester,
  ) async {
    final controller = AppearanceController.instance;
    await controller.load();
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    late BuildContext sample;
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ListenableBuilder(
        listenable: controller,
        builder:
            (_, __) => MaterialApp(
              navigatorKey: navigator,
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              themeMode: controller.mode,
              home: Builder(
                builder: (context) {
                  sample = context;
                  return const Scaffold(body: AppearancePicker());
                },
              ),
            ),
      ),
    );
    await tester.pumpAndSettle();
    expect(AppPalette.of(sample).isDark, isTrue);
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(AppPalette.of(sample).isDark, isFalse);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(AppPalette.of(sample).isDark, isTrue);
    await tester.tap(find.text('System'));
    await tester.pumpAndSettle();
    expect(AppPalette.of(sample).isDark, isFalse);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(AppPalette.of(sample).isDark, isTrue);
    navigator.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: TextField()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Groceries 3000');
    controller.setMode(ThemeMode.light);
    await tester.pumpAndSettle();
    expect(find.text('Groceries 3000'), findsOneWidget);
    expect(navigator.currentState!.canPop(), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'appearance choices remain reachable on small screens with large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Builder(
            builder:
                (context) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: const TextScaler.linear(2.4)),
                  child: const Scaffold(body: AppearancePicker()),
                ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(find.text('Dark').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
