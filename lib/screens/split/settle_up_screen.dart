import 'package:expense_tracker/widgets/walkthrough.dart';
import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/split_provider.dart';
import '../../providers/expense_provider.dart';
import '../../models/split_models.dart';
import '../../models/expense.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';

class SettleUpScreen extends StatefulWidget {
  final Debt debt;
  final Map<String, String> memberMap;
  final String groupId;
  const SettleUpScreen({
    super.key,
    required this.debt,
    required this.memberMap,
    required this.groupId,
  });
  @override
  State<SettleUpScreen> createState() => _SettleUpScreenState();
}

class _SettleUpScreenState extends State<SettleUpScreen> {
  late TextEditingController _amountCtrl;
  final _noteCtrl = TextEditingController();
  bool _isLoading = false;
  bool _recordToPersonal = true;
  late String _selectedFromMemberId;
  late String _selectedToMemberId;
  static const _primaryColor = AppColors.primary;

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController(
      text: widget.debt.amount.toStringAsFixed(2),
    );
    _selectedFromMemberId = widget.debt.fromMemberId;
    _selectedToMemberId = widget.debt.toMemberId;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fromDisplayName =
        widget.debt.fromGroupName ??
        (widget.memberMap[_selectedFromMemberId] ?? _selectedFromMemberId);
    final toDisplayName =
        widget.debt.toGroupName ??
        (widget.memberMap[_selectedToMemberId] ?? _selectedToMemberId);
    final fmt = NumberFormat('#,##0.00');

    final fromMembers =
        widget.debt.fromGroupMemberIds ?? [_selectedFromMemberId];
    final toMembers = widget.debt.toGroupMemberIds ?? [_selectedToMemberId];

