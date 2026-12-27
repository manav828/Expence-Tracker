import 'services/usage_metrics.dart';
import 'services/split_invites.dart';
import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'services/cloudflare_r2_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/app_config.dart';
import 'core/constants/app_constants.dart';
import 'core/theme/app_palette.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/appearance_controller.dart';
import 'core/utils/category_icons.dart';
import 'core/utils/invite_code_parser.dart';
import 'providers/budget_provider.dart';
import 'providers/expense_provider.dart';
import 'providers/split_provider.dart';
import 'providers/reminder_provider.dart';
import 'providers/trip_photo_provider.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/onboarding_screen.dart';
import 'screens/main_screen.dart';
import 'services/auth_service.dart';
import 'services/database_service.dart';
import 'services/daily_check_in_service.dart';
import 'services/family_invite_links.dart';
import 'services/mobile_ads_service.dart';
import 'services/push_notification_service.dart';
import 'utils/app_launch_uri.dart';
import 'utils/session_manager.dart';
import 'utils/web_history.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

/// Backward-compatible global function delegating to [InviteCodeParser].
String? extractInviteCode(Uri uri) => InviteCodeParser.extractInviteCode(uri);

@pragma('vm:entry-point')
Future<void> uploadNotificationReceipt() async {
  WidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('expencircle/receipt');
  String? url;
  try {
    // Notification editing runs in a separate Flutter engine.
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabaseAnonKey,
    );
    final image = await channel.invokeMapMethod<String, dynamic>('image');
    if (image != null) {
      url = await CloudflareR2Service.instance.uploadImage(
        bytes: image['bytes'] as Uint8List,
        extension: image['extension'] as String,
        folder: 'receipts',
      );
    }
  } finally {
    await channel.invokeMethod<void>('complete', url);
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FamilyInviteLinks.restore();
  final savedInvite = (await SharedPreferences.getInstance())
      .getString(AppConstants.keyPendingInviteCode);
  if (savedInvite != null && SplitInvite.valid.hasMatch(savedInvite)) {
    SplitInvite.pending.value = savedInvite;
  }
  if (!kIsWeb && (defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS)) {
    final links = AppLinks();
    Future<void> handle(Uri uri) async {
      if (FamilyInviteLinks.isAndroidAppLink(uri)) {
        await FamilyInviteLinks.remember(uri);
      } else {
        final code = SplitInvite.nativeCode(uri);
        if (code != null) await SplitInvite.remember(code);
      }
    }

    final initial = await links.getInitialLink();
    if (initial != null) await handle(initial);
    links.uriLinkStream.listen(handle, onError: (Object _) {});
  }
  await AppearanceController.instance.load();
  await DailyCheckInService.instance.initialize();
  await CategoryIcons.init();

  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabaseAnonKey,
  );
  await DatabaseService.bindExistingLedger(AuthService.instance.currentUser?.id);
  await AuthService.instance.initUserCache();
  await PushNotificationService.instance.initialize(
    navigatorKey: appNavigatorKey,
  );

  await UsageMetrics.initialize();

  if (kIsWeb) {
    await FamilyInviteLinks.remember(Uri.base);
    final initialCode = InviteCodeParser.extractInviteCode(Uri.base);
    if (initialCode != null && initialCode.isNotEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          AppConstants.keyPendingInviteCode,
          initialCode.toUpperCase(),
        );
        SplitInvite.pending.value = initialCode.toUpperCase();
        await prefs.setBool(AppConstants.keyOnboardingCompleted, true);
      } catch (_) {}
    }
  }

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ExpenseProvider()),
        ChangeNotifierProvider(create: (_) => BudgetProvider()),
        ChangeNotifierProvider(create: (_) => SplitProvider()),
        ChangeNotifierProvider(
          create: (_) => ReminderProvider()..loadReminders(),
        ),
        ChangeNotifierProvider(create: (_) => TripPhotoProvider()),
      ],
      child: const ExpenseTrackerApp(),
    ),
  );
  unawaited(MobileAdsService.instance.refreshPrivacyOptions());
}

