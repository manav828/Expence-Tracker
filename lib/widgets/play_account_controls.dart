import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/app_permission_service.dart';

class BankSmsAccessTile extends StatelessWidget {
  const BankSmsAccessTile({super.key});

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return const SizedBox.shrink();
    }
    return ListTile(
      leading: const Icon(Icons.sms_outlined),
      title: const Text(
        'Bank SMS access',
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () async {
        if (await Permission.sms.isGranted) {
          await openAppSettings();
        } else if (context.mounted &&
            await AppPermissionService.requestSmsPermissionWithDisclosure(
              context,
            ) &&
            context.mounted) {
          await AppPermissionService.requestNotificationPermission(context);
        }
      },
    );
  }
}

class DeleteAccountTile extends StatelessWidget {
  const DeleteAccountTile({super.key});

  @override
  Widget build(BuildContext context) {
    const email = 'expencircle.help@gmail.com';
    return ListTile(
      leading: const Icon(Icons.person_remove_outlined),
      title: Text(
        'Delete account',
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: Theme.of(context).colorScheme.error,
        ),
      ),
      onTap:
          () => showDialog<void>(
            context: context,
            builder:
                (dialog) => AlertDialog(
                  title: const Text('Request account deletion'),
                  content: const SingleChildScrollView(
                    child: SelectableText(
                      'Export your records first. Cancel recurring payments separately.\n\n'
                      'Send “Delete my ExpenCircle account” from your registered address to $email. '
                      'We verify ownership before deleting your account and personal cloud data. Shared, payment and legal records may be retained. Clear local data on your devices separately.\n\n'
                      'You must send the email to submit your request.',
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialog),
                      child: const Text('Cancel'),
                    ),
                    TextButton(
                      onPressed:
                          () => launchUrl(
                            Uri.https('www.expencircle.com', '/delete-account'),
                          ),
                      child: const Text('Details'),
                    ),
                    FilledButton(
                      onPressed: () async {
                        try {
                          if (await launchUrl(
                            Uri.parse(
                              'mailto:$email?subject=Delete%20my%20ExpenCircle%20account',
                            ),
                          )) {
                            return;
                          }
                        } catch (_) {
                          /* Keep the address available for manual requests. */
                        }
                        if (dialog.mounted) {
                          await showDialog<void>(
                            context: dialog,
                            builder:
                                (ctx) => AlertDialog(
                                  content: const SelectableText(
                                    'No email app opened. Send your request to $email from your registered email.',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(ctx),
                                      child: const Text('OK'),
                                    ),
                                  ],
                                ),
                          );
                        }
                      },
                      child: const Text('Draft email'),
                    ),
                  ],
                ),
          ),
    );
  }
}
