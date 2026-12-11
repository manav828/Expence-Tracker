import 'package:flutter/material.dart';

import '../services/family_finance.dart';

class TransactionDetailsExpander extends StatelessWidget {
  const TransactionDetailsExpander({
    super.key,
    required this.hidden,
    required this.onHiddenChanged,
    required this.hasReceipt,
    required this.receipt,
  });

  final bool? hidden;
  final ValueChanged<bool> onHiddenChanged;
  final bool hasReceipt;
  final Widget receipt;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: FamilyFinance.instance,
    builder: (context, _) {
      final family = FamilyFinance.instance;
      final isHidden = hidden ?? (family.home?['hidden'] == true);
      final status = [
        if (family.requiresCloud && isHidden) 'Hidden from family',
        if (hasReceipt) 'Receipt attached',
      ];
      return ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text(family.requiresCloud ? 'Receipt & privacy' : 'Receipt'),
        subtitle: status.isEmpty ? null : Text(status.join(' · ')),
        children: [
          if (family.requiresCloud)
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Row(
                children: [
                  Flexible(child: Text('Hide this transaction')),
                  SizedBox(width: 6),
                  Tooltip(
                    message:
                        'Only you see the details. The amount counts in family totals.',
                    triggerMode: TooltipTriggerMode.tap,
                    child: Icon(Icons.info_outline, size: 18),
                  ),
                ],
              ),
              value: isHidden,
              onChanged: onHiddenChanged,
            ),
          receipt,
        ],
      );
    },
  );
}