    return Walkthrough('split.payment', child: Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      decoration: BoxDecoration(
        color: AppPalette.adapt(
          context,
          Color(0xFFFAF3EB),
          AppColorRole.background,
        ),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.black12,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Record Settlement',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                  if (widget.debt.isFromGroup || widget.debt.isToGroup)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF426F8C).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.merge_type,
                            size: 14,
                            color: AppPalette.adapt(
                              context,
                              Color(0xFF426F8C),
                              AppColorRole.secondary,
                            ),
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Combined Group',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppPalette.adapt(
                                context,
                                Color(0xFF426F8C),
                                AppColorRole.secondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: _MemberChip(
                            name: fromDisplayName,
                            color: Colors.red,
                            isGroup: widget.debt.isFromGroup,
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 10),
                          child: Icon(
                            Icons.arrow_forward,
                            color: AppPalette.adapt(
                              context,
                              Color(0xFF6D7A72),
                              AppColorRole.muted,
                            ),
                          ),
                        ),
                        Flexible(
                          child: _MemberChip(
                            name: toDisplayName,
                            color: _primaryColor,
                            isGroup: widget.debt.isToGroup,
                          ),
                        ),
                      ],
                    ),
                    if (widget.debt.isFromGroup || widget.debt.isToGroup) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Settling this will update the combined balance for the group while attributing payment to the selected member.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppPalette.adapt(
                            context,
                            Colors.grey.shade700,
                            AppColorRole.muted,
                          ),
                          height: 1.3,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ],
                ),
              ),

              // Payer Member Selection for Combined Groups
              if (widget.debt.isFromGroup && fromMembers.length > 1) ...[
                const SizedBox(height: 16),
                Text(
                  'Payment Made By (${widget.debt.fromGroupName}):',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppPalette.adapt(
                      context,
                      Color(0xFF334155),
                      AppColorRole.secondaryText,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children:
                      fromMembers.map((mId) {
                        final isSelected = _selectedFromMemberId == mId;
                        final name = widget.memberMap[mId] ?? mId;
                        return ChoiceChip(
                          label: Text(name),
                          selected: isSelected,
                          selectedColor: AppColors.primary,
                          labelStyle: TextStyle(
                            color:
                                isSelected
                                    ? Colors.white
                                    : AppPalette.adapt(
                                      context,
                                      const Color(0xFF212510),
                                      AppColorRole.text,
                                    ),
                            fontWeight:
                                isSelected ? FontWeight.w700 : FontWeight.w500,
                            fontSize: 12.5,
                          ),
                          onSelected: (val) {
                            if (val)
                              setState(() => _selectedFromMemberId = mId);
                          },
                        );
                      }).toList(),
                ),
              ],

              // Receiver Member Selection for Combined Groups
              if (widget.debt.isToGroup && toMembers.length > 1) ...[
                const SizedBox(height: 16),
                Text(
                  'Payment Received By (${widget.debt.toGroupName}):',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppPalette.adapt(
                      context,
                      Color(0xFF334155),
                      AppColorRole.secondaryText,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children:
                      toMembers.map((mId) {
                        final isSelected = _selectedToMemberId == mId;
                        final name = widget.memberMap[mId] ?? mId;
                        return ChoiceChip(
                          label: Text(name),
                          selected: isSelected,
                          selectedColor: AppColors.primary,
                          labelStyle: TextStyle(
                            color:
                                isSelected
                                    ? Colors.white
                                    : AppPalette.adapt(
                                      context,
                                      const Color(0xFF212510),
                                      AppColorRole.text,
                                    ),
                            fontWeight:
                                isSelected ? FontWeight.w700 : FontWeight.w500,
                            fontSize: 12.5,
                          ),
                          onSelected: (val) {
                            if (val) setState(() => _selectedToMemberId = mId);
                          },
                        );
                      }).toList(),
                ),
              ],

              const SizedBox(height: 18),
              TourTip(1, 'Record a payment', 'Enter the amount already paid, in full or in part. This records a payment without transferring money.', child: TextField(
                controller: _amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                ),
                decoration: InputDecoration(
                  labelText: 'Amount (₹)',
                  prefixIcon: Icon(
                    Icons.currency_rupee,
                    color: AppPalette.adapt(
                      context,
                      AppColors.primary,
                      AppColorRole.accent,
                    ),
                  ),
                  helperText:
                      'You can enter a partial amount to settle partially',
                  helperStyle: TextStyle(
                    fontSize: 11,
                    color: AppPalette.adapt(
                      context,
                      Colors.grey.shade600,
                      AppColorRole.muted,
                    ),
                  ),
                  filled: true,
                  fillColor: AppPalette.adapt(
                    context,
                    Colors.white,
                    AppColorRole.surface,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: _primaryColor,
                      width: 1.5,
                    ),
                  ),
                ),
              )),
              const SizedBox(height: 12),
              TourTip(2, 'Add a note', 'Record how you paid so the group can identify this settlement.', child: TextField(
                controller: _noteCtrl,
                decoration: InputDecoration(
                  labelText: 'Note (optional)',
                  hintText: 'e.g. Paid via UPI / Cash',
                  prefixIcon: Icon(
                    Icons.notes_outlined,
                    color: AppPalette.adapt(
                      context,
                      Color(0xFF6D7A72),
                      AppColorRole.muted,
                    ),
                  ),
                  filled: true,
                  fillColor: AppPalette.adapt(
                    context,
                    Colors.white,
                    AppColorRole.surface,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: _primaryColor,
                      width: 1.5,
                    ),
                  ),
                ),
              )),
              const SizedBox(height: 18),

              // Save to Personal Expenses Switch
              Container(
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.2),
                  ),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.account_balance_wallet_outlined,
                      color: AppPalette.adapt(
                        context,
                        AppColors.primary,
                        AppColorRole.accent,
                      ),
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Save to Personal Expenses',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: AppPalette.adapt(
                                context,
                                Color(0xFF212510),
                                AppColorRole.text,
                              ),
                            ),
                          ),
                          Text(
                            'Auto-logs under category "Travel" with trip note',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppPalette.adapt(
                                context,
                                Color(0xFF6D7A72),
                                AppColorRole.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch.adaptive(
                      value: _recordToPersonal,
                      activeColor: AppPalette.adapt(
                        context,
                        AppColors.primary,
                        AppColorRole.accent,
                      ),
                      onChanged: (v) => setState(() => _recordToPersonal = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  onPressed:
                      _isLoading
                          ? null
                          : () async {
                            final amount = double.tryParse(
                              _amountCtrl.text.trim(),
                            );
                            if (amount == null || amount <= 0) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Enter a valid amount'),
                                ),
                              );
                              return;
                            }
                            if (_selectedFromMemberId == _selectedToMemberId) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Payer and receiver cannot be the same member',
                                  ),
                                ),
                              );
                              return;
                            }
                            final messenger = ScaffoldMessenger.of(context);
                            final nav = Navigator.of(context);
                            setState(() => _isLoading = true);
                            try {
                              final splitProv = context.read<SplitProvider>();
                              final expenseProv =
                                  context.read<ExpenseProvider>();
                              await splitProv.recordSettlement(
                                groupId: widget.groupId,
                                fromMemberId: _selectedFromMemberId,
                                toMemberId: _selectedToMemberId,
                                amount: amount,
                                note:
                                    _noteCtrl.text.trim().isEmpty
                                        ? null
                                        : _noteCtrl.text.trim(),
                                fromSettlementGroupId:
                                    widget.debt.fromSettlementGroupId,
                                toSettlementGroupId:
                                    widget.debt.toSettlementGroupId,
                              );

                              if (_recordToPersonal && mounted) {
                                final groupName =
                                    splitProv.groups
                                        .firstWhere(
                                          (g) => g.id == widget.groupId,
                                          orElse:
                                              () => SplitGroup(
                                                id: widget.groupId,
                                                name: 'Trip',
                                                createdBy: '',
                                                inviteCode: '',
                                                createdAt: DateTime.now(),
                                              ),
                                        )
                                        .name;
                                final fromName =
                                    widget.memberMap[_selectedFromMemberId] ??
                                    'Someone';
                                final toName =
                                    widget.memberMap[_selectedToMemberId] ??
                                    'Someone';
                                final myName =
                                    splitProv.currentMemberName
                                        ?.trim()
                                        .toLowerCase();
                                final isMePayer =
                                    myName != null &&
                                    fromName.trim().toLowerCase() == myName;

                                await expenseProv.addExpense(
                                  Expense(
                                    amount: amount,
                                    category: 'Travel',
                                    paymentMethod: 'UPI',
                                    comment:
                                        isMePayer
                                            ? 'Trip: $groupName - Settlement to $toName'
                                            : 'Trip: $groupName - Settlement from $fromName',
                                    expenseDate:
                                        DateTime.now().millisecondsSinceEpoch,
                                    createdAt:
                                        DateTime.now().millisecondsSinceEpoch,
                                    updatedAt:
                                        DateTime.now().millisecondsSinceEpoch,
                                    type:
                                        isMePayer
                                            ? TransactionType.expense
                                            : TransactionType.income,
                                  ),
                                );
                              }

                              if (mounted) {
                                nav.pop(amount);
                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      _recordToPersonal
                                          ? 'Settlement of ₹${fmt.format(amount)} recorded & saved to Travel!'
                                          : 'Settlement of ₹${fmt.format(amount)} recorded!',
                                    ),
                                    backgroundColor: _primaryColor,
                                  ),
                                );
                              }
                            } catch (e) {
                              if (mounted) {
                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Text('Error: $e'),
                                    backgroundColor: Colors.red,
                                  ),
                                );
                              }
                            }
                            if (mounted) {
                              setState(() => _isLoading = false);
                            }
                          },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primaryColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child:
                      _isLoading
                          ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                          : const Text(
                            'Mark as Settled',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                ),
              ),
            ],
          ),
        ),
      ),
    ));
  }
}

class _MemberChip extends StatelessWidget {
  final String name;
  final Color color;
  final bool isGroup;

  const _MemberChip({
    required this.name,
    required this.color,
    this.isGroup = false,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color.withValues(alpha: 0.3)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isGroup) ...[
          Icon(Icons.group, size: 14, color: color),
          const SizedBox(width: 5),
        ],
        Flexible(
          child: Text(
            name,
            style: TextStyle(fontWeight: FontWeight.w700, color: color),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    ),
  );
}
