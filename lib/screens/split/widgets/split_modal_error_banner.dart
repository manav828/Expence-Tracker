import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:flutter/material.dart';

/// Displays validation or save errors inline inside Split modal sheets/dialogs
/// so feedback is immediately visible without closing the form.
class SplitModalErrorBanner extends StatelessWidget {
  final String? error;

  const SplitModalErrorBanner({super.key, this.error});

  @override
  Widget build(BuildContext context) {
    final msg = error?.trim();
    if (msg == null || msg.isEmpty) return const SizedBox.shrink();

    final dangerColor = AppPalette.adapt(
      context,
      const Color(0xFFB3261E),
      AppColorRole.danger,
    );

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: dangerColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dangerColor.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, size: 18, color: dangerColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              msg,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: dangerColor,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
