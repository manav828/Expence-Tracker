import 'package:expense_tracker/core/theme/app_palette.dart';
import '../../core/theme/app_motion.dart';
import 'package:flutter/material.dart';
import '../../core/utils/responsive.dart';

/// Centers its [child] inside a bounded max-width column on wider viewports
/// while staying edge-to-edge on mobile screens.
class ResponsiveCenter extends StatelessWidget {
  final double maxWidth;
  final EdgeInsetsGeometry? padding;
  final AlignmentGeometry alignment;
  final Widget child;

  const ResponsiveCenter({
    super.key,
    this.maxWidth = AppBreakpoints.contentMaxWidth,
    this.padding,
    this.alignment = Alignment.topCenter,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    Widget content = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    );
    if (padding != null) {
      content = Padding(padding: padding!, child: content);
    }
    return Align(alignment: alignment, child: content);
  }
}

/// Renders [children] in a flexible multi-column grid of non-clipping rows
/// when [columns] > 1, falling back cleanly to a vertical stack for single columns.
class ResponsiveGrid extends StatelessWidget {
  final int columns;
  final double spacing;
  final double runSpacing;
  final List<Widget> children;

  const ResponsiveGrid({
    super.key,
    required this.columns,
    this.spacing = 14,
    this.runSpacing = 14,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    if (columns <= 1) return _grid(1);
    return LayoutBuilder(builder: (context, box) {
      final scaled = MediaQuery.textScalerOf(context).scale(14) / 14;
      final count = box.maxWidth.isFinite && scaled > 1
          ? ((box.maxWidth + spacing) / (240 * scaled + spacing)).floor().clamp(1, columns)
          : columns;
      return _grid(count);
    });
  }

  Widget _grid(int columns) {
    if (columns <= 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1) SizedBox(height: runSpacing),
          ],
        ],
      );
    }

    final rows = <Widget>[];
    for (int i = 0; i < children.length; i += columns) {
      final rowChildren = <Widget>[];
      for (int c = 0; c < columns; c++) {
        final idx = i + c;
        if (idx < children.length) {
          rowChildren.add(Expanded(child: children[idx]));
        } else {
          rowChildren.add(const Spacer());
        }
        if (c < columns - 1) {
          rowChildren.add(SizedBox(width: spacing));
        }
      }
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: rowChildren,
        ),
      );
      if (i + columns < children.length) {
        rows.add(SizedBox(height: runSpacing));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}

/// Presents modal forms/dialogs as a centered dialog on desktop/tablet screens
/// and a bottom sheet on narrow mobile viewports.
class ResponsiveModal {
  ResponsiveModal._();

  static Future<T?> show<T>(
    BuildContext context, {
    required WidgetBuilder builder,
    double maxWidth = AppBreakpoints.modalMaxWidth,
    bool barrierDismissible = true,
  }) {
    if (Responsive.width(context) >= 720) {
      final maxHeight = MediaQuery.sizeOf(context).height * 0.88;
      return showDialog<T>(
        context: context,
        barrierDismissible: barrierDismissible,
        builder:
            (dialogCtx) => Dialog(
              backgroundColor: Colors.transparent,
              elevation: 0,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 24,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: maxWidth,
                  maxHeight: maxHeight,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: builder(dialogCtx),
                ),
              ),
            ),
      );
    }

    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      sheetAnimationStyle: AnimationStyle(
        duration: AppMotion.duration(context, AppMotion.page),
        reverseDuration: AppMotion.duration(context),
      ),
      enableDrag: barrierDismissible,
      isDismissible: barrierDismissible,
      backgroundColor: Colors.transparent,
      builder: builder,
    );
  }
}

/// Shared responsive container for authentication flows (Sign In / Sign Up):
/// - Mobile (<640px): single compact vertical column.
/// - Tablet (640..959px): centered elevated card on soft background canvas.
/// - Desktop (>=960px): balanced two-column showcase card with brand highlights & form.
class ResponsiveAuthFrame extends StatelessWidget {
  final Widget formChild;
  final String headline;
  final String subtitle;

  const ResponsiveAuthFrame({
    super.key,
    required this.formChild,
    this.headline = 'Track clearly.\nSplit effortlessly.',
    this.subtitle =
        'Personal ledgers, category budgets, bill reminders, and group expense splits in one calm workspace.',
  });

  @override
  Widget build(BuildContext context) {
    final w = Responsive.width(context);
    if (w < AppBreakpoints.compactMax) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: formChild,
          ),
        ),
      );
    }

    if (w < AppBreakpoints.desktopMin) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Container(
              padding: const EdgeInsets.all(28),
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
                    const Color(0xFFE2E8F0),
                    AppColorRole.subtle,
                  ),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0D0F172A),
                    blurRadius: 28,
                    offset: Offset(0, 12),
                  ),
                ],
              ),
              child: formChild,
            ),
          ),
        ),
      );
    }

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1060),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                flex: 5,
                child: Container(
                  padding: const EdgeInsets.all(36),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF232D16), Color(0xFF586524)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x26586524),
                        blurRadius: 32,
                        offset: Offset(0, 14),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: AppPalette.adapt(
                                context,
                                Colors.white,
                                AppColorRole.surface,
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Image.asset(
                              Theme.of(context).brightness == Brightness.dark
                                  ? 'screen/logos/logo_dark.png'
                                  : 'screen/logos/logo.png',
                              width: 28,
                              height: 28,
                              fit: BoxFit.contain,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Text(
                            'ExpenCircle',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              letterSpacing: -0.4,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 28),
                      Text(
                        headline,
                        style: const TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          height: 1.12,
                          letterSpacing: -0.8,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 14,
                          color: AppPalette.adapt(
                            context,
                            Color(0xFFEEF1DA),
                            AppColorRole.muted,
                          ),
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 28),
                      Center(
                        child: Image.asset(
                          'screen/reg_login_illus.png',
                          height: 190,
                          fit: BoxFit.contain,
                          errorBuilder:
                              (_, __, ___) => const Icon(
                                Icons.account_balance_wallet_rounded,
                                size: 96,
                                color: Colors.white70,
                              ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      const _AuthHighlightRow(
                        icon: Icons.verified_user_outlined,
                        text: 'Local-first privacy with optional cloud backup',
                      ),
                      const SizedBox(height: 10),
                      const _AuthHighlightRow(
                        icon: Icons.group_outlined,
                        text: 'Shared split ledgers & simplified settlements',
                      ),
                      const SizedBox(height: 10),
                      const _AuthHighlightRow(
                        icon: Icons.insights_outlined,
                        text:
                            'Budgets, due bill alerts & daily spending calendar',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 32),
              Expanded(
                flex: 5,
                child: Container(
                  padding: const EdgeInsets.all(32),
                  decoration: BoxDecoration(
                    color: AppPalette.adapt(
                      context,
                      Colors.white,
                      AppColorRole.surface,
                    ),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: AppPalette.adapt(
                        context,
                        const Color(0xFFE2E8F0),
                        AppColorRole.subtle,
                      ),
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x0D0F172A),
                        blurRadius: 28,
                        offset: Offset(0, 12),
                      ),
                    ],
                  ),
                  child: formChild,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AuthHighlightRow extends StatelessWidget {
  final IconData icon;
  final String text;

  const _AuthHighlightRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 17, color: const Color(0xFFD3D9AC)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Color(0xFFF1F3E1),
            ),
          ),
        ),
      ],
    );
  }
}
