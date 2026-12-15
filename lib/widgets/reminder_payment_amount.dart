import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

String formatReminderPaymentError(Object error) {
  debugPrint('Mark bill paid error: $error');
  if (error is StateError && error.message.trim().isNotEmpty) {
    final msg = error.message.trim();
    return msg.endsWith('.') ? msg : '$msg.';
  }
  if (error is ArgumentError && error.message != null) {
    final msg = error.message.toString().trim();
    if (msg.isNotEmpty) return msg.endsWith('.') ? msg : '$msg.';
  }
  if (error is PostgrestException) {
    const safeMessages = {
      'Bill changed. Refresh before editing.',
      'Bill occurrence changed',
      'Enter a valid payment amount',
      'Family history is read only',
      'Family access unavailable',
      'Invalid family bill',
      'Invalid bill payment update',
    };
    final msg = error.message.trim();
    if (safeMessages.contains(msg)) {
      return msg == 'Bill changed. Refresh before editing.' ||
              msg == 'Bill occurrence changed'
          ? 'This bill was updated elsewhere. Refresh and try again.'
          : (msg.endsWith('.') ? msg : '$msg.');
    }
  }
  return 'Could not mark this bill paid. Please try again.';
}

Future<double?> resolveReminderPaymentAmount(
  BuildContext context, {
  required String title,
  required double amount,
}) async {
  if (amount > 0) return amount;
  final form = GlobalKey<FormState>();
  var input = '';
  return showDialog<double>(
    context: context,
    builder:
        (dialog) => AlertDialog(
          title: const Text('Enter amount paid'),
          content: Form(
            key: form,
            child: TextFormField(
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Amount paid (₹)',
                helperText: title,
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (value) => input = value.trim(),
              validator: (value) {
                final paid = double.tryParse(value?.trim() ?? '');
                return paid == null ||
                        !paid.isFinite ||
                        paid < .01 ||
                        paid > 9999999999.99
                    ? 'Enter a valid payment amount'
                    : null;
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) {
                  Navigator.pop(dialog, double.parse(input));
                }
              },
              child: const Text('Mark Paid'),
            ),
          ],
        ),
  );
}
