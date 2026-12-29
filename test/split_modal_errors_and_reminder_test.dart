import 'package:expense_tracker/core/theme/app_theme.dart';
import 'package:expense_tracker/models/split_models.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/providers/split_provider.dart';
import 'package:expense_tracker/screens/split/add_split_expense_sheet.dart';
import 'package:expense_tracker/screens/split/settle_up_screen.dart';
import 'package:expense_tracker/screens/split/widgets/split_modal_error_banner.dart';
import 'package:expense_tracker/services/split_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestSplitProvider extends SplitProvider {
  _TestSplitProvider() : super(autoFetch: false);

  @override
  Future<void> loadGroups({bool isBackgroundRefresh = false}) async {}

  @override
  List<SplitExpenseGroup> getExpenseGroupsForGroup(String groupId) => const [];

  @override
  List<SplitSettlementGroup> getSettlementGroupsForGroup(String groupId) =>
      const [];
}

class _TestExpenseProvider extends ExpenseProvider {
  _TestExpenseProvider() : super(autoFetch: false);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final members = [
    SplitMember(
      id: 'm1',
      groupId: 'g1',
      name: 'Manav',
      userId: 'user-manav',
      joinedAt: DateTime(2026, 12, 1),
    ),
    SplitMember(
      id: 'm2',
      groupId: 'g1',
      name: 'Krupali',
      userId: 'user-krupali',
      joinedAt: DateTime(2026, 12, 1),
    ),
  ];

