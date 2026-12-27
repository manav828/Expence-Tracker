import '../widgets/usage_consent_tile.dart';
import 'package:expense_tracker/services/usage_metrics.dart';
import 'package:expense_tracker/widgets/walkthrough.dart';
import '../widgets/play_account_controls.dart';
import '../widgets/settings_heading.dart';
import '../widgets/gmail_tile.dart';
import '../widgets/feedback_dialog.dart';
import 'package:expense_tracker/core/theme/app_palette.dart';
import 'dart:convert';
import '../services/membership_access.dart';
import '../services/mobile_ads_service.dart';
import 'package:flutter/material.dart';
import '../core/utils/responsive.dart';
import '../widgets/common/responsive_layout.dart';
import 'package:provider/provider.dart';
import '../services/auth_service.dart';
import '../utils/session_manager.dart';
import '../services/app_permission_service.dart';
import '../services/cloudflare_r2_service.dart';
import '../services/file_picker_stub.dart';
import '../services/storage_preference_service.dart';
import '../providers/expense_provider.dart';
import '../widgets/category_payment_manager_sheet.dart';
import '../widgets/storage_choice_dialog.dart';
import '../services/personal_cloud_access.dart';
import '../widgets/export_data_sheet.dart';
import '../widgets/legal_sheets.dart';
import '../widgets/user_profile_avatar.dart';
import 'payment_history_screen.dart';
import 'family_invitations_screen.dart';
import '../services/family_finance.dart';
import '../core/theme/app_colors.dart';
import '../widgets/appearance_picker.dart';
import '../widgets/family_member_controls.dart';
import '../widgets/daily_check_in_tile.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  late Future<(ProfilePlan?, bool)> _membership = _loadMembership();

  Future<bool> _ownsFamilyPlan() async {
    try {
      return (await familyInviteAction('status'))['active'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<(ProfilePlan?, bool)> _loadMembership() async {
    if (!AuthService.instance.isAuthenticated) return (null, false);
    final plan = MembershipAccess.profilePlan();
    final ownsFamilyPlan = _ownsFamilyPlan();
    return (await plan, await ownsFamilyPlan);
  }

  void _refreshMembership() {
    if (mounted) {
      setState(() {
        _membership = _loadMembership();
      });
    }
  }

  @override
  void initState() {
    super.initState();
    UsageMetrics.record(UsageEvent.settings);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshMembership();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _membership,
    builder: (context, snapshot) {
      final (plan, ownsFamilyPlan) = snapshot.data ?? (null, false);
      return _buildSettings(context, plan, ownsFamilyPlan);
    },
  );

  Widget _buildSettings(
    BuildContext context,
    ProfilePlan? plan,
    bool ownsFamilyPlan,
  ) {
    return Walkthrough('settings', child: Scaffold(
      backgroundColor: AppPalette.adapt(
        context,
        const Color(0xFFFAF3EB),
        AppColorRole.background,
      ),
      appBar: AppBar(
        backgroundColor: AppPalette.adapt(
          context,
          Colors.white,
          AppColorRole.surface,
        ),
        elevation: 0,
        centerTitle: false,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 20,
            color: AppPalette.adapt(
              context,
              Color(0xFF212510),
              AppColorRole.text,
            ),
          ),
          onPressed: () => Navigator.of(context).pop(),
          tooltip: 'Back',
        ),
        title: Text(
          'Profile & Settings',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppPalette.adapt(
              context,
              Color(0xFF212510),
              AppColorRole.text,
            ),
            letterSpacing: -0.3,
          ),
        ),
      ),
      body: ListView(
        padding: Responsive.pagePadding(
          context,
          bottomMobile: 40,
          bottomWeb: 40,
        ),
        children: [
          ResponsiveCenter(
            maxWidth: 780,
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (Responsive.isDesktop(context)) const SizedBox(height: 20),
                TourTip(1, 'Your account', 'Check your profile here. Membership and payment history are available below.', child: _buildUserProfileHeader(context, plan)),
                const SizedBox(height: 20),

                // Section Title
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    'PREFERENCES & DATA',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF6D7A72),
                        AppColorRole.muted,
                      ),
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                const SizedBox(height: 8),

                Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: AppPalette.adapt(
                        context,
                        Color(0xFFE2E8F0),
                        AppColorRole.border,
                      ),
                    ),
                  ),
                  child: Column(
                    children: [
                      if (TourHistory.enabled) ...[
                        ListTile(
                          key: const ValueKey('replay-walkthroughs'),
                          leading: const Icon(Icons.tour_outlined),
                          title: const Text(
                            'Replay walkthroughs',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          trailing: const Icon(Icons.replay_rounded),
                          onTap: () => TourHistory.replay(context),
                        ),
                        const Divider(height: 1, indent: 56),
                      ],
                      TourTip(2, 'Make it yours', 'Choose the appearance you prefer. You can change it any time.', child: const AppearanceTile()),
                      const FamilyIndividualSharingTile(),
                      TourTip(3, 'Daily check-in', 'Set a reminder to log anything you missed during the day.', child: const DailyCheckInTile()),
                      TourTip(4, 'Bank email alerts', 'Choose whether to connect Gmail for automatic detection of supported bank alerts.', child: const GmailTile()),
                      const BankSmsAccessTile(),
                      if (plan != ProfilePlan.family)
                        ListenableBuilder(
                          listenable: FamilyFinance.instance,
                          builder:
                              (context, _) =>
                                  FamilyFinance.instance.requiresCloud
                                      ? const SizedBox.shrink()
                                      : const Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Divider(height: 1, indent: 56),
                                          _StorageModeTile(),
                                        ],
                                      ),
                        ),
                      const Divider(height: 1, indent: 56),
                      ListTile(
                        leading: Icon(
                          Icons.account_circle_outlined,
                          color: AppPalette.adapt(
                            context,
                            AppColors.primary,
                            AppColorRole.accent,
                          ),
                        ),
                        title: const Text(
                          'Membership',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () async {
                          await MembershipAccess.open(context);
                          _refreshMembership();
                        },
                      ),
                      const Divider(height: 1, indent: 56),
                      ListTile(
                        leading: Icon(
                          Icons.receipt_long_outlined,
                          color: AppPalette.adapt(
                            context,
                            AppColors.primary,
                            AppColorRole.accent,
                          ),
                        ),
                        title: const Text(
                          'Payment History',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const PaymentHistoryScreen(),
                            ),
                          );
                        },
                      ),
                      if (ownsFamilyPlan) ...[
                        const Divider(height: 1, indent: 56),
                        ListTile(
                          leading: Icon(
                            Icons.group_add_outlined,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          title: const Text(
                            'Invite family members',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () async {
                            await Navigator.of(context).push<void>(
                              MaterialPageRoute(
                                builder: (_) => const FamilyInvitationsScreen(),
                              ),
                            );
                            _refreshMembership();
                          },
                        ),
                      ],
                      const Divider(height: 1, indent: 56),
                      TourTip(5, 'Customise your lists', 'Manage spending categories, income categories and payment methods. Hide options you no longer use.', child: ListTile(
                        leading: Icon(
                          Icons.category_outlined,
                          color: AppPalette.adapt(
                            context,
                            AppColors.primary,
                            AppColorRole.accent,
                          ),
                        ),
                        title: const Text(
                          'Categories & Payment Methods',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () {
                          showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            backgroundColor: Colors.transparent,
                            builder: (_) => const CategoryPaymentManagerSheet(),
                          );
                        },
                      )),
                      const Divider(height: 1, indent: 56),
                      ListTile(
                        leading: Icon(
                          Icons.file_download_outlined,
                          color: AppPalette.adapt(
                            context,
                            Color(0xFF426F8C),
                            AppColorRole.secondary,
                          ),
                        ),
                        title: const Text(
                          'Export Ledger Data',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () {
                          showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            backgroundColor: Colors.transparent,
                            builder: (_) => const ExportDataSheet(),
                          );
                        },
                      ),
                      const Divider(height: 1, indent: 56),
                      ListTile(
                        leading: const Icon(
                          Icons.currency_exchange,
                          color: Color(0xFF587986),
                        ),
                        title: const Text(
                          'Currency & Formatting',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _showCurrencyDialog(context),
                      ),
                      const Divider(height: 1, indent: 56),
                      ListTile(
                        leading: Icon(
                          Icons.delete_sweep_outlined,
                          color: AppPalette.adapt(
                            context,
                            Color(0xFFA63832),
                            AppColorRole.danger,
                          ),
                        ),
                        title: Text(
                          'Clear All Expenses',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppPalette.adapt(
                              context,
                              Color(0xFFA63832),
                              AppColorRole.danger,
                            ),
                          ),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () async {
                          final confirm = await showDialog<bool>(
                            context: context,
                            builder:
                                (ctx) => AlertDialog(
                                  backgroundColor: AppPalette.adapt(
                                    context,
                                    Colors.white,
                                    AppColorRole.surface,
                                  ),
                                  title: const Text('Clear All Expenses?'),
                                  content: const Text(
                                    'This will permanently delete all recorded transactions from the ledger. This action cannot be undone.',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed:
                                          () => Navigator.pop(ctx, false),
                                      child: const Text('Cancel'),
                                    ),
                                    TextButton(
                                      onPressed: () => Navigator.pop(ctx, true),
                                      child: Text(
                                        'Clear All',
                                        style: TextStyle(
                                          color: AppPalette.adapt(
                                            context,
                                            Color(0xFFA63832),
                                            AppColorRole.danger,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                          );
                          if (confirm == true && context.mounted) {
                            final messenger = ScaffoldMessenger.of(context);
                            await Provider.of<ExpenseProvider>(
                              context,
                              listen: false,
                            ).clearAll();
                            messenger.showSnackBar(
                              const SnackBar(
                                content: Text('All expenses cleared'),
                              ),
                            );
                          }
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Legal & About Section
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    'LEGAL & ACCOUNT',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF6D7A72),
                        AppColorRole.muted,
                      ),
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                const SizedBox(height: 8),

                Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: AppPalette.adapt(
                        context,
                        Color(0xFFE2E8F0),
                        AppColorRole.border,
                      ),
                    ),
                  ),
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.feedback_outlined),
                        title: const SettingsHeading(
                          'Send feedback',
                          'Report an issue or suggest a feature',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () async {
                          final sent = await showDialog<bool>(
                            context: context,
                            barrierDismissible: false,
                            builder: (_) => const FeedbackDialog(),
                          );
                          if (sent == true && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Thanks for your feedback.')),
                            );
                          }
                        },
                      ),
                      if (UsageMetrics.available) const UsageConsentTile(),
                      ListTile(
                        leading: Icon(
                          Icons.privacy_tip_outlined,
                          color: AppPalette.adapt(
                            context,
                            AppColors.primary,
                            AppColorRole.accent,
                          ),
                        ),
                        title: const Text(
                          'Privacy Policy',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => LegalSheets.showPrivacyPolicy(context),
                      ),
                      if (MobileAdsService.instance.isEnabled)
                        ValueListenableBuilder<bool>(
                          valueListenable:
                              MobileAdsService.instance.privacyOptionsRequired,
                          builder: (context, required, _) {
                            if (!required) return const SizedBox.shrink();
                            return ListTile(
                              leading: Icon(
                                Icons.shield_outlined,
                                color: AppPalette.adapt(
                                  context,
                                  AppColors.primary,
                                  AppColorRole.accent,
                                ),
                              ),
                              title: const Text('Ad privacy choices', style: TextStyle(fontWeight: FontWeight.w700)),
                              onTap: () async {
                                final opened =
                                    await MobileAdsService.instance
                                        .showPrivacyOptions();
                                if (!opened && context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Couldn’t open ad privacy choices. Try again.',
                                      ),
                                    ),
                                  );
                                }
                              },
                            );
                          },
                        ),
                      const Divider(height: 1, indent: 56),
                      ListTile(
                        leading: Icon(
                          Icons.description_outlined,
                          color: AppPalette.adapt(
                            context,
                            Color(0xFF426F8C),
                            AppColorRole.secondary,
                          ),
                        ),
                        title: const Text(
                          'Terms of Service',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => LegalSheets.showTermsOfService(context),
                      ),
                      const DeleteAccountTile(),
                      const Divider(height: 1, indent: 56),
                      ListTile(
                        leading: const Icon(
                          Icons.logout_rounded,
                          color: Color(0xFFF43F5E),
                        ),
                        title: Text(
                          AuthService.instance.isAuthenticated
                              ? 'Sign Out'
                              : 'Sign In / Exit Guest Mode',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFF43F5E),
                          ),
                        ),
                        trailing: const Icon(
                          Icons.chevron_right,
                          color: Color(0xFFF43F5E),
                        ),
                        onTap: () async {
                          final navigator = Navigator.of(
                            context,
                            rootNavigator: true,
                          );
                          SessionManager.clearAllProviders(context);
                          await AuthService.instance.signOut();
                          if (navigator.mounted) {
                            navigator.pushNamedAndRemoveUntil(
                              '/login',
                              (route) => false,
                            );
                          }
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),
                Center(
                  child: Column(
                    children: [
                      Image.asset(
                        Theme.of(context).brightness == Brightness.dark
                            ? 'screen/logos/logo_dark.png'
                            : 'screen/logos/logo.png',
                        width: 42,
                        height: 42,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'ExpenCircle',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          color: AppPalette.adapt(
                            context,
                            Color(0xFF212510),
                            AppColorRole.text,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Version 1.0.2',
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xFF9CA3AF),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ));
  }

  Widget _buildUserProfileHeader(BuildContext context, ProfilePlan? plan) {
    final auth = AuthService.instance;
    final isGuest = !auth.isAuthenticated;
    final scheme = Theme.of(context).colorScheme;
    final planColor = switch (plan) {
      ProfilePlan.family =>
        scheme.brightness == Brightness.dark
            ? const Color(0xFFE9BE76)
            : const Color(0xFF865A19),
      ProfilePlan.personal || ProfilePlan.trial => scheme.primary,
      ProfilePlan.free || null => scheme.onSurfaceVariant,
    };

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppPalette.adapt(
            context,
            const Color(0xFFE2E8F0),
            AppColorRole.subtle,
          ),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A0F172A),
            blurRadius: 12,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: plan == null ? scheme.outlineVariant : planColor,
                    width: 2,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: UserProfileAvatar(
                    size: 50,
                    showBorder: false,
                    onTap: () => _showEditProfileDialog(context),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ValueListenableBuilder<String>(
                      valueListenable: auth.userNameNotifier,
                      builder: (context, currentName, _) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Text(
                                currentName,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  height: 1.15,
                                  color: AppPalette.adapt(
                                    context,
                                    Color(0xFF212510),
                                    AppColorRole.text,
                                  ),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Tooltip(
                              message: 'Edit Profile',
                              child: InkWell(
                                onTap: () => _showEditProfileDialog(context),
                                borderRadius: BorderRadius.circular(8),
                                child: Padding(
                                  padding: EdgeInsets.all(4),
                                  child: Icon(
                                    Icons.edit_outlined,
                                    size: 18,
                                    color: AppPalette.adapt(
                                      context,
                                      AppColors.primary,
                                      AppColorRole.accent,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 2),
                    Text(
                      auth.userEmail,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.2,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF6D7A72),
                          AppColorRole.muted,
                        ),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (plan != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        plan.label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: planColor,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (isGuest) ...[
            const SizedBox(height: 14),
            const Divider(height: 1),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 40,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.of(
                    context,
                    rootNavigator: true,
                  ).pushNamedAndRemoveUntil('/login', (route) => false);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  iconColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                icon: const Icon(Icons.login, size: 18, color: Colors.white),
                label: const Text(
                  'Sign In / Create Account for Cloud Backup',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _showEditProfileDialog(BuildContext context) {
    final auth = AuthService.instance;
    final currentName =
        auth.userDisplayName == 'Guest User' ? '' : auth.userDisplayName;
    final controller = TextEditingController(text: currentName);
    PickedFileData? pickedPhoto;
    bool removeExistingPhoto = false;
    bool isSaving = false;

    showDialog(
      context: context,
      builder:
          (dialogCtx) => StatefulBuilder(
            builder: (innerCtx, setDialogState) {
              Future<void> handlePickPhoto(
                BuildContext pickerCtx, {
                required bool useCamera,
              }) async {
                if (!pickerCtx.mounted) return;
                final bool granted;
                if (useCamera) {
                  granted = await AppPermissionService.requestCameraPermission(
                    pickerCtx,
                    reason: 'take a profile photo',
                  );
                } else {
                  granted = await AppPermissionService.requestPhotosPermission(
                    pickerCtx,
                    reason: 'select a profile photo from your gallery',
                  );
                }
                if (!granted || !pickerCtx.mounted) return;

                final file = await pickImageFile(
                  useCamera: useCamera,
                  maxWidth: 512,
                  maxHeight: 512,
                  imageQuality: 85,
                );
                if (file != null && pickerCtx.mounted) {
                  setDialogState(() {
                    pickedPhoto = file;
                    removeExistingPhoto = false;
                  });
                }
              }

              Widget buildAvatarPreview() {
                if (pickedPhoto != null) {
                  return ClipOval(
                    child: Image.memory(
                      pickedPhoto!.bytes,
                      width: 78,
                      height: 78,
                      fit: BoxFit.cover,
                    ),
                  );
                }
                if (removeExistingPhoto ||
                    auth.userAvatarUrl == null ||
                    auth.userAvatarUrl!.isEmpty) {
                  return Container(
                    width: 78,
                    height: 78,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [AppColors.primary, AppColors.primaryDark],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      auth.userInitial,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 32,
                      ),
                    ),
                  );
                }
                return const UserProfileAvatar(size: 78, showBorder: false);
              }

              final hasAnyPhoto =
                  pickedPhoto != null ||
                  (!removeExistingPhoto &&
                      auth.userAvatarUrl != null &&
                      auth.userAvatarUrl!.isNotEmpty);

              return AlertDialog(
                backgroundColor: AppPalette.adapt(
                  context,
                  Colors.white,
                  AppColorRole.surface,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                title: Text(
                  'Edit Profile',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 18,
                    color: AppPalette.adapt(
                      context,
                      Color(0xFF212510),
                      AppColorRole.text,
                    ),
                  ),
                ),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Stack(
                        alignment: Alignment.bottomRight,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppPalette.adapt(
                                  context,
                                  AppColors.primaryBorder,
                                  AppColorRole.accentBorder,
                                ),
                                width: 2,
                              ),
                            ),
                            child: buildAvatarPreview(),
                          ),
                          InkWell(
                            onTap:
                                isSaving
                                    ? null
                                    : () => handlePickPhoto(
                                      innerCtx,
                                      useCamera: false,
                                    ),
                            customBorder: const CircleBorder(),
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: const BoxDecoration(
                                color: AppColors.primary,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.camera_alt_outlined,
                                size: 15,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          TextButton.icon(
                            onPressed:
                                isSaving
                                    ? null
                                    : () => handlePickPhoto(
                                      innerCtx,
                                      useCamera: false,
                                    ),
                            icon: Icon(
                              Icons.photo_library_outlined,
                              size: 16,
                              color: AppPalette.adapt(
                                context,
                                AppColors.primary,
                                AppColorRole.accent,
                              ),
                            ),
                            label: Text(
                              'Gallery',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppPalette.adapt(
                                  context,
                                  AppColors.primary,
                                  AppColorRole.accent,
                                ),
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed:
                                isSaving
                                    ? null
                                    : () => handlePickPhoto(
                                      innerCtx,
                                      useCamera: true,
                                    ),
                            icon: Icon(
                              Icons.camera_alt_outlined,
                              size: 16,
                              color: AppPalette.adapt(
                                context,
                                AppColors.primary,
                                AppColorRole.accent,
                              ),
                            ),
                            label: Text(
                              'Camera',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppPalette.adapt(
                                  context,
                                  AppColors.primary,
                                  AppColorRole.accent,
                                ),
                              ),
                            ),
                          ),
                          if (hasAnyPhoto)
                            TextButton.icon(
                              onPressed:
                                  isSaving
                                      ? null
                                      : () => setDialogState(() {
                                        pickedPhoto = null;
                                        removeExistingPhoto = true;
                                      }),
                              icon: Icon(
                                Icons.delete_outline,
                                size: 16,
                                color: AppPalette.adapt(
                                  context,
                                  Color(0xFFA63832),
                                  AppColorRole.danger,
                                ),
                              ),
                              label: Text(
                                'Remove',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppPalette.adapt(
                                    context,
                                    Color(0xFFA63832),
                                    AppColorRole.danger,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: controller,
                        textCapitalization: TextCapitalization.words,
                        decoration: InputDecoration(
                          labelText: 'Display Name',
                          hintText: 'e.g. Manav',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: AppColors.primary,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: isSaving ? null : () => Navigator.pop(dialogCtx),
                    child: Text(
                      'Cancel',
                      style: TextStyle(
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF6D7A72),
                          AppColorRole.muted,
                        ),
                      ),
                    ),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed:
                        isSaving
                            ? null
                            : () async {
                              setDialogState(() => isSaving = true);
                              final newName = controller.text.trim();
                              if (newName.isNotEmpty) {
                                await auth.updateDisplayName(newName);
                              }
                              if (removeExistingPhoto) {
                                await auth.updateProfilePhoto(null);
                              } else if (pickedPhoto != null) {
                                final uploadedUrl = await CloudflareR2Service
                                    .instance
                                    .uploadImage(
                                      bytes: pickedPhoto!.bytes,
                                      folder: 'avatars',
                                      extension: pickedPhoto!.extension,
                                    );
                                if (uploadedUrl != null) {
                                  await auth.updateProfilePhoto(uploadedUrl);
                                } else {
                                  final ext =
                                      pickedPhoto!.extension.toLowerCase();
                                  final mime =
                                      ext == 'png'
                                          ? 'image/png'
                                          : (ext == 'webp'
                                              ? 'image/webp'
                                              : 'image/jpeg');
                                  final dataUri =
                                      'data:$mime;base64,${base64Encode(pickedPhoto!.bytes)}';
                                  await auth.updateProfilePhoto(dataUri);
                                }
                              }
                              if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                            },
                    child:
                        isSaving
                            ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                            : const Text(
                              'Save',
                              style: TextStyle(color: Colors.white),
                            ),
                  ),
                ],
              );
            },
          ),
    );
  }

  void _showCurrencyDialog(BuildContext context) {
    showDialog(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Currency & Formatting'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                RadioListTile<String>(
                  value: 'INR',
                  groupValue: 'INR',
                  title: const Text('₹ INR (Indian Rupee)'),
                  subtitle: const Text('Default formatting: ₹ 1,234.00'),
                  onChanged: (_) => Navigator.pop(ctx),
                ),
                RadioListTile<String>(
                  value: 'USD',
                  groupValue: 'INR',
                  title: const Text('\$ USD (US Dollar)'),
                  onChanged: null,
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close'),
              ),
            ],
          ),
    );
  }
}

class _StorageModeTile extends StatefulWidget {
  const _StorageModeTile();
  @override
  State<_StorageModeTile> createState() => _StorageModeTileState();
}

class _StorageModeTileState extends State<_StorageModeTile> {
  StorageMode _mode = StorageMode.local;
  CloudBackupSchedule _schedule = CloudBackupSchedule.weekly;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final m = await StoragePreferenceService.getMode();
    final eligibility =
        m == StorageMode.cloud ? await PersonalCloudAccess.eligibility() : null;
    final sched = await StoragePreferenceService.getBackupSchedule();
    if (mounted) {
      setState(() {
        _mode =
            eligibility == CloudEligibility.paidPlanRequired
                ? StorageMode.local
                : m;
        _schedule = sched;
      });
    }
  }

  void _showStorageDialog(BuildContext context) async {
    await StorageChoiceDialog.showForChange(context);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final isCloud = _mode == StorageMode.cloud;
    final badgeText = isCloud ? 'Online Access • ${_schedule.shortLabel}' : 'This Device Only';
    return ListTile(
      leading: Icon(
        isCloud ? Icons.cloud_done_outlined : Icons.sd_storage_outlined,
        color:
            isCloud
                ? AppPalette.adapt(
                  context,
                  AppColors.primary,
                  AppColorRole.accent,
                )
                : AppPalette.adapt(
                  context,
                  const Color(0xFF426F8C),
                  AppColorRole.secondary,
                ),
      ),
      title: SettingsHeading('Expense Saving Options', 'Saving to: $badgeText'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _showStorageDialog(context),
    );
  }
}
