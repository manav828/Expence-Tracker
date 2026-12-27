import 'package:flutter/foundation.dart';
import 'package:expense_tracker/core/theme/app_palette.dart';
import '../services/family_finance.dart';
import '../services/personal_cloud_access.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../services/storage_preference_service.dart';
import '../services/auth_service.dart';
import '../providers/expense_provider.dart';
import '../core/theme/app_colors.dart';

class StorageChoiceDialog extends StatefulWidget {
  final bool isDismissible;
  final Future<bool> Function()? checkCloudAccess;
  final bool? familyRequiresCloud;

  const StorageChoiceDialog({
    super.key,
    this.isDismissible = false,
    this.checkCloudAccess,
    this.familyRequiresCloud,
  });

  static Future<void>? _initialPrompt;

  static Future<void> showIfNeeded(BuildContext context) =>
      _initialPrompt ??= _showInitialPrompt(context).whenComplete(() {
        _initialPrompt = null;
      });

  static Future<void> _showInitialPrompt(BuildContext context) async {
    await FamilyFinance.instance.discover();
    if (FamilyFinance.instance.requiresCloud) return;
    // Ask users who haven't explicitly selected a personal-expense storage mode yet.
    // Never auto-enable Cloud storage without explicit user consent.
    final hasChosen = await StoragePreferenceService.hasChosenMode();
    if (!hasChosen && context.mounted) {
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const StorageChoiceDialog(isDismissible: false),
      );
    }
  }

  static Future<void> showForChange(BuildContext context) async {
    if (FamilyFinance.instance.requiresCloud) return;
    await showDialog(
      context: context,
      barrierDismissible: true,
      builder: (_) => const StorageChoiceDialog(isDismissible: true),
    );
  }

  @override
  State<StorageChoiceDialog> createState() => _StorageChoiceDialogState();
}

class _StorageChoiceDialogState extends State<StorageChoiceDialog> {
  StorageMode _selectedMode = StorageMode.local;
  CloudBackupSchedule _selectedSchedule = CloudBackupSchedule.weekly;
  DateTime? _lastBackupAt;
  bool _isBackingUpNow = false;
  bool _isLoading = false;
  var _eligibility = CloudEligibility.unavailable;
  bool _checkingAccess = true;
  String? _error;
  bool get _cloudAllowed => _eligibility == CloudEligibility.allowed;
  bool get _familyRequiresRealTime =>
      widget.familyRequiresCloud ?? FamilyFinance.instance.contributing;
  CloudBackupSchedule get _effectiveSchedule =>
      _familyRequiresRealTime
          ? CloudBackupSchedule.onEveryChange
          : _selectedSchedule;

  Future<CloudEligibility> _checkCloudAccess() async {
    final check = widget.checkCloudAccess;
    if (check != null) {
      return await check()
          ? CloudEligibility.allowed
          : CloudEligibility.paidPlanRequired;
    }
    return PersonalCloudAccess.eligibility(refresh: true);
  }

  @override
  void initState() {
    super.initState();
    FamilyFinance.instance.addListener(_onFamilyChanged);
    _loadCurrent();
  }

  void _onFamilyChanged() {
    setState(() {
      if (_familyRequiresRealTime && _cloudAllowed) {
        _selectedMode = StorageMode.cloud;
        if (_error ==
            'Select Online Access to keep Family Finance up to date.') {
          _error = null;
        }
      }
    });
  }

  @override
  void dispose() {
    FamilyFinance.instance.removeListener(_onFamilyChanged);
    super.dispose();
  }

  Future<void> _loadCurrent() async {
    final eligibility = await _checkCloudAccess();
    final mode = await StoragePreferenceService.getMode();
    final schedule = await StoragePreferenceService.getBackupSchedule();
    final uid = AuthService.instance.currentUser?.id;
    final lastBackup =
        uid != null
            ? await StoragePreferenceService.getLastBackupAt(uid)
            : null;
    if (mounted) {
      setState(() {
        _eligibility = eligibility;
        _checkingAccess = false;
        _selectedMode =
            eligibility == CloudEligibility.paidPlanRequired
                ? StorageMode.local
                : (_familyRequiresRealTime &&
                    eligibility == CloudEligibility.allowed)
                ? StorageMode.cloud
                : mode;
        _selectedSchedule = schedule;
        _lastBackupAt = lastBackup;
      });
    }
  }

