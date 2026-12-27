import 'package:flutter/material.dart';

import '../core/theme/app_palette.dart';
import '../models/expense.dart';

class TransactionTypePicker extends StatelessWidget {
  const TransactionTypePicker({super.key});

  static Future<TransactionType?> show(BuildContext context) =>
      showModalBottomSheet<TransactionType>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        constraints: const BoxConstraints(maxWidth: 480),
        backgroundColor: AppPalette.of(context).surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        builder: (_) => const TransactionTypePicker(),
      );

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final text = Theme.of(context).textTheme;

    Widget card(TransactionType type) {
      final income = type == TransactionType.income;
      final accent = income ? palette.accent : palette.danger;
      return Expanded(
        child: Material(
          color: income ? palette.accentFill : palette.dangerFill,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: accent.withValues(alpha: .22)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Navigator.pop(context, type),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 12, 6, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset(
                    income
                        ? 'assets/illustrations/empty-income.webp'
                        : 'assets/illustrations/first-transaction.webp',
                    height: 96,
                    fit: BoxFit.contain,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    income ? 'Income' : 'Expense',
                    textAlign: TextAlign.center,
                    style: text.titleMedium?.copyWith(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    income ? 'Money in' : 'Money out',
                    textAlign: TextAlign.center,
                    style: text.bodyMedium?.copyWith(
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'What would you like to add?',
                    style: text.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                CloseButton(onPressed: () => Navigator.pop(context)),
              ],
            ),
            const SizedBox(height: 14),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  card(TransactionType.expense),
                  const SizedBox(width: 12),
                  card(TransactionType.income),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
