import 'package:flutter/material.dart';

class SettingsHeading extends StatelessWidget {
  const SettingsHeading(this.label, this.info, {super.key, this.illustration});
  final String label;
  final String info;
  final Widget? illustration;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Flexible(
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
      IconButton(
        tooltip: 'About $label',
        icon: const Icon(Icons.info_outline_rounded, size: 18),
        onPressed:
            () => showDialog<void>(
              context: context,
              builder:
                  (dialog) => AlertDialog(
                    scrollable: true,
                    title: Text(label),
                    content:
                        illustration == null
                            ? Text(info)
                            : Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                illustration!,
                                const SizedBox(height: 14),
                                Text(info),
                              ],
                            ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialog),
                        child: const Text('OK'),
                      ),
                    ],
                  ),
            ),
      ),
    ],
  );
}
