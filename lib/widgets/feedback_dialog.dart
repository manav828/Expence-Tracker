import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FeedbackDialog extends StatefulWidget {
  const FeedbackDialog({super.key});

  @override
  State<FeedbackDialog> createState() => _FeedbackDialogState();
}

class _FeedbackDialogState extends State<FeedbackDialog> {
  final _form = GlobalKey<FormState>();
  final _message = TextEditingController();
  String _type = 'Issue';
  String? _error;
  bool _sending = false;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_sending || !_form.currentState!.validate()) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await Supabase.instance.client.from('support_tickets').insert({
        'category': _type,
        'description': _message.text.trim(),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = 'Could not send your feedback. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('Send feedback'),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'Issue', label: Text('Issue')),
                  ButtonSegment(value: 'Suggestion', label: Text('Suggestion')),
                ],
                selected: {_type},
                onSelectionChanged:
                    _sending
                        ? null
                        : (value) => setState(() => _type = value.first),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _message,
                enabled: !_sending,
                minLines: 3,
                maxLines: 6,
                maxLength: 2000,
                decoration: InputDecoration(
                  labelText:
                      _type == 'Issue'
                          ? 'What happened?'
                          : 'What would you improve?',
                ),
                validator:
                    (value) =>
                        (value ?? '').trim().length < 5
                            ? 'Please enter at least 5 characters.'
                            : null,
              ),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _sending ? null : _submit,
          child: Text(_sending ? 'Sending…' : 'Send feedback'),
        ),
      ],
    );
  }
}
