import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class BudgetAlertBanner extends StatelessWidget {
  final String category;
  final double excess;
  final VoidCallback onDismiss;
  final VoidCallback onViewBudgets;

  const BudgetAlertBanner({
    super.key,
    required this.category,
    required this.excess,
    required this.onDismiss,
    required this.onViewBudgets,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final amount = NumberFormat('#,##,##0.##', 'en_IN').format(excess);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Material(
        color: Color.alphaBlend(
          palette.danger.withValues(alpha: 0.08),
          palette.surface,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: palette.danger.withValues(alpha: 0.24)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                button: true,
                liveRegion: true,
                hint: 'View budgets',
                child: InkWell(
                  onTap: onViewBudgets,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: 14,
                      top: 12,
                      bottom: 12,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          size: 21,
                          color: palette.danger,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                category,
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '₹$amount over budget',
                                style: TextStyle(
                                  color: palette.danger,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right,
                          size: 20,
                          color: palette.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Dismiss budget alert',
              icon: Icon(Icons.close, color: palette.textSecondary, size: 18),
              onPressed: onDismiss,
            ),
          ],
        ),
      ),
    );
  }
}
