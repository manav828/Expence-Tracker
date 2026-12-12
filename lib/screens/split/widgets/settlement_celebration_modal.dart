import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_colors.dart';

/// CheQ-style festive celebration modal on settlement completion.
class SettlementCelebrationModal extends StatelessWidget {
  final String payerName;
  final String receiverName;
  final double amount;
  final String? note;
  final VoidCallback onDismiss;

  const SettlementCelebrationModal({
    super.key,
    required this.payerName,
    required this.receiverName,
    required this.amount,
    this.note,
    required this.onDismiss,
  });

  static void show(
    BuildContext context, {
    required String payerName,
    required String receiverName,
    required double amount,
    String? note,
  }) {
    showDialog(
      context: context,
      barrierColor: AppPalette.adapt(
        context,
        const Color(0xFF13353B),
        AppColorRole.text,
      ).withValues(alpha: 0.75),
      builder:
          (ctx) => SettlementCelebrationModal(
            payerName: payerName,
            receiverName: receiverName,
            amount: amount,
            note: note,
            onDismiss: () => Navigator.of(ctx).pop(),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,##0.00');

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(maxWidth: 360),
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
            decoration: BoxDecoration(
              color: AppPalette.adapt(
                context,
                Colors.white,
                AppColorRole.surface,
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: AppPalette.adapt(
                  context,
                  const Color(0xFFF1F5F9),
                  AppColorRole.subtle,
                ),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.15),
                  blurRadius: 32,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 1. Success Icon Ring
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: AppPalette.adapt(
                      context,
                      const Color(0xFFEDF1D9),
                      AppColorRole.subtle,
                    ),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFD3D9AC),
                      width: 2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.25),
                        blurRadius: 18,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Center(
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: const BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // 2. Pill Badge
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppPalette.adapt(
                      context,
                      const Color(0xFFEDF1D9),
                      AppColorRole.subtle,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFD3D9AC)),
                  ),
                  child: Text(
                    'SETTLEMENT COMPLETE',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF546B30),
                        AppColorRole.accent,
                      ),
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // 3. Title
                Text(
                  'Payment Marked as Settled!',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppPalette.adapt(
                      context,
                      Color(0xFF1E293B),
                      AppColorRole.text,
                    ),
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 16),

                // 4. Detail Summary Card
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: AppPalette.adapt(
                      context,
                      const Color(0xFFF0FBF6),
                      AppColorRole.subtle,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFD3D9AC)),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: AppPalette.adapt(
                          context,
                          const Color(0xFF13353B),
                          AppColorRole.text,
                        ),
                        child: Text(
                          payerName.isNotEmpty
                              ? payerName[0].toUpperCase()
                              : '?',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              payerName,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppPalette.adapt(
                                  context,
                                  Color(0xFF1E293B),
                                  AppColorRole.text,
                                ),
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              'Paid to $receiverName',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: AppPalette.adapt(
                                  context,
                                  Color(0xFF64748B),
                                  AppColorRole.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '₹${fmt.format(amount)}',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppPalette.adapt(
                                context,
                                Color(0xFF546B30),
                                AppColorRole.accent,
                              ),
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            '✓ Settled',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppPalette.adapt(
                                context,
                                Color(0xFF546B30),
                                AppColorRole.accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 5. Explanatory text
                Text(
                  '$receiverName and $payerName balances have been settled in full. Group ledger is up to date.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppPalette.adapt(
                      context,
                      Color(0xFF64748B),
                      AppColorRole.muted,
                    ),
                    fontWeight: FontWeight.w500,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 20),

                // 6. Action Button
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: onDismiss,
                    child: const Text(
                      'Done / Great!',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Festive decorations top left & right
          const Positioned(
            top: -10,
            right: 18,
            child: Text('🎉', style: TextStyle(fontSize: 26)),
          ),
          const Positioned(
            top: 24,
            left: 14,
            child: Text('✨', style: TextStyle(fontSize: 22)),
          ),
        ],
      ),
    );
  }
}
