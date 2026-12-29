import 'package:expense_tracker/services/usage_metrics.dart';
import '../widgets/common/reading_layout.dart';
import '../services/split_invites.dart';
import 'package:expense_tracker/widgets/walkthrough.dart';
import '../services/play_membership.dart';
import '../services/play_prompts.dart';
import '../utils/haptics.dart';
import '../widgets/gmail_consent.dart';
import '../services/auth_service.dart';
import '../services/gmail_alerts.dart';
import '../services/app_permission_service.dart';
import 'dart:async';
import 'package:expense_tracker/core/theme/app_palette.dart';
import '../core/theme/app_motion.dart';
import '../providers/family_app_scope.dart';
import '../widgets/family_scope_host.dart';
import 'family_home.dart';
import 'family_invitations_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/constants/app_constants.dart';
import '../core/theme/app_colors.dart';
import '../core/utils/invite_code_parser.dart';
import '../core/utils/responsive.dart';
import '../widgets/common/responsive_layout.dart';
import '../providers/budget_provider.dart';
import '../providers/expense_provider.dart';
import '../providers/split_provider.dart';
import '../providers/reminder_provider.dart';
import '../services/announcement_service.dart';
import '../services/daily_check_in_service.dart';
import '../services/family_invite_links.dart';
import '../services/membership_access.dart';
import '../services/split_service.dart';
import '../widgets/add_expense_sheet.dart';
import '../widgets/budget_alert_banner.dart';
import 'notifications_screen.dart';
import '../widgets/storage_choice_dialog.dart';
import '../widgets/user_profile_avatar.dart';
import 'analytics_screen.dart';
import 'dashboard_screen.dart';
import 'plan_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';
import 'split/join_group_screen.dart';
import 'split/split_group_detail_screen.dart';
import 'split/split_screen.dart';

class MainScreen extends StatelessWidget {
  const MainScreen({super.key, this.navigatorKey, this.familyScope});
  final GlobalKey<NavigatorState>? navigatorKey;
  final FamilyAppScope? familyScope;
  @override
  Widget build(BuildContext context) =>
      FamilyScopeHost(scope: familyScope, child: const _MainScreenContent());
}

class _MainScreenContent extends StatefulWidget {
  const _MainScreenContent();
  @override
  State<_MainScreenContent> createState() => _MainScreenState();
}