class ExpenseTrackerApp extends StatelessWidget {
  const ExpenseTrackerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppearanceController.instance,
      builder:
          (context, _) => MaterialApp(
            title: AppConfig.appName,
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: AppearanceController.instance.mode,
            themeAnimationDuration:
                WidgetsBinding
                        .instance
                        .platformDispatcher
                        .accessibilityFeatures
                        .disableAnimations
                    ? Duration.zero
                    : const Duration(milliseconds: 240),
            builder: (context, child) {
              final palette = AppPalette.of(context);
              return AnnotatedRegion<SystemUiOverlayStyle>(
                value: (palette.isDark
                        ? SystemUiOverlayStyle.light
                        : SystemUiOverlayStyle.dark)
                    .copyWith(
                      statusBarColor: Colors.transparent,
                      systemNavigationBarColor: palette.background,
                      systemNavigationBarDividerColor: Colors.transparent,
                    ),
                child: child ?? const SizedBox.shrink(),
              );
            },
            navigatorKey: appNavigatorKey,
            home: const AppRoot(),
            routes: {
              AppConstants.routeLogin: (_) => const LoginScreen(),
              AppConstants.routeOnboarding: (_) => const OnboardingScreen(),
              AppConstants.routeMain:
                  (_) => MainScreen(navigatorKey: appNavigatorKey),
            },
          ),
    );
  }
}

class AppRoot extends StatefulWidget {
  const AppRoot({super.key});

  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> {
  bool _isLoading = true;
  bool _hasSeenOnboarding = false;
  bool _isAuthenticatedOrGuest = false;
  String? _lastSessionIdentity;

  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    FamilyInviteLinks.pending.addListener(_onFamilyInvite);
    SplitInvite.pending.addListener(_onFamilyInvite);
    _checkAuthState();
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((
      data,
    ) {
      if (mounted) {
        _checkAuthState();
      }
    });
  }

  @override
  void dispose() {
    FamilyInviteLinks.pending.removeListener(_onFamilyInvite);
    SplitInvite.pending.removeListener(_onFamilyInvite);
    _authSubscription?.cancel();
    super.dispose();
  }

  void _onFamilyInvite() {
    if ((FamilyInviteLinks.pending.value != null || SplitInvite.pending.value != null) &&
        !AuthService.instance.isAuthenticated) {
      unawaited(_checkAuthState());
    }
  }

  Future<void> _checkAuthState() async {
    final seen = await AuthService.instance.hasCompletedOnboarding();
    final isGuest = await AuthService.instance.isGuest();
    final isAuth = AuthService.instance.isAuthenticated;

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final prefs = await SharedPreferences.getInstance();
      final uid = AuthService.instance.currentUser?.id;
      final previousOwner = prefs.getString('alerts.owner');
      if (uid == null) {
        await prefs.remove('alerts.owner');
      } else {
        await prefs.setString('alerts.owner', uid);
      }
      if (previousOwner != uid) {
        try {
          await const MethodChannel('com.manav.expense/widget')
              .invokeMethod<void>('updateWidget');
        } on PlatformException catch (error) {
          debugPrint('Unable to refresh expense widget: ${error.code}');
        } on MissingPluginException {
          // No widget bridge in a headless engine.
        }
      }
    }
    final nextIdentity =
        isAuth
            ? (AuthService.instance.currentUser?.id ?? 'authenticated')
            : (isGuest ? 'guest' : null);

    if (isAuth) {
      await AuthService.instance.completeOnboarding();
      unawaited(PushNotificationService.instance.syncDeviceToken());
    }

    if (!mounted) return;

    final identityChanged = !_isLoading && nextIdentity != _lastSessionIdentity;
    await DailyCheckInService.instance.activateAccount(nextIdentity);
    if (!mounted) return;
    if (identityChanged) {
      if (nextIdentity == null) {
        SessionManager.clearAllProviders(context);
      } else {
        await SessionManager.reloadAllProviders(context);
      }
    }

    if (mounted) {
      setState(() {
        _hasSeenOnboarding = seen;
        _isAuthenticatedOrGuest = isAuth || isGuest;
        _lastSessionIdentity = nextIdentity;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: AppPalette.of(context).background,
        body: Center(
          child: CircularProgressIndicator(
            color: AppPalette.of(context).accent,
          ),
        ),
      );
    }

    // The public website's /login link opens our existing sign-in screen.
    // Existing sessions still open their dashboard without signing in again.
    final requestedLogin = kIsWeb && isLoginEntryUri(Uri.base);
    if (!_hasSeenOnboarding && !_isAuthenticatedOrGuest && !requestedLogin && SplitInvite.pending.value == null) {
      return const OnboardingScreen();
    }

    if (!_isAuthenticatedOrGuest ||
        (_lastSessionIdentity == 'guest' &&
            (FamilyInviteLinks.pending.value != null || SplitInvite.pending.value != null))) {
      return const LoginScreen();
    }

    WidgetsBinding.instance.addPostFrameCallback(
      (_) => syncBrowserUrl(showLogin: false),
    );
    return KeyedSubtree(
      key: ValueKey(_lastSessionIdentity ?? 'session'),
      child: MainScreen(navigatorKey: appNavigatorKey),
    );
  }
}
