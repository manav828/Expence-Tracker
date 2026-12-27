import 'package:flutter/material.dart';
import '../services/usage_metrics.dart';

class UsageConsentTile extends StatefulWidget {
  const UsageConsentTile({super.key});
  @override
  State<UsageConsentTile> createState() => _UsageConsentTileState();
}

class _UsageConsentTileState extends State<UsageConsentTile> {
  bool busy = false;

  Future<void> _change(bool allow) async {
    if (allow) {
      final accept = await showDialog<bool>(
        context: context,
        builder:
            (context) => AlertDialog(
              scrollable: true,
              title: const Text('Share app usage with Google Analytics?'),
              content: const Text(
                'Help us understand which features people use. Firebase records an app instance ID, sessions, device and app details, approximate location and potentially Play purchase details including price and product.\n\n'
                'We send fixed screen and action names such as expense creation, Gmail connection results and membership activation. We do not add names, email addresses, transaction amounts, messages or receipts.\n\n'
                'Optional for this installation, across accounts. You can switch it off here at any time.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Keep off'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Allow analytics'),
                ),
              ],
            ),
      );
      if (!mounted || accept != true) return;
    }
    setState(() => busy = true);
    final saved = await UsageMetrics.choose(allow);
    if (!mounted) return;
    setState(() => busy = false);
    if (!saved) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not confirm analytics settings. Please try again.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: UsageMetrics.enabled,
    builder:
        (_, enabled, _) => SwitchListTile(
          secondary: const Icon(Icons.insights_outlined),
          title: const Text(
            'Share app usage',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: const Text(
            'Optional Google Analytics for this installation',
          ),
          value: enabled,
          onChanged: busy ? null : _change,
        ),
  );
}
