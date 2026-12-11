import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:expense_tracker/core/errors/error_handler.dart';
import 'package:expense_tracker/core/theme/app_theme.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/services/auth_service.dart';
import 'package:expense_tracker/utils/app_launch_uri.dart';
import 'package:expense_tracker/screens/auth/onboarding_screen.dart';
import 'package:expense_tracker/screens/auth/login_screen.dart';
import 'package:expense_tracker/screens/auth/register_screen.dart';
import 'package:expense_tracker/services/storage_preference_service.dart';
import 'package:expense_tracker/widgets/storage_choice_dialog.dart';
import 'package:expense_tracker/widgets/common/google_logo_icon.dart';

void main() {
  testWidgets(
    'OnboardingScreen renders first page with headline and Next action',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(const MaterialApp(home: OnboardingScreen()));

      await tester.pumpAndSettle();

      expect(find.text('Next'), findsOneWidget);
      expect(find.text('Skip'), findsOneWidget);
      expect(find.byType(PageView), findsOneWidget);
    },
  );

  testWidgets(
    'LoginScreen renders email, password, Google login without guest or welcome text',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

      await tester.pumpAndSettle();

      expect(find.text('Welcome back!'), findsNothing);
      expect(
        find.text('Sign in to continue managing your expenses.'),
        findsNothing,
      );
      expect(find.text('Continue as Guest'), findsNothing);
      expect(find.text('Use offline • No account required'), findsNothing);
      expect(find.byIcon(Icons.g_mobiledata_rounded), findsNothing);
      expect(find.byType(GoogleLogoIcon), findsOneWidget);
      expect(find.text('Sign In'), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('Sign Up'), findsOneWidget);
    },
  );

  testWidgets(
    'RegisterScreen renders all input fields, terms agreement, and strength meter',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(const MaterialApp(home: RegisterScreen()));

      await tester.pumpAndSettle();

      expect(find.text('Create Your Account'), findsOneWidget);
      expect(find.text('Create Account'), findsOneWidget);
      expect(find.text('Sign up with Google'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is RichText &&
              w.text.toPlainText().contains('Terms of Service'),
        ),
        findsWidgets,
      );
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is RichText && w.text.toPlainText().contains('Privacy Policy'),
        ),
        findsWidgets,
      );
    },
  );

  testWidgets('StorageChoiceDialog keeps Cloud locked without a paid plan', (
    WidgetTester tester,
  ) async {
    final provider = ExpenseProvider(autoFetch: false);

    await tester.pumpWidget(
      MaterialApp(
        home: ChangeNotifierProvider<ExpenseProvider>.value(
          value: provider,
          child: const Scaffold(
            body: StorageChoiceDialog(
              isDismissible: true,
              checkCloudAccess: _noCloudAccess,
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Data Storage Choice'), findsOneWidget);
    expect(find.text('Cloud Storage'), findsOneWidget);
    final radios = tester.widgetList<Radio<StorageMode>>(
      find.byType(Radio<StorageMode>),
    );
    expect(
      radios.singleWhere((radio) => radio.value == StorageMode.cloud).onChanged,
      isNull,
    );
    await tester.tap(find.text('Cloud Storage'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Backup Frequency'), findsNothing);
    expect(find.text('Local Storage'), findsOneWidget);
    expect(find.text('Save storage settings'), findsOneWidget);
  });

  test('isLoginEntryUri supports clean /login and legacy ?login=1 URLs', () {
    expect(isLoginEntryUri(Uri.parse('https://www.expencircle.com/login')), isTrue);
    expect(isLoginEntryUri(Uri.parse('https://www.expencircle.com/login/')), isTrue);
    expect(isLoginEntryUri(Uri.parse('https://www.expencircle.com/app/login')), isTrue);
    expect(isLoginEntryUri(Uri.parse('https://www.expencircle.com/#/login')), isTrue);
    expect(isLoginEntryUri(Uri.parse('https://www.expencircle.com/app/?login=1')), isTrue);

    expect(isLoginEntryUri(Uri.parse('https://www.expencircle.com/app/')), isFalse);
    expect(isLoginEntryUri(Uri.parse('https://www.expencircle.com/')), isFalse);
    expect(isLoginEntryUri(Uri.parse('https://www.expencircle.com/app/?code=TRIP1')), isFalse);
  });

  testWidgets('StorageChoiceDialog pre-selects Cloud Storage when Family Finance requires it', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final provider = ExpenseProvider(autoFetch: false);
    await tester.pumpWidget(
      MaterialApp(
        home: ChangeNotifierProvider<ExpenseProvider>.value(
          value: provider,
          child: const Scaffold(
            body: StorageChoiceDialog(
              isDismissible: false,
              checkCloudAccess: _allowCloudAccess,
              familyRequiresCloud: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final radios = tester.widgetList<Radio<StorageMode>>(
      find.byType(Radio<StorageMode>),
    );
    expect(
      radios.singleWhere((r) => r.value == StorageMode.cloud).groupValue,
      StorageMode.cloud,
    );
    expect(
      radios.singleWhere((r) => r.value == StorageMode.local).onChanged,
      isNull,
    );
  });

  test('targetWebPathForScreen synchronizes /login and /app/ cleanly', () {
    expect(
      targetWebPathForScreen(
        currentUri: Uri.parse('https://www.expencircle.com/login'),
        showLogin: false,
      ),
      '/app/',
    );
    expect(
      targetWebPathForScreen(
        currentUri: Uri.parse('https://www.expencircle.com/app/'),
        showLogin: true,
      ),
      '/login',
    );
    expect(
      targetWebPathForScreen(
        currentUri: Uri.parse('https://www.expencircle.com/login'),
        showLogin: true,
      ),
      isNull,
    );
    expect(
      targetWebPathForScreen(
        currentUri: Uri.parse('https://www.expencircle.com/app/?familyInvite=tok'),
        showLogin: true,
      ),
      isNull,
    );
  });

  test('ErrorHandler.getAuthMessage formats AuthApiException cleanly', () {
    const err = AuthApiException(
      'Invalid login credentials',
      statusCode: '400',
      code: 'invalid_credentials',
    );
    final msg = ErrorHandler.getAuthMessage(err);
    expect(msg, isNot(contains('AuthApiException')));
    expect(msg, 'Incorrect email or password. Please try again.');
  });

  test('Dark theme uses readable disabledColor on dark surfaces', () {
    final dark = AppTheme.darkTheme;
    expect(dark.disabledColor.computeLuminance(), greaterThan(0.1));
  });

  test('Sign out marks onboarding complete so users land on login instead of carousel', () async {
    SharedPreferences.setMockInitialValues({'is_guest_mode_v1': true});
    expect(await AuthService.instance.hasCompletedOnboarding(), isFalse);
    await AuthService.instance.signOut();
    expect(await AuthService.instance.hasCompletedOnboarding(), isTrue);
    expect(await AuthService.instance.isGuest(), isFalse);
    expect(await StoragePreferenceService.getMode(), StorageMode.local);
  });
}

Future<bool> _noCloudAccess() async => false;
Future<bool> _allowCloudAccess() async => true;
