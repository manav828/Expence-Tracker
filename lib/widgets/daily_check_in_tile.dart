import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import '../core/theme/app_palette.dart';
import '../services/daily_check_in_service.dart';

class DailyCheckInTile extends StatelessWidget {
  const DailyCheckInTile({super.key});
  @override
  Widget build(BuildContext context) {
    final service = DailyCheckInService.instance;
    if (!service.supported) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: service,
      builder:
          (context, _) => ListTile(
            leading: Icon(
              Icons.nights_stay_outlined,
              color: AppPalette.of(context).accent,
            ),
            title: const Text(
              'Evening check-in',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              service.enabled
                  ? TimeOfDay(
                    hour: service.minutes ~/ 60,
                    minute: service.minutes % 60,
                  ).format(context)
                  : 'A gentle nudge to finish your day',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap:
                () => showModalBottomSheet<void>(
                  context: context,
                  useSafeArea: true,
                  showDragHandle: true,
                  isScrollControlled: true,
                  builder: (_) => const _CheckInSettings(),
                ),
          ),
    );
  }
}

class _CheckInSettings extends StatefulWidget {
  const _CheckInSettings();
  @override
  State<_CheckInSettings> createState() => _CheckInSettingsState();
}

class _CheckInSettingsState extends State<_CheckInSettings> {
  bool _busy = false;
  final service = DailyCheckInService.instance;
  Future<void> change(bool enabled, int minutes) async {
    setState(() => _busy = true);
    try {
      if (enabled) {
        final granted = await service.requestPermission();
        if (!mounted) return;
        if (!granted) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: const Text(
                  'Allow notifications in device Settings to enable your check-in.',
                ),
                action: SnackBarAction(
                  label: 'Settings',
                  onPressed: openAppSettings,
                ),
              ),
            );
          }
          return;
        }
      }
      await service.update(enabled: enabled, minutes: minutes);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save your check-in. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: service,
    builder: (context, _) {
      final p = AppPalette.of(context);
      final time = TimeOfDay(
        hour: service.minutes ~/ 60,
        minute: service.minutes % 60,
      );
      return SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'A little time for your money',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: p.textPrimary,
                  letterSpacing: -.6,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'One quiet reminder each evening, if you have anything left to log. No amounts or transaction details appear on your lock screen.',
                style: TextStyle(
                  fontSize: 15,
                  height: 1.5,
                  color: p.textSecondary,
                ),
              ),
              const SizedBox(height: 20),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Evening check-in',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                value: service.enabled,
                onChanged:
                    _busy ? null : (value) => change(value, service.minutes),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Time'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      time.format(context),
                      style: TextStyle(
                        color: p.accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded),
                  ],
                ),
                onTap:
                    _busy
                        ? null
                        : () async {
                          final picked = await showTimePicker(
                            context: context,
                            initialTime: time,
                          );
                          if (picked != null && mounted) {
                            await change(
                              service.enabled,
                              picked.hour * 60 + picked.minute,
                            );
                          }
                        },
              ),
              const SizedBox(height: 12),
              Text(
                'Delivered around your chosen local time. Your phone’s battery and notification settings can affect delivery.',
                style: TextStyle(fontSize: 12, height: 1.4, color: p.textMuted),
              ),
            ],
          ),
        ),
      );
    },
  );
}