  Future<void> _handleBackupNow() async {
    final eligibility = await _checkCloudAccess();
    if (!mounted) return;
    if (eligibility != CloudEligibility.allowed) {
      setState(() => _eligibility = eligibility);
      _showError('Cloud access could not be verified. Try again.');
      return;
    }
    setState(() => _isBackingUpNow = true);
    try {
      await StoragePreferenceService.setMode(StorageMode.cloud);
      await StoragePreferenceService.setBackupSchedule(_effectiveSchedule);
      if (!mounted) return;
      final provider = Provider.of<ExpenseProvider>(context, listen: false);
      final synced = await provider.syncAndReconcileCloud();
      final uid = AuthService.instance.currentUser?.id;
      final updatedTime =
          uid != null
              ? await StoragePreferenceService.getLastBackupAt(uid)
              : DateTime.now();
      if (mounted) {
        setState(() {
          _lastBackupAt = updatedTime ?? DateTime.now();
          _isBackingUpNow = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              synced > 0
                  ? 'Backup complete ($synced ${synced == 1 ? 'change' : 'changes'} synced)!'
                  : 'Backup up to date!',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            backgroundColor: AppColors.primary,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isBackingUpNow = false);
        _showError('Backup could not finish. Try Back up now again.');
      }
    }
  }

  Future<void> _handleConfirm() async {
    if (_familyRequiresRealTime &&
        _cloudAllowed &&
        _selectedMode != StorageMode.cloud) {
      _showError('Select Online Access to keep Family Finance up to date.');
      return;
    }
    setState(() {
      _isLoading = true;
      _error = null;
    });

    final mode = _selectedMode;
    if (mode == StorageMode.cloud) {
      final eligibility = await _checkCloudAccess();
      if (!mounted) return;
      if (eligibility != CloudEligibility.allowed) {
        setState(() {
          _isLoading = false;
          _eligibility = eligibility;
        });
        _showError(
          eligibility == CloudEligibility.paidPlanRequired
              ? 'Cloud backup requires an active paid plan.'
              : 'Could not verify Cloud access. Try again.',
        );
        return;
      }
    }

    final schedule = _effectiveSchedule;
    final previousMode = await StoragePreferenceService.getMode();
    if (mode == StorageMode.cloud) {
      await StoragePreferenceService.setBackupSchedule(schedule);
    }
    await StoragePreferenceService.setMode(mode);
    if (!mounted) return;

    final provider = context.read<ExpenseProvider>();
    try {
      if (mode == StorageMode.cloud && previousMode != StorageMode.cloud) {
        await provider.syncAndReconcileCloud();
      } else {
        await provider.reloadForStorageMode();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showError(
        'Storage preference saved. The backup could not finish. Try Back up now.',
      );
      return;
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          mode == StorageMode.cloud
              ? 'Cloud backup saved · ${schedule.shortLabel}'
              : 'Expenses will stay on this device',
        ),
      ),
    );
  }

