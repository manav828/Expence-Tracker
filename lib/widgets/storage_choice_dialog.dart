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

  const StorageChoiceDialog({
    super.key,
    this.isDismissible = false,
    this.checkCloudAccess,
  });

  static Future<void> showIfNeeded(BuildContext context) async {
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
  bool _cloudAllowed = false;

  Future<bool> _checkCloudAccess() =>
      widget.checkCloudAccess?.call() ??
      PersonalCloudAccess.allowed(refresh: true);

  @override
  void initState() {
    super.initState();
    _loadCurrent();
  }

  Future<void> _loadCurrent() async {
    final allowed = await _checkCloudAccess();
    final mode = await StoragePreferenceService.getMode();
    final schedule = await StoragePreferenceService.getBackupSchedule();
    final uid = AuthService.instance.currentUser?.id;
    final lastBackup =
        uid != null
            ? await StoragePreferenceService.getLastBackupAt(uid)
            : null;
    if (mounted) {
      setState(() {
        _cloudAllowed = allowed;
        _selectedMode = allowed ? mode : StorageMode.local;
        _selectedSchedule = schedule;
        _lastBackupAt = lastBackup;
      });
    }
  }

  Future<void> _handleBackupNow() async {
    if (!await _checkCloudAccess() || !mounted) return;
    setState(() => _isBackingUpNow = true);
    try {
      await StoragePreferenceService.setMode(StorageMode.cloud);
      await StoragePreferenceService.setBackupSchedule(
        FamilyFinance.instance.contributing
            ? CloudBackupSchedule.onEveryChange
            : _selectedSchedule,
      );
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
      }
    }
  }

  Future<void> _handleConfirm() async {
    if (FamilyFinance.instance.contributing &&
        (_selectedMode != StorageMode.cloud ||
            _selectedSchedule != CloudBackupSchedule.onEveryChange)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Family Finance requires Cloud storage with backup on every change.',
          ),
        ),
      );
      return;
    }
    setState(() => _isLoading = true);

    if (_selectedMode == StorageMode.cloud && !await _checkCloudAccess()) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _cloudAllowed = false;
          _selectedMode = StorageMode.local;
        });
      }
      return;
    }

    final previousMode = await StoragePreferenceService.getMode();
    await StoragePreferenceService.setMode(_selectedMode);
    if (_selectedMode == StorageMode.cloud) {
      await StoragePreferenceService.setBackupSchedule(_selectedSchedule);
    }

    if (mounted) {
      final provider = Provider.of<ExpenseProvider>(context, listen: false);
      final navigator = Navigator.of(context);
      final messenger = ScaffoldMessenger.of(context);
      if (_selectedMode == StorageMode.cloud &&
          previousMode != StorageMode.cloud) {
        await provider.syncAndReconcileCloud();
      } else {
        await provider.reloadForStorageMode();
      }
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _selectedMode == StorageMode.cloud
                ? 'Cloud backup activated (${_selectedSchedule.shortLabel})!'
                : 'Device local storage activated!',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          backgroundColor: AppColors.primary,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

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
                        'Data Storage Choice',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppPalette.adapt(
                            context,
                            Color(0xFF17211D),
                            AppColorRole.text,
                          ),
                        ),
                      ),
                      Text(
                        'Where should your personal expenses live?',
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
            // Option 1: Cloud Storage
            _buildOptionTile(
              mode: StorageMode.cloud,
              title: 'Cloud Storage',
              subtitle:
                  _cloudAllowed
                      ? 'Weekly uploads changes after 7 days when the app is open. Back up now uploads immediately.'
                      : 'Available with an active paid plan.',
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
                          Color(0xFF3D4A42),
                          AppColorRole.secondaryText,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children:
                          CloudBackupSchedule.values.map((sched) {
                            final selected = _selectedSchedule == sched;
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
                                            const Color(0xFF3D4A42),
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
                                  (_) =>
                                      setState(() => _selectedSchedule = sched),
                            );
                          }).toList(),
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
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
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
            // Option 2: Local Storage Only
            _buildOptionTile(
              mode: StorageMode.local,
              title: 'Local Storage',
              subtitle:
                  'Stored offline on this phone. 100% private, never leaves your device.',
              icon: Icons.phone_android,
              iconColor: const Color(0xFF4B41E1),
              badge: 'OFFLINE',
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                      Color(0xFF4B41E1),
                      AppColorRole.secondary,
                    ),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Applies to personal expenses only. You can change storage & schedule anytime in Settings.',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF3D4A42),
                          AppColorRole.secondaryText,
                        ),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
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
                onPressed: _isLoading ? null : _handleConfirm,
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
                        : const Text(
                          'Continue',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
              ),
            ),
          ],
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

    return InkWell(
      onTap:
          mode == StorageMode.cloud && !_cloudAllowed
              ? null
              : () => setState(() => _selectedMode = mode),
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
                            const Color(0xFF17211D),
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
              onChanged: (val) {
                if (val != null) setState(() => _selectedMode = val);
              },
            ),
          ],
        ),
      ),
    );
  }
}
