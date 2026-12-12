import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:flutter/material.dart';
import '../../models/split_models.dart';
import 'trip_photo_vault_tab.dart';

/// Dedicated full-page screen for a split group's 48-Hour Ephemeral Photo Vault.
class TripPhotoVaultScreen extends StatelessWidget {
  final SplitGroup group;
  final String currentMemberName;

  const TripPhotoVaultScreen({
    super.key,
    required this.group,
    required this.currentMemberName,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppPalette.adapt(
        context,
        const Color(0xFFF8FAFC),
        AppColorRole.subtle,
      ),
      appBar: AppBar(
        backgroundColor: AppPalette.adapt(
          context,
          Colors.white,
          AppColorRole.surface,
        ),
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back,
            color: AppPalette.adapt(
              context,
              Color(0xFF212510),
              AppColorRole.text,
            ),
          ),
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${group.name} Vault',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 17,
                color: AppPalette.adapt(
                  context,
                  Color(0xFF212510),
                  AppColorRole.text,
                ),
                letterSpacing: -0.3,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              '48-Hour Ephemeral Trip Photos',
              style: TextStyle(
                fontSize: 11,
                color: AppPalette.adapt(
                  context,
                  Color(0xFF64748B),
                  AppColorRole.muted,
                ),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: const Color(0x0F000000), height: 1),
        ),
      ),
      body: TripPhotoVaultTab(
        group: group,
        currentMemberName: currentMemberName,
      ),
    );
  }
}