  testWidgets(
    'AddSplitExpenseSheet shows validation errors inside the open modal sheet',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 920);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SplitProvider>(
              create: (_) => _TestSplitProvider(),
            ),
            ChangeNotifierProvider<ExpenseProvider>(
              create: (_) => _TestExpenseProvider(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: Builder(
                builder:
                    (ctx) => Center(
                      child: ElevatedButton(
                        onPressed: () {
                          showModalBottomSheet(
                            context: ctx,
                            isScrollControlled: true,
                            builder:
                                (_) => AddSplitExpenseSheet(
                                  groupId: 'g1',
                                  members: members,
                                  currentMemberId: 'm1',
                                  currentMemberName: 'Manav',
                                ),
                          );
                        },
                        child: const Text('Open Add Sheet'),
                      ),
                    ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Add Sheet'));
      await tester.pumpAndSettle();
      expect(find.byType(AddSplitExpenseSheet), findsOneWidget);

      final addButton = find.widgetWithText(ElevatedButton, 'Add Expense');
      await tester.ensureVisible(addButton);
      await tester.tap(addButton);
      await tester.pumpAndSettle();

      // Error must appear inline inside the open modal sheet, not hidden in a SnackBar.
      expect(find.byType(AddSplitExpenseSheet), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SplitModalErrorBanner),
          matching: find.text('Enter a title'),
        ),
        findsOneWidget,
      );
      expect(find.byType(SnackBar), findsNothing);

      // Now provide title, leave invalid amount, and verify updated inline error.
      await tester.enterText(find.byType(TextField).first, 'Dinner');
      await tester.ensureVisible(addButton);
      await tester.tap(addButton);
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(SplitModalErrorBanner),
          matching: find.text('Enter a valid amount'),
        ),
        findsOneWidget,
      );
      expect(find.byType(SnackBar), findsNothing);
    },
  );

  testWidgets(
    'SettleUpScreen shows validation errors inside the open modal sheet',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 920);
      addTearDown(tester.view.reset);

      final debt = Debt(
        fromMemberId: 'm2',
        toMemberId: 'm1',
        amount: 40.0,
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SplitProvider>(
              create: (_) => _TestSplitProvider(),
            ),
            ChangeNotifierProvider<ExpenseProvider>(
              create: (_) => _TestExpenseProvider(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: Builder(
                builder:
                    (ctx) => Center(
                      child: ElevatedButton(
                        onPressed: () {
                          showModalBottomSheet(
                            context: ctx,
                            isScrollControlled: true,
                            builder:
                                (_) => SettleUpScreen(
                                  debt: debt,
                                  memberMap: const {'m1': 'Manav', 'm2': 'Krupali'},
                                  groupId: 'g1',
                                ),
                          );
                        },
                        child: const Text('Open Settle Sheet'),
                      ),
                    ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Settle Sheet'));
      await tester.pumpAndSettle();
      expect(find.byType(SettleUpScreen), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, '0');
      final settleButton = find.widgetWithText(ElevatedButton, 'Mark as Settled');
      await tester.ensureVisible(settleButton);
      await tester.tap(settleButton);
      await tester.pumpAndSettle();

      expect(find.byType(SettleUpScreen), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SplitModalErrorBanner),
          matching: find.text('Enter a valid amount'),
        ),
        findsOneWidget,
      );
      expect(find.byType(SnackBar), findsNothing);
    },
  );

  group('Settlement reminder daily cooldown', () {
    test('allows only 1 reminder per recipient per day and resets next day', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      int backendCalls = 0;

      Future<SettlementReminderStatus> sendAt(DateTime now) {
        return SplitService.instance.sendSettlementReminder(
          groupId: 'group-1',
          groupName: 'Goa Trip',
          fromMemberId: 'm2',
          toMemberId: 'm1',
          fromName: 'Krupali',
          toName: 'Manav',
          amount: 40,
          recipientUserId: 'user-krupali',
          prefs: prefs,
          now: now,
          isOnlineOverride: () async => true,
          invokeOverride: (fn, body) async {
            backendCalls++;
            return (status: 200, data: {'sent': 1, 'total_tokens': 1});
          },
        );
      }

      final day1Morning = DateTime.utc(2026, 12, 29, 8, 0);
      final day1Night = DateTime.utc(2026, 12, 29, 23, 30);
      final day2Morning = DateTime.utc(2026, 12, 30, 8, 0);

      expect(await sendAt(day1Morning), SettlementReminderStatus.sent);
      expect(backendCalls, 1);

      // Same-day repeat must short-circuit locally without triggering another push.
      expect(
        await sendAt(day1Night),
        SettlementReminderStatus.alreadyRemindedToday,
      );
      expect(backendCalls, 1);

      // Next UTC calendar day allows sending one reminder again.
      expect(await sendAt(day2Morning), SettlementReminderStatus.sent);
      expect(backendCalls, 2);
    });

    test('syncs server daily_limit_reached response and does not charge noDeviceTokens', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final today = DateTime.utc(2026, 12, 29, 12, 0);

      int noTokenCalls = 0;
      final noTokensStatus = await SplitService.instance.sendSettlementReminder(
        groupId: 'group-2',
        groupName: 'Flat',
        fromMemberId: 'm2',
        toMemberId: 'm1',
        fromName: 'Krupali',
        toName: 'Manav',
        amount: 120,
        recipientUserId: 'user-no-tokens',
        prefs: prefs,
        now: today,
        isOnlineOverride: () async => true,
        invokeOverride: (_, __) async {
          noTokenCalls++;
          return (status: 200, data: {'sent': 0, 'reason': 'no_device_tokens'});
        },
      );
      expect(noTokensStatus, SettlementReminderStatus.noDeviceTokens);
      expect(
        await SplitService.instance.hasSentReminderToday(
          groupId: 'group-2',
          recipientUserId: 'user-no-tokens',
          prefs: prefs,
          now: today,
        ),
        isFalse,
      );
      expect(noTokenCalls, 1);

      int cappedCalls = 0;
      Future<SettlementReminderStatus> sendServerCapped() {
        return SplitService.instance.sendSettlementReminder(
          groupId: 'group-2',
          groupName: 'Flat',
          fromMemberId: 'm3',
          toMemberId: 'm1',
          fromName: 'Alex',
          toName: 'Manav',
          amount: 250,
          recipientUserId: 'user-capped',
          prefs: prefs,
          now: today,
          isOnlineOverride: () async => true,
          invokeOverride: (_, __) async {
            cappedCalls++;
            return (
              status: 200,
              data: {'sent': 0, 'reason': 'daily_limit_reached'},
            );
          },
        );
      }

      expect(
        await sendServerCapped(),
        SettlementReminderStatus.alreadyRemindedToday,
      );
      expect(cappedCalls, 1);

      // Local cache now remembers server response too.
      expect(
        await sendServerCapped(),
        SettlementReminderStatus.alreadyRemindedToday,
      );
      expect(cappedCalls, 1);
    });
  });
}
