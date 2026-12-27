import 'package:expense_tracker/core/theme/app_theme.dart';
import 'package:expense_tracker/services/database_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final first in ['alice', null]) {
    test('preserve initial ledger for $first only across sign-out', () async {
      SharedPreferences.setMockInitialValues({});
      await DatabaseService.bindExistingLedger(first);
      final prefs = await SharedPreferences.getInstance();
      String file(String? uid) => DatabaseService.ledgerFile(
        uid,
        prefs.getString(DatabaseService.legacyOwnerKey),
      );
      expect(file(first), 'expenses.db');
      final saved = file('alice');
      await DatabaseService.instance.clearLocalDatabaseOnly();
      await DatabaseService.bindExistingLedger(null);
      expect(file(null), isNot(saved));
      await DatabaseService.bindExistingLedger('bob');
      expect(file('bob'), isNot(saved));
      await DatabaseService.bindExistingLedger('alice');
      expect(file('alice'), saved);
      expect(file(first), 'expenses.db');
    });
  }

  for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
    for (final range in [false, true]) {
      testWidgets('calendar ${theme.brightness}, range=$range', (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  return TextButton(
                    onPressed: () {
                      final now = DateTime.now();
                      if (range) {
                        showDateRangePicker(
                          context: context,
                          firstDate: DateTime(now.year),
                          lastDate: DateTime(now.year + 1),
                        );
                      } else {
                        showDatePicker(
                          context: context,
                          initialDate: now,
                          firstDate: DateTime(now.year),
                          lastDate: DateTime(now.year + 1),
                        );
                      }
                    },
                    child: const Text('Choose'),
                  );
                },
              ),
            ),
          ),
        );
        await tester.tap(find.text('Choose'));
        await tester.pumpAndSettle();
        final day = tester.element(find.text('12').first);
        final scheme = Theme.of(day).colorScheme;
        expect(scheme.brightness, theme.brightness);
        final text = DefaultTextStyle.of(day).style.color!;
        final bg =
            day.findAncestorWidgetOfExactType<Material>()?.color ??
            scheme.surface;
        expect(
          (text.computeLuminance() - bg.computeLuminance()).abs(),
          greaterThan(0.3),
        );
      });
    }
  }
}