  void _showError(String text) => setState(() => _error = text);

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      backgroundColor: AppPalette.adapt(
        context,
        Colors.white,
        AppColorRole.surface,
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: SizedBox(
        key: const ValueKey('storage-choice-content'),
        width: 520,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.table_chart,
                      color: AppPalette.adapt(
                        context,
                        AppColors.primary,
                        AppColorRole.accent,
                      ),
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Expense Saving Options',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AppPalette.adapt(
                              context,
                              Color(0xFF212510),
                              AppColorRole.text,
                            ),
                          ),
                        ),
                        Text(
                          'Where would you like to save your expenses?',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppPalette.adapt(
                              context,
                              Color(0xFF6D7A72),
                              AppColorRole.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (widget.isDismissible)
                    IconButton(
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              // Option 1: Online Access
              _buildOptionTile(
                mode: StorageMode.cloud,
                title: 'Online Access',
                subtitle:
                    _cloudAllowed
                        ? _familyRequiresRealTime
                            ? 'Family Finance uses real-time backup.'
                            : 'See expenses on other devices after each backup. Choose how often to back up.'
                        : _checkingAccess
                        ? 'Checking plan access…'
                        : _eligibility == CloudEligibility.unavailable
                        ? 'Could not check your plan. Try again later.'
                        : 'Available on paid plans. During a free trial, expenses stay on this device.',
                icon: Icons.cloud_upload_outlined,
                iconColor: AppPalette.adapt(
                  context,
                  AppColors.primary,
                  AppColorRole.accent,
                ),
                badge: _cloudAllowed ? 'BACKUP' : 'PAID',
              ),
              if (_selectedMode == StorageMode.cloud) ...[
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Backup Frequency',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppPalette.adapt(
                            context,
                            Color(0xFF484D33),
                            AppColorRole.secondaryText,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children:
                            (_familyRequiresRealTime
                                    ? const [CloudBackupSchedule.onEveryChange]
                                    : CloudBackupSchedule.values)
                                .map((sched) {
                                  final selected = _effectiveSchedule == sched;
                                  return ChoiceChip(
                                    label: Text(
                                      sched.shortLabel,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color:
                                            selected
                                                ? Colors.white
                                                : AppPalette.adapt(
                                                  context,
                                                  const Color(0xFF484D33),
                                                  AppColorRole.secondaryText,
                                                ),
                                      ),
                                    ),
                                    selected: selected,
                                    selectedColor: AppColors.primary,
                                    backgroundColor: AppPalette.adapt(
                                      context,
                                      const Color(0xFFF2F4F7),
                                      AppColorRole.subtle,
                                    ),
                                    side: BorderSide.none,
                                    showCheckmark: false,
                                    onSelected:
                                        _familyRequiresRealTime ||
                                                _isLoading ||
                                                _isBackingUpNow
                                            ? null
                                            : (_) => setState(
                                              () => _selectedSchedule = sched,
                                            ),
                                  );
                                })
                                .toList(),
                      ),
                      if (widget.isDismissible &&
                          AuthService.instance.isAuthenticated) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AppPalette.adapt(
                              context,
                              const Color(0xFFF8FAFC),
                              AppColorRole.subtle,
                            ),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: AppPalette.adapt(
                                context,
                                const Color(0xFFE2E8F0),
                                AppColorRole.subtle,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _lastBackupAt != null
                                      ? 'Last backup: ${DateFormat('MMM d, h:mm a').format(_lastBackupAt!)}'
                                      : 'Not backed up yet',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: AppPalette.adapt(
                                      context,
                                      Color(0xFF475569),
                                      AppColorRole.secondaryText,
                                    ),
                                  ),
                                ),
                              ),
                              TextButton.icon(
                                onPressed:
                                    _isBackingUpNow || _isLoading
                                        ? null
                                        : _handleBackupNow,
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                icon:
                                    _isBackingUpNow
                                        ? const SizedBox(
                                          width: 12,
                                          height: 12,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: AppColors.primary,
                                          ),
                                        )
                                        : Icon(
                                          Icons.sync_rounded,
                                          size: 15,
                                          color: AppPalette.adapt(
                                            context,
                                            AppColors.primary,
                                            AppColorRole.accent,
                                          ),
                                        ),
                                label: Text(
                                  'Back Up Now',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppPalette.adapt(
                                      context,
                                      AppColors.primary,
                                      AppColorRole.accent,
                                    ),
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
              ],
              const SizedBox(height: 12),
              // Option 2: This Device Only
              _buildOptionTile(
                mode: StorageMode.local,
                title: 'This Device Only',
                subtitle:
                    _familyRequiresRealTime && _cloudAllowed
                        ? 'Unavailable while Family Finance is active.'
                        : kIsWeb
                        ? 'Saved in this browser. Clearing site data removes these expenses.'
                        : 'Saved on this device. Uninstalling the app removes these expenses.',
                icon: Icons.phone_android,
                iconColor: const Color(0xFF426F8C),
                badge: 'OFFLINE',
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppPalette.adapt(
                    context,
                    const Color(0xFFF2F3FF),
                    AppColorRole.subtle,
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline,
                      size: 14,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF426F8C),
                        AppColorRole.secondary,
                      ),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'You can change how you save personal expenses in Settings.',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppPalette.adapt(
                            context,
                            Color(0xFF484D33),
                            AppColorRole.secondaryText,
                          ),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_error case final message?) ...[
                const SizedBox(height: 12),
                Text(
                  message,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                  onPressed:
                      _isLoading || _checkingAccess || _isBackingUpNow
                          ? null
                          : _handleConfirm,
                  child:
                      _isLoading
                          ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                          : Text(
                            widget.isDismissible
                                ? 'Save changes'
                                : 'Continue',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOptionTile({
    required StorageMode mode,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    required String badge,
  }) {
    final isSelected = _selectedMode == mode;

    final disabled =
        _checkingAccess ||
        _isLoading ||
        _isBackingUpNow ||
        (mode == StorageMode.cloud && !_cloudAllowed) ||
        (mode == StorageMode.local && _familyRequiresRealTime && _cloudAllowed);
    void select() => setState(() {
      _selectedMode = mode;
      _error = null;
    });

    return InkWell(
      onTap: disabled ? null : select,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color:
              isSelected
                  ? AppPalette.adapt(
                    context,
                    const Color(0xFFF2F3FF),
                    AppColorRole.subtle,
                  ).withValues(alpha: 0.6)
                  : AppPalette.adapt(
                    context,
                    Colors.white,
                    AppColorRole.surface,
                  ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color:
                isSelected
                    ? AppColors.primary
                    : AppPalette.adapt(
                      context,
                      const Color(0xFFE5E7EB),
                      AppColorRole.subtle,
                    ),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 2,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w700,
                          color: AppPalette.adapt(
                            context,
                            const Color(0xFF212510),
                            AppColorRole.text,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: iconColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          badge,
                          style: TextStyle(
                            fontSize: 8.5,
                            fontWeight: FontWeight.w700,
                            color: iconColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF6D7A72),
                        AppColorRole.muted,
                      ),
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Radio<StorageMode>(
              value: mode,
              groupValue: _selectedMode,
              activeColor: AppPalette.adapt(
                context,
                AppColors.primary,
                AppColorRole.accent,
              ),
              onChanged: disabled ? null : (_) => select(),
            ),
          ],
        ),
      ),
    );
  }
}
