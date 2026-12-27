import 'package:expense_tracker/widgets/walkthrough.dart';
import 'package:expense_tracker/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/providers/budget_provider.dart';
import 'package:expense_tracker/providers/reminder_provider.dart';
import 'package:expense_tracker/screens/plan_screen.dart';
import 'package:expense_tracker/screens/settings_screen.dart';
import 'package:expense_tracker/screens/analytics_screen.dart';
import 'package:expense_tracker/services/auth_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TourHistory.enabled = true;
  });
  tearDown(() => TourHistory.enabled = false);

  Future<void> waitForGuide(WidgetTester t) async {
    await t.pump(const Duration(milliseconds: 450));
    await t.pumpAndSettle();
  }

  testWidgets('disabled tours leave pages usable and hide replay', (t) async {
    TourHistory.enabled = false;
    await AuthService.instance.setGuestMode(true);
    await t.pumpWidget(ChangeNotifierProvider(
      create: (_) => ExpenseProvider(autoFetch: false)..setExpensesForTesting([]),
      child: const MaterialApp(home: SettingsScreen()),
    ));
    await waitForGuide(t);
    expect(find.byKey(const ValueKey('replay-walkthroughs')), findsNothing);
    expect(find.byTooltip('Close walkthrough'), findsNothing);
    expect((await SharedPreferences.getInstance()).getBool('walkthrough.guest.settings'),isNull);
  });

  testWidgets('Plan only shows visible guides including individual bill tabs', (
    t,
  ) async {
    await AuthService.instance.setGuestMode(true);
    await t.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(
            create:
                (_) =>
                    BudgetProvider(autoFetch: false)..setBudgetsForTesting([]),
          ),
          ChangeNotifierProvider(
            create:
                (_) =>
                    ExpenseProvider(autoFetch: false)
                      ..setExpensesForTesting([]),
          ),
          ChangeNotifierProvider(
            create: (_) => ReminderProvider(autoFetch: false),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: PlanScreen())),
      ),
    );
    await waitForGuide(t);
    expect(find.text('Plan your month'), findsOneWidget);
    await t.tap(find.text('Skip tour'));
    await t.pumpAndSettle();
    for (final step in [
      ('Bills & Reminders', 'Upcoming bills'),
      ('Completed (0)', 'Paid bills'),
      ('Paused (0)', 'Paused bills'),
    ]) {
      await t.tap(find.text(step.$1));
      await t.pump();
      await waitForGuide(t);
      expect(find.text(step.$2), findsOneWidget);
      await t.tap(find.byTooltip('Close walkthrough'));
      await t.pumpAndSettle();
    }
    await t.tap(find.text('Upcoming (0)'));
    await t.pump();
    await waitForGuide(t);
    expect(find.text('Upcoming bills'), findsNothing);
  });

  testWidgets(
    'Settings replay returns to the current page and keeps other accounts intact',
    (t) async {
      SharedPreferences.setMockInitialValues({
        'walkthrough.guest.settings': true,
        'walkthrough.guest.analytics.chart': true,
        'walkthrough.alice.home': true,
      });
      await AuthService.instance.setGuestMode(true);
      final nav = GlobalKey<NavigatorState>();
      await t.pumpWidget(
        ChangeNotifierProvider(
          create:
              (_) =>
                  ExpenseProvider(autoFetch: false)..setExpensesForTesting([]),
          child: MaterialApp(navigatorKey: nav, home: const AnalyticsScreen()),
        ),
      );
      await waitForGuide(t);
      expect(find.text('Choose a period'), findsNothing);
      nav.currentState!.push(
        MaterialPageRoute(builder: (_) => const SettingsScreen()),
      );
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('replay-walkthroughs')));
      await t.pumpAndSettle();
      await t.tap(find.text('Replay'));
      await t.pumpAndSettle();
      await waitForGuide(t);
      expect(find.text('Choose a period'), findsOneWidget);
      expect(
        (await SharedPreferences.getInstance()).getBool(
          'walkthrough.alice.home',
        ),
        isTrue,
      );
    },
  );

  Widget page(String account, String name, {bool active = true}) => TourGate(
    enabled: active,
    child: Walkthrough(
      name,
      owner: account,
      child: Scaffold(
        body: SingleChildScrollView(
          child: Column(
            children: [
              const TourTip(
                0,
                'Unavailable',
                'Hidden',
                child: SizedBox.shrink(),
              ),
              TourTip(
                1,
                'First $name',
                'Try the first feature.',
                child: const SizedBox(width: 160, height: 80),
              ),
              const SizedBox(height: 960),
              TourTip(
                2,
                'Last $name',
                'Try the next feature.',
                child: const SizedBox(width: 160, height: 64),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  testWidgets('Add Spend remembers earlier income or expense guides and supports replay', (t) async {
    for (final type in ['expense', 'income']) {
      SharedPreferences.setMockInitialValues({'walkthrough.alice.entries.$type': true});
      await t.pumpWidget(MaterialApp(home: page('alice', 'entries.add')));
      await waitForGuide(t);
      expect(find.text('First entries.add'), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('walkthrough.alice.entries.add'), isTrue);
      await t.pumpWidget(const SizedBox());
      await TourHistory.resetFor('alice');
      await t.pumpWidget(MaterialApp(home: page('alice', 'entries.add')));
      await waitForGuide(t);
      expect(find.text('First entries.add'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets(
    'skips absent features, scrolls both ways and remembers completion',
    (t) async {
      t.view.physicalSize = const Size(360, 720);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(home: page('alice', 'home')));
      await waitForGuide(t);
      expect(find.text('1 of 2'), findsOneWidget);
      await t.tap(find.text('Next →'));
      await t.pumpAndSettle();
      expect(find.text('Last home'), findsOneWidget);
      await t.tap(find.byTooltip('Previous'));
      await t.pumpAndSettle();
      expect(find.text('First home'), findsOneWidget);
      await t.tap(find.text('Next →'));
      await t.pumpAndSettle();
      await t.tap(find.text('Done'));
      await t.pumpAndSettle();
      await waitForGuide(t);
      expect(find.text('Last home'), findsNothing);
      expect(
        (await SharedPreferences.getInstance()).getBool(
          'walkthrough.alice.home',
        ),
        isTrue,
      );
    },
  );

  testWidgets(
    'a skipped page is independent of other tabs, accounts and replay',
    (t) async {
      Future<void> open(String owner, String tab, bool show) async {
        await t.pumpWidget(
          MaterialApp(theme: AppTheme.darkTheme, home: page(owner, tab)),
        );
        await waitForGuide(t);
        expect(find.text('First $tab'), show ? findsOneWidget : findsNothing);
        if (show) {
          await t.tap(find.text('Skip tour'));
          await t.pumpAndSettle();
        }
      }

      await open('alice', 'ledger', true);
      await open('alice', 'calendar', true);
      await open('alice', 'ledger', false);
      await open('bob', 'ledger', true);
      await TourHistory.resetFor('alice');
      await open('alice', 'ledger', true);
      await open('bob', 'ledger', false);
    },
  );

  testWidgets('only the selected IndexedStack page can present its guide', (
    t,
  ) async {
    Future<void> select(int i) async {
      await t.pumpWidget(
        MaterialApp(
          home: IndexedStack(
            index: i,
            children: [
              page('alice', 'budgets', active: i == 0),
              page('alice', 'bills', active: i == 1),
            ],
          ),
        ),
      );
      await waitForGuide(t);
    }

    await select(0);
    expect(find.text('First budgets'), findsOneWidget);
    expect(
      (await SharedPreferences.getInstance()).containsKey(
        'walkthrough.alice.bills',
      ),
      isFalse,
    );
    await t.tap(find.byTooltip('Close walkthrough'));
    await t.pumpAndSettle();
    await select(1);
    expect(find.text('First bills'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await select(0);
    expect(find.text('First budgets'), findsNothing);
  });
}
