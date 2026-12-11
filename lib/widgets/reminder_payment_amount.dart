import 'package:flutter/material.dart';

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
