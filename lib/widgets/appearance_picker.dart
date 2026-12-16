import 'package:flutter/material.dart';
import '../core/theme/app_palette.dart';
import '../core/theme/app_motion.dart';
import '../core/theme/appearance_controller.dart';

class AppearanceTile extends StatelessWidget {
  const AppearanceTile({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppearanceController.instance,
    builder:
        (context, _) => ListTile(
          leading: Icon(
            Icons.contrast_rounded,
            color: AppPalette.of(context).accent,
          ),
          title: const Text(
            'Appearance',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                AppearanceController.instance.label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  color: AppPalette.of(context).textSecondary,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
          onTap:
              () => showModalBottomSheet<void>(
                context: context,
                useSafeArea: true,
                showDragHandle: true,
                isScrollControlled: true,
                sheetAnimationStyle: AnimationStyle(
                  duration: AppMotion.duration(context, AppMotion.page),
                  reverseDuration: AppMotion.duration(context),
                ),
                builder: (_) => const AppearancePicker(),
              ),
        ),
  );
}

class AppearancePicker extends StatelessWidget {
  const AppearancePicker({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppearanceController.instance,
    builder: (context, _) {
      final palette = AppPalette.of(context);
      final controller = AppearanceController.instance;
      return SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Appearance',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Text(
                'Choose your look. System follows your device automatically.',
                style: TextStyle(color: palette.textSecondary),
              ),
              const SizedBox(height: 22),
              for (final mode in [
                ThemeMode.system,
                ThemeMode.light,
                ThemeMode.dark,
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Semantics(
                    selected: controller.mode == mode,
                    button: true,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () async {
                        try {
                          await controller.setMode(mode);
                        } catch (_) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Could not save appearance. Please try again.',
                                ),
                              ),
                            );
                          }
                        }
                      },
                      child: AnimatedContainer(
                        duration: AppMotion.duration(context),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color:
                              controller.mode == mode
                                  ? palette.accentFill
                                  : palette.surfaceSubtle,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color:
                                controller.mode == mode
                                    ? palette.accentBorder
                                    : palette.border,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(switch (mode) {
                              ThemeMode.system => Icons.brightness_auto_rounded,
                              ThemeMode.light => Icons.light_mode_outlined,
                              ThemeMode.dark => Icons.dark_mode_outlined,
                            }, color: palette.accent),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                switch (mode) {
                                  ThemeMode.system => 'System',
                                  ThemeMode.light => 'Light',
                                  ThemeMode.dark => 'Dark',
                                },
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Icon(
                              controller.mode == mode
                                  ? Icons.check_circle_rounded
                                  : Icons.circle_outlined,
                              color:
                                  controller.mode == mode
                                      ? palette.accent
                                      : palette.outline,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}
