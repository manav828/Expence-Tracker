import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';

/// Standard branded loading indicator with optional label.
class AppLoadingIndicator extends StatelessWidget {
  final String? message;
  final double size;
  final Color? color;

  const AppLoadingIndicator({
    super.key,
    this.message,
    this.size = 28.0,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              valueColor: AlwaysStoppedAnimation<Color>(
                color ??
                    AppPalette.adapt(
                      context,
                      AppColors.primary,
                      AppColorRole.accent,
                    ),
              ),
            ),
          ),
          if (message != null) ...[
            const SizedBox(height: 14),
            Text(
              message!,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AppPalette.adapt(
                  context,
                  AppColors.textSecondary,
                  AppColorRole.secondaryText,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