class _MainScreenState extends State<_MainScreenContent>
    with WidgetsBindingObserver {
  int _currentIndex = 0;
  final List<int> _tabHistory = <int>[];
  static const int _maxTabHistoryEntries = 16;
  final ValueNotifier<String> _analyticsViewMode = ValueNotifier<String>(
    'chart',
  );
  final AnalyticsNavigationController _analyticsNavController =
      AnalyticsNavigationController();
  final ValueNotifier<int> _planSubTab = ValueNotifier<int>(0);
  late final List<Widget> _screens;
  bool _openingSplitInvite = false;
  bool _readyForFamilyInvite = false;
  bool _openingFamilyInvite = false;

  @override
  void initState() {
    super.initState();
    PlayPrompts.attach(context);
    _screens = [
      FamilyHome(
        personal: DashboardScreen(
          onOpenAnalytics: _openAnalyticsTab,
          onOpenReminders: () => _openPlanTab(1),
          onOpenBudgets: () => _openPlanTab(0),
        ),
      ),
      AnalyticsScreen(
        viewModeNotifier: _analyticsViewMode,
        navigationController: _analyticsNavController,
      ),
      const SplitScreen(),
      PlanScreen(subTabNotifier: _planSubTab),
    ];
    WidgetsBinding.instance.addObserver(this);
    FamilyInviteLinks.pending.addListener(_onFamilyInvite);
    SplitInvite.pending.addListener(_checkWebDeepLink);
    DailyCheckInService.instance.openEntry.addListener(_consumeDailyCheckIn);
    AnnouncementService.instance.refresh();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final family = context.read<FamilyAppScope?>();
      final personal =
          family?.personalExpenses ?? context.read<ExpenseProvider>();
      GmailAlerts.instance.bindLedger(
        personal,
        onLogged: () async {
          if (family != null && family.active) {
            await family.refresh();
          }
        },
      );
      unawaited(GmailAlerts.instance.check());
    });
    if (PlayMembership.android) scheduleMicrotask(PlayMembership.recover);

    if (kIsWeb) {
      final code = InviteCodeParser.extractInviteCode(Uri.base);
      if (code != null && code.trim().isNotEmpty) {
        _currentIndex =
            2; // Immediately switch to Split tab for invite deep link
      }
    }

    UsageMetrics.tab(_currentIndex);
    _checkWebDeepLink();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await StorageChoiceDialog.showIfNeeded(context);
      if (!mounted) return;
      _readyForFamilyInvite = true;
      await _openPendingFamilyInvite();
      if (mounted && DailyCheckInService.instance.openEntry.value) {
        _gmailReady = true;
        _consumeDailyCheckIn();
        if (mounted) setState(() => _tourReady = true);
        return;
      }
      if (mounted) await MembershipAccess.showLaunchMessage(context);
      _gmailReady = true;
      if (mounted) await _offerGmail();
      if (mounted) setState(() => _tourReady = true);
      if (mounted) unawaited(PlayPrompts.check(context));
    });
  }

  bool _tourReady = false;
  bool _gmailReady = false;
  bool _gmailPromptActive = false;

  Future<void> _offerGmail() async {
    if (!_gmailReady || _gmailPromptActive || !mounted) return;
    _gmailPromptActive = true;
    try {
      final alerts = GmailAlerts.instance;
      final owner = alerts.user;
      await _requestGmailConsent();
      if (kIsWeb ||
          defaultTargetPlatform != TargetPlatform.android ||
          owner == null ||
          !await GmailAlerts.shouldOfferSms(owner)) {
        return;
      }
      bool eligible() =>
          mounted &&
          alerts.user == owner &&
          !alerts.enabled &&
          !alerts.busy &&
          ModalRoute.of(context)?.isCurrent == true;
      if (!mounted || !eligible()) return;
      final enabled = await AppPermissionService.requestSmsPermissionWithDisclosure(
        context,
        launchOwner: owner,
        stillEligible: eligible,
      );
      if (enabled && mounted && eligible()) {
        await AppPermissionService.requestNotificationPermission(
          context,
          reason: 'review, edit or discard transactions detected from bank SMS',
        );
      }
    } finally {
      _gmailPromptActive = false;
    }
  }

  Future<void> _requestGmailConsent() async {
    final alerts = GmailAlerts.instance;
    final owner = alerts.user;
    if (!GmailAlerts.supported ||
        owner == null ||
        AuthService.instance.currentUser?.email == null) {
      return;
    }
    if (!await GmailAlerts.shouldOffer(owner) ||
        !mounted ||
        alerts.user != owner ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    var initialDays = 7;
    final connect = await GmailConsent.show(
      context,
      AuthService.instance.currentUser!.email!,
      onDaysChanged: (days) => initialDays = days,
    );
    await GmailAlerts.recordChoice(owner, connect);
    if (connect != true || !mounted || alerts.user != owner) return;
    await alerts.check(connect: true, initialDays: initialDays);
    if (!mounted || alerts.user != owner) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          alerts.error ??
              (alerts.enabled
                  ? 'Gmail connected. Review alerts in Settings → Bank alerts from Gmail.'
                  : 'Connect later in Settings → Bank alerts from Gmail.'),
        ),
      ),
    );
  }

  void _onFamilyInvite() => unawaited(_openPendingFamilyInvite());

  Future<void> _openPendingFamilyInvite() async {
    if (!_readyForFamilyInvite || _openingFamilyInvite || !mounted) return;
    _openingFamilyInvite = true;
    try {
      while (mounted && FamilyInviteLinks.pending.value != null) {
        final token = FamilyInviteLinks.pending.value;
        await showPendingFamilyInvite(context);
        if (FamilyInviteLinks.pending.value == token) break;
      }
    } finally {
      _openingFamilyInvite = false;
    }
  }

  void _checkWebDeepLink() {
    if (_openingSplitInvite || SplitInvite.pending.value == null) return;
    WidgetsBinding.instance.ensureVisualUpdate();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _openingSplitInvite || SplitInvite.pending.value == null ||
          !AuthService.instance.isAuthenticated) {
        return;
      }
      _openingSplitInvite = true;
      try {
        final prefs = await SharedPreferences.getInstance();
        final cleanCode = SplitInvite.pending.value;
        if (!mounted || cleanCode == null) return;
        SplitInvite.pending.value = null;
        await prefs.remove(AppConstants.keyPendingInviteCode);
        if (mounted) {
          _selectTab(2);
        }

        if (!mounted) return;
        final navState = Navigator.of(context);
        final currentUser = Supabase.instance.client.auth.currentUser;
        SplitInvite? preview;
        try {
          preview = await SplitInvite.preview(cleanCode)
              .timeout(const Duration(seconds: 5));
        } catch (_) {
          // The join screen can retry a failed lookup.
        }
        final id = preview?.groupId;
        if (id != null && currentUser != null && mounted &&
            await SplitService.instance.hasConfirmedMembership(id, currentUser.id)) {
          final group = await SplitService.instance.getGroupById(id);
          if (group != null && mounted) {
            await navState.push(MaterialPageRoute(
              builder: (_) => SplitGroupDetailScreen(group: group),
            ));
            if (mounted) context.read<SplitProvider>().loadGroups();
            return;
          }
        }
        if (mounted) {
          await navState.push(
            MaterialPageRoute(
              builder: (_) => JoinGroupScreen(prefilledCode: cleanCode, preview: preview),
            ),
          );
          if (mounted) {
            context.read<SplitProvider>().loadGroups();
          }
        }
      } catch (e) {
        debugPrint('Error in _checkWebDeepLink: $e');
      } finally {
        _openingSplitInvite = false;
        if (mounted && SplitInvite.pending.value != null) _checkWebDeepLink();
      }
    });
  }

  @override
  void dispose() {
    PlayPrompts.detach();
    FamilyInviteLinks.pending.removeListener(_onFamilyInvite);
    SplitInvite.pending.removeListener(_checkWebDeepLink);
    DailyCheckInService.instance.openEntry.removeListener(_consumeDailyCheckIn);
    _analyticsViewMode.dispose();
    _analyticsNavController.dispose();
    _planSubTab.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_tourReady) unawaited(PlayPrompts.check(context, resumeOnly: true));
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _consumeDailyCheckIn(),
      );
      if (mounted) {
        final family = context.read<FamilyAppScope?>();
        if (family != null) unawaited(family.finance.discover());
        final personal =
            family?.personalExpenses ?? context.read<ExpenseProvider>();
        GmailAlerts.instance.bindLedger(
          personal,
          onLogged: () async {
            if (family != null && family.active) {
              await family.refresh();
            }
          },
        );
        unawaited(personal.syncLocalOnResume());
        unawaited(GmailAlerts.instance.check());
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!DailyCheckInService.instance.openEntry.value) {
            unawaited(_offerGmail());
          }
        });
      }
    }
  }

  void _openAnalyticsTab(String mode) {
    _analyticsNavController.resetHistory();
    _analyticsViewMode.value = mode;
    _selectTab(1);
  }

  void _consumeDailyCheckIn() {
    final pending = DailyCheckInService.instance.openEntry;
    if (!mounted ||
        !pending.value ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    pending.value = false;
    // A reminder can be opened while the app is already in the foreground.
    unawaited(GmailAlerts.instance.check(force: true));
    _selectTab(0);
    _openAddExpenseSheet(context);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ModalRoute.isCurrentOf(context) == true) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _consumeDailyCheckIn(),
      );
    }
  }

  void _openPlanTab(int subTab) {
    _planSubTab.value = subTab.clamp(0, 1);
    _selectTab(3);
  }

  void _handleNotificationRoute(String route) {
    final normalized = route.trim().toLowerCase();
    if (normalized == 'plan:1' || normalized == 'reminders') {
      _openPlanTab(1);
    } else if (normalized == 'plan:0' ||
        normalized == 'budgets' ||
        normalized == 'plan') {
      _openPlanTab(0);
    } else if (normalized == 'analytics' || normalized == 'analytics:list') {
      _openAnalyticsTab('list');
    } else if (normalized == 'analytics:chart' || normalized == 'breakdown') {
      _openAnalyticsTab('chart');
    } else if (normalized == 'split') {
      _selectTab(2);
    } else if (normalized == 'settings') {
      Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const SettingsScreen()));
    }
  }

  void _openAddExpenseSheet(BuildContext context) {
    if (context.read<FamilyAppScope?>()?.selectedMember != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Member views are read only. Switch to Personal or Entire family to add an entry.',
          ),
        ),
      );
      return;
    }
    AddExpenseSheet.showForNewEntry(context);
  }

  void _selectTab(int index, {bool recordHistory = true}) {
    if (_currentIndex == index) return;
    if (recordHistory) unawaited(AppHaptics.selectionPulse());
    final scope = context.read<FamilyAppScope?>();
    if (index != 1 && scope?.selectedMember != null) {
      unawaited(scope!.selectMember(null));
    }
    setState(() {
      if (recordHistory &&
          (_tabHistory.isEmpty || _tabHistory.last != _currentIndex)) {
        _tabHistory.add(_currentIndex);
        if (_tabHistory.length > _maxTabHistoryEntries) {
          _tabHistory.removeAt(0);
        }
      }
      _currentIndex = index;
    });
    UsageMetrics.tab(index);
    if (index == 2) {
      context.read<SplitProvider>().loadGroups(isBackgroundRefresh: true);
    }
  }

  void _handleBackNavigation(FamilyAppScope? scope) {
    if (_currentIndex == 1 && _analyticsNavController.pop()) {
      return;
    }
    if (scope?.selectedMember != null) {
      unawaited(scope!.selectMember(null));
      return;
    }
    while (_tabHistory.isNotEmpty) {
      final previousTab = _tabHistory.removeLast();
      if (previousTab != _currentIndex) {
        _selectTab(previousTab, recordHistory: false);
        return;
      }
    }
    if (_currentIndex != 0) {
      _selectTab(0, recordHistory: false);
    }
  }

  Widget _buildOverspendBanner(BuildContext context) {
    return Consumer2<BudgetProvider, ExpenseProvider>(
      builder: (context, budgetProv, expenseProv, _) {
        final category = budgetProv.recentOverspendCategory;
        if (category == null) return const SizedBox.shrink();

        final progress = budgetProv.getOverspentBudgets(expenseProv.expenses)
            .where((p) => p.category == category)
            .firstOrNull;
        if (progress == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            budgetProv.clearRecentWarning();
          });
          return const SizedBox.shrink();
        }

        return BudgetAlertBanner(
          category: progress.category,
          excess: -progress.remaining,
          onDismiss: () => budgetProv.clearRecentWarning(),
          onViewBudgets: () {
            budgetProv.clearRecentWarning();
            _openPlanTab(0);
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final useWebRail = Responsive.useWebRail(context);
    final homeLoading = context.select<ExpenseProvider, bool>(
      (provider) => provider.isLoading && provider.expenses.isEmpty,
    );
    final familyScope = context.watch<FamilyAppScope?>();
    final canNavigateBack =
        (_currentIndex == 1 && _analyticsNavController.canPop) ||
        familyScope?.selectedMember != null ||
        _tabHistory.isNotEmpty ||
        _currentIndex != 0;

    final Widget shell;
    if (useWebRail) {
      final isDesktop = Responsive.isDesktop(context);
      shell = Scaffold(
        backgroundColor: AppPalette.adapt(
          context,
          AppColors.background,
          AppColorRole.background,
        ),
        body: SafeArea(
          child: Row(
            children: [
              _buildWebSidebar(context, expanded: isDesktop),
              Expanded(
                child: Column(
                  children: [
                    _buildDesktopTopBar(context),
                    ResponsiveCenter(
                      maxWidth: AppBreakpoints.contentMaxWidth,
                      child: _buildOverspendBanner(context),
                    ),
                    Expanded(
                      child: AppPageTransition(
                        identity: _currentIndex,
                        child: _screens[_currentIndex],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      shell = Scaffold(
        // Reserve the whole dock, including the raised add button and system inset.
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              if (_currentIndex != 1) ...[
                _buildTopAppBar(context),
                _buildOverspendBanner(context),
              ],
              Expanded(
                child: AppPageTransition(
                  key: const ValueKey('mobile-tab-content'),
                  identity: _currentIndex,
                      child: _currentIndex == 1
                          ? AnalyticsScreen(
                              viewModeNotifier: _analyticsViewMode,
                              navigationController: _analyticsNavController,
                              scrollHeader: Column(
                                children: [
                                  _buildTopAppBar(context),
                                  _buildOverspendBanner(context),
                                ],
                              ),
                            )
                          : _screens[_currentIndex],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          maintainBottomViewPadding: true,
          child: _buildCustomBottomNav(context),
        ),
      );
    }

    return PopScope(
      canPop: !canNavigateBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _handleBackNavigation(familyScope);
        }
      },
      child: TourGate(
        enabled: _tourReady,
        child: Walkthrough(
          _currentIndex == 0 && !homeLoading
              ? (familyScope?.active == true ? 'family' : 'home')
              : null,
          child: shell,
        ),
      ),
    );
  }

  Widget _buildWebSidebar(BuildContext context, {required bool expanded}) {
    final sectionItems = const [
      (0, Icons.home_outlined, Icons.home_rounded, 'Home'),
      (
        1,
        Icons.insert_chart_outlined_rounded,
        Icons.insert_chart_rounded,
        'Analytics',
      ),
      (2, Icons.group_outlined, Icons.group_rounded, 'Split'),
      (
        3,
        Icons.account_balance_wallet_outlined,
        Icons.account_balance_wallet_rounded,
        'Plan',
      ),
    ];

    return Container(
      width: expanded ? 236 : 82,
      decoration: BoxDecoration(
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        border: Border(
          right: BorderSide(
            color: AppPalette.adapt(
              context,
              Color(0xFFE2E8F0),
              AppColorRole.border,
            ),
            width: 1,
          ),
        ),
      ),
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              expanded ? 20 : 12,
              18,
              expanded ? 20 : 12,
              14,
            ),
            child: Row(
              mainAxisAlignment:
                  expanded ? MainAxisAlignment.start : MainAxisAlignment.center,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.asset(
                    Theme.of(context).brightness == Brightness.dark
                        ? 'screen/logos/logo_dark.png'
                        : 'screen/logos/logo.png',
                    width: 34,
                    height: 34,
                    fit: BoxFit.contain,
                  ),
                ),
                if (expanded) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'ExpenCircle',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: AppPalette.adapt(
                          context,
                          AppColors.textPrimary,
                          AppColorRole.text,
                        ),
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: expanded ? 16 : 12,
              vertical: 6,
            ),
            child:
                expanded
                    ? SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: TourTip(1, 'Add a transaction', 'Log an expense or income. You can add several entries at once.', child: ElevatedButton.icon(
                        key: const ValueKey('main-add-transaction'),
                        onPressed: () => _openAddExpenseSheet(context),
                        icon: const Icon(
                          Icons.add_rounded,
                          size: 20,
                          color: Colors.white,
                        ),
                        label: const Text(
                          'New Transaction',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      )),
                    )
                    : Tooltip(
                      message: 'New Transaction',
                      child: TourTip(1, 'Add a transaction', 'Log an expense or income. You can add several entries at once.', child: InkWell(
                        key: const ValueKey('main-add-transaction'),
                        onTap: () => _openAddExpenseSheet(context),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          width: 48,
                          height: 46,
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.add_rounded,
                            color: Colors.white,
                            size: 24,
                          ),
                        ),
                      )),
                    ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: ListView(
              padding: EdgeInsets.symmetric(horizontal: expanded ? 12 : 10),
              children: [
                if (expanded)
                  Padding(
                    padding: EdgeInsets.fromLTRB(10, 6, 10, 6),
                    child: Text(
                      'WORKSPACE',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
                        color: AppPalette.adapt(
                          context,
                          AppColors.textMuted,
                          AppColorRole.muted,
                        ),
                      ),
                    ),
                  ),
                for (final item in sectionItems)
                  _buildSidebarTile(
                    expanded: expanded,
                    selected: _currentIndex == item.$1,
                    icon: _currentIndex == item.$1 ? item.$3 : item.$2,
                    label: item.$4,
                    onTap: () => _selectTab(item.$1),
                  ),
                const SizedBox(height: 12),
                Divider(
                  height: 1,
                  color: AppPalette.adapt(
                    context,
                    Color(0xFFF1F5F9),
                    AppColorRole.subtle,
                  ),
                ),
                const SizedBox(height: 12),
                if (expanded)
                  Padding(
                    padding: EdgeInsets.fromLTRB(10, 2, 10, 6),
                    child: Text(
                      'TOOLS',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
                        color: AppPalette.adapt(
                          context,
                          AppColors.textMuted,
                          AppColorRole.muted,
                        ),
                      ),
                    ),
                  ),
                _buildSidebarTile(
                  expanded: expanded,
                  selected: false,
                  icon: Icons.search_rounded,
                  label: 'Search & Filter',
                  onTap:
                      () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const SearchScreen()),
                      ),
                ),
                _buildSidebarTile(
                  expanded: expanded,
                  selected: false,
                  icon: Icons.settings_outlined,
                  label: 'Settings',
                  onTap:
                      () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const SettingsScreen(),
                        ),
                      ),
                ),
                if (kIsWeb)
                  _buildSidebarTile(
                    expanded: expanded,
                    selected: false,
                    icon: Icons.workspace_premium_outlined,
                    label: 'Membership',
                    onTap: () => MembershipAccess.open(context),
                  ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.all(expanded ? 14 : 10),
            child: InkWell(
              onTap:
                  () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  ),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: expanded ? 10 : 6,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppPalette.adapt(
                    context,
                    const Color(0xFFF8FAFC),
                    AppColorRole.subtle,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppPalette.adapt(
                      context,
                      const Color(0xFFE2E8F0),
                      AppColorRole.subtle,
                    ),
                  ),
                ),
                child: Row(
                  mainAxisAlignment:
                      expanded
                          ? MainAxisAlignment.start
                          : MainAxisAlignment.center,
                  children: [
                    const UserProfileAvatar(size: 32),
                    if (expanded) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Profile & Account',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppPalette.adapt(
                              context,
                              AppColors.textPrimary,
                              AppColorRole.text,
                            ),
                          ),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: AppPalette.adapt(
                          context,
                          AppColors.textMuted,
                          AppColorRole.muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebarTile({
    required bool expanded,
    required bool selected,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    final child = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: EdgeInsets.symmetric(
          horizontal: expanded ? 12 : 0,
          vertical: 11,
        ),
        decoration: BoxDecoration(
          color:
              selected
                  ? AppPalette.adapt(
                    context,
                    AppColors.primaryLight,
                    AppColorRole.accentFill,
                  )
                  : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment:
              expanded ? MainAxisAlignment.start : MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 21,
              color:
                  selected
                      ? AppPalette.adapt(
                        context,
                        AppColors.primary,
                        AppColorRole.accent,
                      )
                      : AppPalette.adapt(
                        context,
                        AppColors.textSecondary,
                        AppColorRole.secondaryText,
                      ),
            ),
            if (expanded) ...[
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color:
                        selected
                            ? AppPalette.adapt(
                              context,
                              AppColors.primaryDark,
                              AppColorRole.accent,
                            )
                            : AppPalette.adapt(
                              context,
                              AppColors.textSecondary,
                              AppColorRole.secondaryText,
                            ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
    return expanded ? child : Tooltip(message: label, child: child);
  }

  Widget _buildDesktopTopBar(BuildContext context) {
    final titles = [
      'Home Overview',
      'Analytics & Ledger',
      'Split Expenses',
      'Budgets & Bills',
    ];
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        border: Border(
          bottom: BorderSide(
            color: AppPalette.adapt(
              context,
              Color(0xFFE2E8F0),
              AppColorRole.border,
            ),
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${titles[_currentIndex]}${context.watch<FamilyAppScope>().active ? ' · Family' : ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppPalette.adapt(
                  context,
                  AppColors.textPrimary,
                  AppColorRole.text,
                ),
                letterSpacing: -0.3,
              ),
            ),
          ),
          IconButton(
            onPressed: () {
              Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const SearchScreen()));
            },
            icon: Icon(
              Icons.search_rounded,
              color: AppPalette.adapt(
                context,
                AppColors.textSecondary,
                AppColorRole.secondaryText,
              ),
              size: 22,
            ),
            tooltip: 'Search & Filter',
          ),
          _buildNotificationBell(context),
          const SizedBox(width: 8),
          UserProfileAvatar(
            size: 32,
            onTap: () {
              Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const SettingsScreen()));
            },
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationBell(BuildContext context) {
    return ListenableBuilder(
      listenable: AnnouncementService.instance,
      builder: (context, _) {
        final remProvider = context.watch<ReminderProvider>();
        final budgetProvider = context.watch<BudgetProvider>();
        final expenseProvider = context.watch<ExpenseProvider>();
        final badgeCount = NotificationsScreen.computeBadgeCount(
          reminderProvider: remProvider,
          budgetProvider: budgetProvider,
          expenseProvider: expenseProvider,
          announcementService: AnnouncementService.instance,
        );

        return IconButton(
          tooltip: 'Notifications & Alerts',
          onPressed: () {
            NotificationsScreen.show(
              context,
              onNavigateRoute: _handleNotificationRoute,
            );
          },
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(
                Icons.notifications_outlined,
                color: AppPalette.adapt(
                  context,
                  AppColors.textSecondary,
                  AppColorRole.secondaryText,
                ),
                size: 24,
              ),
              if (badgeCount > 0)
                Positioned(
                  top: -2,
                  right: -3,
                  child: Container(
                    padding: const EdgeInsets.all(3.5),
                    decoration: const BoxDecoration(
                      color: AppColors.error,
                      shape: BoxShape.circle,
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 16,
                      minHeight: 16,
                    ),
                    child: Text(
                      badgeCount > 9 ? '9+' : '$badgeCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        height: 1.0,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTopAppBar(BuildContext context) {
    final isFamily = context.watch<FamilyAppScope>().active;
    final compactTitle = ReadingLayout.tight(context, MediaQuery.sizeOf(context).width - 206, 119);
    final sectionTitle = switch (_currentIndex) {
      1 => 'Analytics',
      2 => 'Split',
      3 => 'Plan',
      _ => compactTitle ? 'Home' : null,
    };

    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AppPalette.of(context).surface.withValues(
          alpha: MediaQuery.highContrastOf(context) ? 1 : .92,
        ),
        border: Border(
          bottom: BorderSide(
            color: AppPalette.adapt(
              context,
              Color(0x0D000000),
              AppColorRole.border,
            ),
            width: 1,
          ),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 8,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Image.asset(
                    Theme.of(context).brightness == Brightness.dark
                        ? 'screen/logos/logo_dark.png'
                        : 'screen/logos/logo.png',
                    width: 28,
                    height: 28,
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(width: 6),
                if (!compactTitle) Text(
                  'ExpenCircle',
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppPalette.adapt(
                      context,
                      AppColors.textPrimary,
                      AppColorRole.text,
                    ),
                    letterSpacing: -0.4,
                  ),
                ),
                if (sectionTitle != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    width: 1,
                    height: 16,
                    color: AppPalette.adapt(
                      context,
                      AppColors.outlineVariant,
                      AppColorRole.outline,
                    ).withValues(alpha: 0.5),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          sectionTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            height: 1.15,
                            fontWeight: FontWeight.w700,
                            color: AppPalette.adapt(
                              context,
                              AppColors.primary,
                              AppColorRole.accent,
                            ),
                            letterSpacing: -0.3,
                          ),
                        ),
                        if (isFamily)
                          Text(
                            'Family',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              height: 1.1,
                              fontWeight: FontWeight.w700,
                              color: AppPalette.adapt(
                                context,
                                AppColors.textMuted,
                                AppColorRole.muted,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 40, height: 40),
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SearchScreen()),
                  );
                },
                icon: Icon(
                  Icons.search_rounded,
                  color: AppPalette.adapt(
                    context,
                    AppColors.textSecondary,
                    AppColorRole.secondaryText,
                  ),
                  size: 24,
                ),
                tooltip: 'Search & Filter',
              ),
              ListenableBuilder(
                listenable: AnnouncementService.instance,
                builder: (context, _) {
                  final remProvider = context.watch<ReminderProvider>();
                  final budgetProvider = context.watch<BudgetProvider>();
                  final expenseProvider = context.watch<ExpenseProvider>();
                  final badgeCount = NotificationsScreen.computeBadgeCount(
                    reminderProvider: remProvider,
                    budgetProvider: budgetProvider,
                    expenseProvider: expenseProvider,
                    announcementService: AnnouncementService.instance,
                  );

                  return IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 40,
                      height: 40,
                    ),
                    style: IconButton.styleFrom(
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    tooltip: 'Notifications & Alerts',
                    onPressed: () {
                      NotificationsScreen.show(
                        context,
                        onNavigateRoute: _handleNotificationRoute,
                      );
                    },
                    icon: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Icon(
                          Icons.notifications_outlined,
                          color: AppPalette.adapt(
                            context,
                            AppColors.textSecondary,
                            AppColorRole.secondaryText,
                          ),
                          size: 24,
                        ),
                        if (badgeCount > 0)
                          Positioned(
                            top: -2,
                            right: -3,
                            child: Container(
                              padding: const EdgeInsets.all(3.5),
                              decoration: const BoxDecoration(
                                color: AppColors.error,
                                shape: BoxShape.circle,
                              ),
                              constraints: const BoxConstraints(
                                minWidth: 16,
                                minHeight: 16,
                              ),
                              child: Text(
                                badgeCount > 9 ? '9+' : '$badgeCount',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  height: 1.0,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(width: 4),
              UserProfileAvatar(
                size: 34,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  bool _compactDock(BuildContext context) =>
      ReadingLayout.tight(context, MediaQuery.sizeOf(context).width - 90, 246);

  Widget _buildCustomBottomNav(BuildContext context) {
    final compact = _compactDock(context);
    return Container(
      height: compact ? 88 : 98,
      padding: const EdgeInsets.only(left: 18, right: 18, bottom: 14),
      child: Stack(
        alignment: Alignment.bottomCenter,
        clipBehavior: Clip.none,
        children: [
          AppGlass(
            radius: 30,
            child: Container(
              height: compact ? 56 : 66,
              decoration: BoxDecoration(
                color: AppPalette.of(context).surface.withValues(
                  alpha: MediaQuery.highContrastOf(context) ? 1 : .9,
                ),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(
                  color: AppPalette.of(context).border.withValues(alpha: .9),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildNavItem(0, Icons.home_outlined, 'Home'),
                  _buildNavItem(
                    1,
                    Icons.insert_chart_outlined_rounded,
                    'Analytics',
                  ),
                  const SizedBox(width: 54),
                  _buildNavItem(2, Icons.group_outlined, 'Split'),
                  _buildNavItem(
                    3,
                    Icons.account_balance_wallet_outlined,
                    'Plan',
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            top: 0,
            child: AppPress(
              child: TourTip(1, 'Add a transaction', 'Tap + to log an expense or income. You can add several entries at once.', circle: true, child: GestureDetector(
                key: const ValueKey('main-add-transaction'),
                onTap: () => _openAddExpenseSheet(context),
                child: Semantics(
                  button: true,
                  label: 'Add transaction',
                  child: Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors:
                            AppPalette.of(context).isDark
                                ? const [Color(0xFFD1E19D), Color(0xFFB4C87C)]
                                : const [
                                  Color(0xFF68762C),
                                  AppColors.primaryDark,
                                ],
                      ),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppPalette.of(context).surface,
                        width: 3,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x29414C1B),
                          blurRadius: 16,
                          offset: Offset(0, 5),
                        ),
                      ],
                    ),
                    child: Icon(
                      Icons.add_rounded,
                      color: Theme.of(context).colorScheme.onPrimary,
                      size: 28,
                    ),
                  ),
                ),
              )),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavItem(int index, IconData icon, String label) {
    final selected = _currentIndex == index;
    final compact = _compactDock(context);
    return Expanded(child: Tooltip(message: label, excludeFromSemantics: true, child: AppPress(
      child: Semantics(
        selected: selected,
        label: compact ? label : null,
        child: InkWell(
          onTap: () => _selectTab(index),
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: compact ? 0 : 4, vertical: compact ? 10 : 5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: AppMotion.duration(context),
                  curve: AppMotion.curve,
                  width: 43,
                  height: 29,
                  decoration: BoxDecoration(
                    color:
                        selected
                            ? AppPalette.adapt(
                              context,
                              AppColors.primaryLight,
                              AppColorRole.accentFill,
                            )
                            : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    icon,
                    size: 21,
                    color:
                        selected
                            ? AppPalette.adapt(
                              context,
                              AppColors.primary,
                              AppColorRole.accent,
                            )
                            : AppPalette.adapt(
                              context,
                              AppColors.textMuted,
                              AppColorRole.muted,
                            ),
                  ),
                ),
                if (!compact) const SizedBox(height: 3),
                if (!compact) AnimatedDefaultTextStyle(
                  duration: AppMotion.duration(context),
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 10,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color:
                        selected
                            ? AppPalette.adapt(
                              context,
                              AppColors.primary,
                              AppColorRole.accent,
                            )
                            : AppPalette.adapt(
                              context,
                              AppColors.textMuted,
                              AppColorRole.muted,
                            ),
                  ),
                  child: Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.fade,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    )));
  }
}
