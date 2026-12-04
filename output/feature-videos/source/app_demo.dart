import 'dart:convert';
import 'package:expense_tracker/providers/family_app_scope.dart';
import 'package:flutter/material.dart';
import 'package:expense_tracker/core/theme/appearance_controller.dart';
import 'package:flutter/semantics.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:expense_tracker/core/theme/app_theme.dart';
import 'package:expense_tracker/core/utils/category_icons.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/models/budget.dart';
import 'package:expense_tracker/models/payment_reminder.dart';
import 'package:expense_tracker/models/split_models.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/providers/budget_provider.dart';
import 'package:expense_tracker/providers/reminder_provider.dart';
import 'package:expense_tracker/providers/split_provider.dart';
import 'package:expense_tracker/providers/trip_photo_provider.dart';
import 'package:expense_tracker/screens/main_screen.dart';
import 'package:expense_tracker/screens/dashboard_screen.dart';
import 'package:expense_tracker/screens/family_home.dart';
import 'package:expense_tracker/screens/split/split_group_detail_screen.dart';
import 'package:expense_tracker/services/family_finance.dart';
import 'package:expense_tracker/widgets/add_expense_sheet.dart';
import 'package:expense_tracker/screens/notifications_screen.dart';
import 'package:expense_tracker/screens/settings_screen.dart';
import 'package:expense_tracker/widgets/storage_choice_dialog.dart';
import 'package:expense_tracker/widgets/export_data_sheet.dart';
import 'package:expense_tracker/screens/membership_screen.dart';

final now = DateTime.now();
final group = SplitGroup(
  id: 'demo-trip',
  name: 'Jaipur weekend',
  createdBy: 'You',
  inviteCode: 'SAMPLE24',
  createdAt: now,
);

class RecordedSplit extends SplitProvider {
  @override
  Future<void> loadGroups({bool isBackgroundRefresh = false}) async {}
  @override
  Future<void> loadGroupDetail(String id) async {}
  @override
  String? get currentMemberName => 'You';
  @override
  Future<List<SplitShare>> getSharesForExpense(String id) async => [
    for (final m in ['you', 'priya', 'dev', 'aarav'])
      SplitShare(
        id: '$id-$m',
        expenseId: id,
        memberId: m,
        shareAmount: id == 'dinner' ? 300 : 200,
      ),
  ];
}

