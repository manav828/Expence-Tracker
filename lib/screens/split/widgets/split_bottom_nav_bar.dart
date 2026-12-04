import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

/// CheQ-style unified 5-item Bottom Navigation Dock for Split Group screens.
///
/// Items:
/// 0: Expenses
/// 1: Settle
/// Center (+): Add Expense elevated trigger
/// 2: Members
/// 3: Photos
class SplitBottomNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTabSelected;
  final VoidCallback onAddExpenseTap;
  final int photoCount;

  const SplitBottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onTabSelected,
    required this.onAddExpenseTap,
    this.photoCount = 0,
  });

  static const _activeGreen = AppColors.primary;
  static const _inactiveSlate = Color(0xFF64748B);

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Container(
      decoration: BoxDecoration(
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        border: Border(
          top: BorderSide(
            color: AppPalette.adapt(
              context,
              Color(0xFFE2E8F0),
              AppColorRole.border,
            ),
            width: 1.0,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      padding: EdgeInsets.fromLTRB(8, 6, 8, bottomInset > 0 ? bottomInset : 8),
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              // 1. Expenses
              _buildNavItem(
                context,
                index: 0,
                label: 'Expenses',
                icon: Icons.receipt_long_outlined,
                activeIcon: Icons.receipt_long,
              ),

              // 2. Settle
              _buildNavItem(
                context,
                index: 1,
                label: 'Settle',
                icon: Icons.sync_alt_rounded,
                activeIcon: Icons.sync_alt_rounded,
              ),

              // 3. Spacer for center elevated Add button
              const SizedBox(width: 56),

              // 4. Members
              _buildNavItem(
                context,
                index: 2,
                label: 'Members',
                icon: Icons.group_outlined,
                activeIcon: Icons.group_rounded,
              ),

              // 5. Photos
              _buildNavItem(
                context,
                index: 3,
                label: photoCount > 0 ? 'Photos ($photoCount)' : 'Photos',
                icon: Icons.photo_library_outlined,
                activeIcon: Icons.photo_library_rounded,
              ),
            ],
          ),

          // Center Elevated Floating Add Button
          Positioned(
            top: -22,
            child: GestureDetector(
              onTap: onAddExpenseTap,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: _activeGreen,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3.5),
                      boxShadow: [
                        BoxShadow(
                          color: _activeGreen.withValues(alpha: 0.38),
                          blurRadius: 14,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.add_rounded,
                      color: Colors.white,
                      size: 26,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Add Expense',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF1E293B),
                        AppColorRole.text,
                      ),
                      letterSpacing: -0.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavItem(
    BuildContext context, {
    required int index,
    required String label,
    required IconData icon,
    required IconData activeIcon,
  }) {
    final isActive = currentIndex == index;

    return Expanded(
      child: InkWell(
        onTap: () => onTabSelected(index),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isActive ? activeIcon : icon,
                color:
                    isActive
                        ? AppPalette.adapt(
                          context,
                          AppColors.primary,
                          AppColorRole.accent,
                        )
                        : AppPalette.adapt(context, Color(0xFF64748B), AppColorRole.muted),
                size: 22,
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
                  color:
                      isActive
                          ? AppPalette.adapt(
                            context,
                            AppColors.primary,
                            AppColorRole.accent,
                          )
                          : AppPalette.adapt(context, Color(0xFF64748B), AppColorRole.muted),
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