class SampleFamily extends ChangeNotifier implements FamilyFinance {
  @override
  String get uid => 'manav';
  @override
  String? selected = 'family';
  @override
  FamilyMap get home => {
    'id': 'family',
    'joined': true,
    'readOnly': false,
    'income': true,
    'hidden': false,
  };
  @override
  List<FamilyMap> get homes => [home];
  @override
  bool get joined => true;
  // The demo uses a local fixture instead of subscribing to a live household.
  @override
  bool get contributing => false;
  @override
  int get pending => 0;
  @override
  bool get conflict => false;
  @override
  String? get syncError => null;
  @override
  Future<void> discover() async {}
  @override
  Future<dynamic> rpc(
    String action, {
    FamilyMap p = const {},
    String? household,
  }) async {
    if (action == 'summary')
      return {
        'members': [
          {
            'id': 'manav',
            'name': 'Manav',
            'active': true,
            'managed': false,
            'manager': true,
          },
          {'id': 'priya', 'name': 'Priya', 'active': true, 'managed': false},
          {
            'id': 'child',
            'name': 'Aarav',
            'active': true,
            'managed': true,
            'mine': true,
          },
        ],
        'me': 'manav',
        'owner': true,
        'manager': true,
        'seats': 2,
        'incomeMembers': 2,
        'spent': 1840000,
        'income': 9500000,
        'received': 0,
        'sent': 1500000,
        'updated': now.toUtc().toIso8601String(),
        'categories': [
          {'label': 'Groceries', 'amount': 800000},
          {'label': 'Home', 'amount': 600000},
          {'label': 'Transport', 'amount': 260000},
          {'label': 'Private spending', 'amount': 180000},
        ],
        'budgets': [
          {
            'scope': 'household',
            'target': '',
            'paise': 3000000,
            'used': 1840000,
          },
          {
            'scope': 'member',
            'target': 'priya',
            'paise': 1000000,
            'used': 620000,
          },
          {
            'scope': 'member',
            'target': 'child',
            'paise': 300000,
            'used': 120000,
          },
        ],
      };
    if (action == 'groups' || action == 'bills') return <FamilyMap>[];
    if (action == 'period') {
      final summary = await rpc('summary');
      final day = FamilyFinance.date(DateTime(now.year, now.month, 2));
      return {
        'summary': summary,
        'daily': [
          {
            'day': day,
            'kind': 'expense',
            'category': 'Groceries',
            'paise': 800000,
            'quantity': 4,
          },
          {
            'day': day,
            'kind': 'expense',
            'category': 'Home',
            'paise': 600000,
            'quantity': 1,
          },
          {
            'day': day,
            'kind': 'expense',
            'category': 'Transport',
            'paise': 260000,
            'quantity': 3,
          },
          {
            'day': day,
            'kind': 'income',
            'category': 'Salary',
            'paise': 9500000,
            'quantity': 2,
          },
        ],
        'private': [
          {
            'month': FamilyFinance.date(DateTime(now.year, now.month)),
            'kind': 'expense',
            'paise': 180000,
          },
        ],
        'ledger': [
          for (var i = 0; i < 10; i++)
            {
              'id': '1035bd10-e2b0-41f0-a6c8-7f7b3b65a2e${i.toRadixString(16)}',
              'author':
                  i == 0 || i == 2 || i == 3 || i == 5 || i == 9
                      ? 'priya'
                      : 'manav',
              'member':
                  i == 0 || i == 2 || i == 3 || i == 5 || i == 9
                      ? 'priya'
                      : i == 7
                      ? 'child'
                      : 'manav',
              'day': day,
              'kind': i >= 8 ? 'income' : 'expense',
              'category':
                  i < 4
                      ? 'Groceries'
                      : i == 4
                      ? 'Home'
                      : i < 8
                      ? 'Transport'
                      : 'Salary',
              'paise':
                  [
                    300000,
                    200000,
                    150000,
                    150000,
                    600000,
                    20000,
                    120000,
                    120000,
                    6500000,
                    3000000,
                  ][i],
              'note':
                  [
                    'Weekly groceries',
                    'Groceries top-up',
                    'Fruit and vegetables',
                    'Pantry',
                    'Household supplies',
                    'Bus fare',
                    'Transport',
                    'Aarav school transport',
                    'Monthly salary',
                    'Monthly salary',
                  ][i],
              'version': 1,
            },
        ],
      };
    }
    if (action == 'activity')
      return [
        {
          'id': '1',
          'member': 'priya',
          'kind': 'expense',
          'day': FamilyFinance.date(now),
          'category': 'Groceries',
          'paise': 300000,
          'version': 1,
        },
        {
          'id': '2',
          'member': 'manav',
          'recipient': 'priya',
          'kind': 'transfer',
          'day': FamilyFinance.date(now),
          'paise': 1500000,
          'version': 1,
        },
      ];
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppearanceController.instance.load();
  final appearance = Uri.base.queryParameters['appearance'];
  if (appearance != null) {
    await AppearanceController.instance.setMode(
      ThemeMode.values.firstWhere(
        (m) => m.name == appearance,
        orElse: () => ThemeMode.system,
      ),
    );
  }
  SemanticsBinding.instance.ensureSemantics();
  await CategoryIcons.init();
  await Supabase.initialize(
    url: 'https://video-demo.invalid',
    anonKey: 'video-demo-no-network',
  );
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool('storage_mode_has_chosen_v1', true);
  await prefs.setBool('is_guest_mode_v1', true);
  final expenses = ExpenseProvider(autoFetch: false);
  final rows = <Expense>[];
  const cats = ['Food & Dining', 'Shopping', 'Transport', 'Home'];
  const values = [180.0, 1250.0, 220.0, 6000.0];
  for (var i = 0; i < 16; i++) {
    final day = DateTime(now.year, now.month, (i % now.day) + 1, 10 + i % 9);
    rows.add(
      Expense(
        id: i + 1,
        amount: values[i % 4],
        category: cats[i % 4],
        paymentMethod: 'UPI',
        comment:
            ['Lunch', 'Weekly shopping', 'Office cab', 'Home supplies'][i % 4],
        expenseDate: day.millisecondsSinceEpoch,
        createdAt: day.millisecondsSinceEpoch + i,
        updatedAt: day.millisecondsSinceEpoch + i,
      ),
    );
  }
  rows.add(
    Expense(
      id: 99,
      amount: 65000,
      category: 'Salary',
      paymentMethod: 'Bank Transfer',
      type: TransactionType.income,
      expenseDate: now.millisecondsSinceEpoch,
      createdAt: now.millisecondsSinceEpoch,
      updatedAt: now.millisecondsSinceEpoch,
    ),
  );
  expenses.setExpensesForTesting(
    rows,
    categories: cats,
    paymentMethods: ['UPI', 'Cash', 'Card'],
    incomeCategories: ['Salary'],
  );
  final budget = BudgetProvider(autoFetch: false)..setBudgetsForTesting([
    Budget(
      id: 1,
      category: 'Food & Dining',
      monthlyLimit: 2500,
      createdAt: now.millisecondsSinceEpoch,
      updatedAt: now.millisecondsSinceEpoch,
    ),
    Budget(
      id: 2,
      category: 'Transport',
      monthlyLimit: 2000,
      createdAt: now.millisecondsSinceEpoch,
      updatedAt: now.millisecondsSinceEpoch,
    ),
  ]);
  final reminders =
      ReminderProvider()..setRemindersForTesting([
        PaymentReminder(
          id: 'internet',
          title: 'Internet bill',
          amount: 799,
          category: 'Bills & Utilities',
          paymentMethod: 'UPI',
          nextDueDate: now.add(const Duration(days: 1)),
        ),
        PaymentReminder(
          id: 'rent',
          title: 'Rent',
          amount: 15000,
          category: 'Home',
          paymentMethod: 'Bank Transfer',
          nextDueDate: now.add(const Duration(days: 5)),
        ),
      ]);
  final split = RecordedSplit();
  split.setGroupDetailForTesting(
    groupId: group.id,
    groups: [group],
    members: [
      for (final id in ['you', 'priya', 'dev', 'aarav'])
        SplitMember(
          id: id,
          groupId: group.id,
          name:
              {
                'you': 'You',
                'priya': 'Priya',
                'dev': 'Dev',
                'aarav': 'Aarav',
              }[id]!,
          joinedAt: now,
        ),
    ],
    settlementGroups: [],
    expenses: [
      SplitExpense(
        id: 'dinner',
        groupId: group.id,
        title: 'Dinner after sightseeing',
        totalAmount: 1200,
        paidByMemberId: 'you',
        addedByMemberId: 'you',
        splitType: SplitType.equal,
        category: 'Food & Dining',
        createdAt: now,
      ),
      SplitExpense(
        id: 'cab',
        groupId: group.id,
        title: 'Station cab for four',
        totalAmount: 800,
        paidByMemberId: 'priya',
        addedByMemberId: 'you',
        splitType: SplitType.equal,
        category: 'Transport',
        createdAt: now,
      ),
    ],
    balances: {'you': 700, 'priya': 300, 'dev': -500, 'aarav': -500},
  );
  final view = Uri.base.queryParameters['view'];
  // A synthetic session for the isolated .invalid preview only. It never
  // authenticates to the live project or submits a checkout request.
  if (view == 'membership') {
    String encode(Object value) =>
        base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
    final expiry =
        DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
        1000;
    final token =
        '${encode({'alg': 'HS256', 'typ': 'JWT'})}.${encode({'sub': 'preview-member', 'exp': expiry})}.preview';
    await Supabase.instance.client.auth.recoverSession(
      jsonEncode({
        'access_token': token,
        'refresh_token': 'local-preview-only',
        'token_type': 'bearer',
        'expires_in': 3600,
        'expires_at': expiry,
        'user': {
          'id': 'preview-member',
          'aud': 'authenticated',
          'email': 'preview@example.invalid',
          'created_at': now.toUtc().toIso8601String(),
          'app_metadata': {},
          'user_metadata': {},
        },
      }),
    );
  }
  Widget screen = const MainScreen();
  if (view == 'membership') screen = const MembershipScreen();
  if (view == 'notifications') screen = const NotificationsScreen();
  if (view == 'settings') screen = const SettingsScreen();
  if (view == 'backup' || view == 'export') {
    screen = Builder(
      builder: (context) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (view == 'backup') {
            StorageChoiceDialog.showForChange(context);
          } else {
            showModalBottomSheet(
              context: context,
              isScrollControlled: true,
              backgroundColor: Colors.transparent,
              builder: (_) => const ExportDataSheet(),
            );
          }
        });
        return const SettingsScreen();
      },
    );
  }
  if (view == 'split') screen = SplitGroupDetailScreen(group: group);
  if (view == 'family')
    screen = MainScreen(familyScope: FamilyAppScope(service: SampleFamily()));
  if (view == 'sms')
    screen = Builder(
      builder: (context) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder:
                (_) => const AddExpenseSheet(
                  initialAmount: 450,
                  initialCategory: 'Food & Dining',
                  initialPaymentMethod: 'UPI',
                  initialComment: 'Sample bank debit',
                  isAutoDetected: true,
                  autoSaveOnDismiss: false,
                ),
          );
        });
        return const Scaffold(body: SizedBox());
      },
    );
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: expenses),
        ChangeNotifierProvider.value(value: budget),
        ChangeNotifierProvider.value(value: reminders),
        ChangeNotifierProvider<SplitProvider>.value(value: split),
        ChangeNotifierProvider(create: (_) => TripPhotoProvider()),
      ],
      child: ListenableBuilder(
        listenable: AppearanceController.instance,
        builder:
            (context, _) => MaterialApp(
              darkTheme: AppTheme.darkTheme,
              themeMode: AppearanceController.instance.mode,
              debugShowCheckedModeBanner: false,
              theme: AppTheme.lightTheme,
              home: screen,
            ),
      ),
    ),
  );
}
