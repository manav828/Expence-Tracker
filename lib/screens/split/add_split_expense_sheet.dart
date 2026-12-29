import 'package:expense_tracker/services/usage_metrics.dart';
import 'package:expense_tracker/widgets/walkthrough.dart';
import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/split_provider.dart';
import '../../models/split_models.dart';
import '../../services/cloudflare_r2_service.dart';
import '../../widgets/receipt_attachment_sheet.dart';
import 'widgets/split_modal_error_banner.dart';
import '../../core/theme/app_colors.dart';

class AddSplitExpenseSheet extends StatefulWidget {
  final String groupId;
  final List<SplitMember> members;
  final String? currentMemberId;
  final String? currentMemberName;
  final SplitExpense? expenseToEdit;

  const AddSplitExpenseSheet({
    super.key,
    required this.groupId,
    required this.members,
    this.currentMemberId,
    this.currentMemberName,
    this.expenseToEdit,
  });

  @override
  State<AddSplitExpenseSheet> createState() => _AddSplitExpenseSheetState();
}

class _AddSplitExpenseSheetState extends State<AddSplitExpenseSheet> {
  final _titleCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  SplitType _splitType = SplitType.equal;
  String? _paidByMemberId;
  String? _addedByMemberId;
  Set<String> _includedMembers = {};
  final Set<String> _expandedExpenseGroups = {};
  final Map<String, TextEditingController> _customAmountCtrls = {};
  final Map<String, TextEditingController> _percentCtrls = {};
  String? _receiptUrl;
  String? _newlyUploadedReceiptUrl;
  bool _isSaved = false;
  bool _isLoading = false;
  String? _formError;

  static const _primaryColor = AppColors.primary;

  @override
  void initState() {
    super.initState();
    _includedMembers = widget.members.map((m) => m.id).toSet();
    for (final m in widget.members) {
      final customCtrl = TextEditingController();
      final pctCtrl = TextEditingController(text: '0');
      customCtrl.addListener(_onShareValuesChanged);
      pctCtrl.addListener(_onShareValuesChanged);
      _customAmountCtrls[m.id] = customCtrl;
      _percentCtrls[m.id] = pctCtrl;
    }
    _amountCtrl.addListener(_onShareValuesChanged);

    if (widget.expenseToEdit != null) {
      final exp = widget.expenseToEdit!;
      _titleCtrl.text = exp.title;
      _amountCtrl.text = exp.totalAmount.toStringAsFixed(2);
      _noteCtrl.text = exp.note ?? '';
      _receiptUrl = exp.receiptUrl;
      _splitType = exp.splitType;
      _paidByMemberId = exp.paidByMemberId;
      _addedByMemberId = exp.addedByMemberId;
      _loadExistingShares(exp.id, exp.totalAmount);
    } else {
      final currentMember =
          widget.members
              .where((m) => m.id == widget.currentMemberId)
              .firstOrNull ??
          widget.members
              .where(
                (m) =>
                    m.name.toLowerCase() ==
                    widget.currentMemberName?.toLowerCase(),
              )
              .firstOrNull;
      _paidByMemberId = currentMember?.id ?? widget.members.first.id;
      _addedByMemberId = currentMember?.id;
    }
  }

  void _onShareValuesChanged() {
    if (mounted) {
      setState(() {
        _formError = null;
      });
    }
  }

  Future<void> _loadExistingShares(String expenseId, double total) async {
    try {
      final shares = await context.read<SplitProvider>().getSharesForExpense(
        expenseId,
      );
      if (!mounted || shares.isEmpty) return;

      setState(() {
        _includedMembers = shares.map((s) => s.memberId).toSet();
        for (final s in shares) {
          if (_customAmountCtrls.containsKey(s.memberId)) {
            _customAmountCtrls[s.memberId]!.text = s.shareAmount
                .toStringAsFixed(2);
          }
          if (_percentCtrls.containsKey(s.memberId) && total > 0) {
            final pct = (s.shareAmount / total) * 100;
            _percentCtrls[s.memberId]!.text = pct.toStringAsFixed(1);
          }
        }
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    if (!_isSaved && _newlyUploadedReceiptUrl != null) {
      CloudflareR2Service.instance.deleteByUrl(_newlyUploadedReceiptUrl!);
    }
    _amountCtrl.removeListener(_onShareValuesChanged);
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    for (final c in _customAmountCtrls.values) {
      c.removeListener(_onShareValuesChanged);
      c.dispose();
    }
    for (final c in _percentCtrls.values) {
      c.removeListener(_onShareValuesChanged);
      c.dispose();
    }
    super.dispose();
  }

  Map<String, double> _buildShares(double total) {
    final included = _includedMembers.toList();
    if (included.isEmpty) return {};

    if (_splitType == SplitType.equal) {
      final totalCents = (total * 100).round();
      final count = included.length;
      final baseCents = totalCents ~/ count;
      final remainderCents = totalCents % count;
      final result = <String, double>{};
      for (var i = 0; i < count; i++) {
        final cents = baseCents + (i < remainderCents ? 1 : 0);
        result[included[i]] = cents / 100.0;
      }
      return result;
    } else if (_splitType == SplitType.unequal) {
      return {
        for (final id in included)
          id:
              ((double.tryParse(_customAmountCtrls[id]?.text ?? '0') ?? 0.0) < 0
                  ? 0.0
                  : (double.tryParse(_customAmountCtrls[id]?.text ?? '0') ??
                      0.0)),
      };
    } else {
      // Percentage split: distribute exact cents, remainder to last member
      final count = included.length;
      var allocatedCents = 0;
      final totalCents = (total * 100).round();
      final result = <String, double>{};

      for (var i = 0; i < count; i++) {
        final id = included[i];
        var pct = double.tryParse(_percentCtrls[id]?.text ?? '0') ?? 0.0;
        if (pct < 0) pct = 0;
        if (i == count - 1) {
          final cents = totalCents - allocatedCents;
          result[id] = (cents > 0 ? cents : 0) / 100.0;
        } else {
          final cents = (totalCents * (pct / 100.0)).round();
          allocatedCents += cents;
          result[id] = cents / 100.0;
        }
      }
      return result;
    }
  }

  bool _validateShares(double total, Map<String, double> shares) {
    if (shares.isEmpty) return false;
    if (shares.values.any((s) => s < 0)) return false;

    if (_splitType == SplitType.percentage) {
      final totalPct = _includedMembers.fold<double>(
        0.0,
        (sum, id) =>
            sum + (double.tryParse(_percentCtrls[id]?.text ?? '0') ?? 0.0),
      );
      if ((totalPct - 100.0).abs() > 0.15) {
        return false;
      }
    }

    final sum = shares.values.fold(0.0, (a, b) => a + b);
    return (sum - total).abs() <= 0.02;
  }

  Future<void> _submit() async {
    final title = _titleCtrl.text.trim();
    final amount = double.tryParse(_amountCtrl.text.trim());
    if (title.isEmpty) {
      _showError('Enter a title');
      return;
    }
    if (amount == null || amount <= 0) {
      _showError('Enter a valid amount');
      return;
    }
    if (widget.expenseToEdit == null && _addedByMemberId == null) {
      _showError('Join the group before adding an expense');
      return;
    }
    if (_paidByMemberId == null) {
      _showError('Select who paid');
      return;
    }
    if (_includedMembers.isEmpty) {
      _showError('Select at least one member to split with');
      return;
    }
    final shares = _buildShares(amount);
    if (!_validateShares(amount, shares)) {
      if (_splitType == SplitType.percentage) {
        _showError('Percentages must add up to 100%');
      } else {
        _showError('Split amounts must sum to ₹${amount.toStringAsFixed(2)}');
      }
      return;
    }
    setState(() {
      _formError = null;
      _isLoading = true;
    });
    try {
      if (widget.expenseToEdit != null) {
        await context.read<SplitProvider>().updateExpense(
          groupId: widget.groupId,
          expenseId: widget.expenseToEdit!.id,
          title: title,
          totalAmount: amount,
          paidByMemberId: _paidByMemberId!,
          splitType: _splitType,
          shares: shares,
          category: widget.expenseToEdit!.category,
          note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
          receiptUrl: _receiptUrl,
        );
      } else {
        await context.read<SplitProvider>().addExpense(
          groupId: widget.groupId,
          title: title,
          totalAmount: amount,
          paidByMemberId: _paidByMemberId!,
          splitType: _splitType,
          shares: shares,
          note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
          receiptUrl: _receiptUrl,
          addedByMemberId: _addedByMemberId!,
        );
      }
      _isSaved = true;
      UsageMetrics.record(UsageEvent.splitSaved);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (_newlyUploadedReceiptUrl != null) {
        CloudflareR2Service.instance.deleteByUrl(_newlyUploadedReceiptUrl!);
        _newlyUploadedReceiptUrl = null;
        if (mounted) setState(() => _receiptUrl = null);
      }
      _showError('Failed to save expense: $e');
    }
    if (mounted) setState(() => _isLoading = false);
  }

  void _showError(String msg) {
    if (!mounted) return;
    setState(() => _formError = msg);
  }

  Future<void> _confirmDelete() async {
    if (widget.expenseToEdit == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            backgroundColor: AppPalette.adapt(
              context,
              Colors.white,
              AppColorRole.surface,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: const Text('Delete Expense?'),
            content: Text(
              'Are you sure you want to delete "${widget.expenseToEdit!.title}" from this group?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(
                  'Cancel',
                  style: TextStyle(
                    color: AppPalette.adapt(
                      context,
                      Color(0xFF6D7A72),
                      AppColorRole.muted,
                    ),
                  ),
                ),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppPalette.adapt(
                    context,
                    const Color(0xFFA63832),
                    AppColorRole.danger,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text(
                  'Delete',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
    );

    if (confirm == true && mounted) {
      setState(() {
      _formError = null;
      _isLoading = true;
    });
      try {
        final expenseId = widget.expenseToEdit!.id;
        final receipt = _receiptUrl;
        await context.read<SplitProvider>().deleteExpense(
          widget.groupId,
          expenseId,
        );
        if (receipt != null && receipt.isNotEmpty) {
          CloudflareR2Service.instance.deleteByUrl(receipt);
        }
        if (mounted) {
          Navigator.pop(context, true);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Expense deleted from group'),
              backgroundColor: AppPalette.adapt(
                context,
                Color(0xFFA63832),
                AppColorRole.danger,
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          _showError('Failed to delete expense: $e');
          setState(() => _isLoading = false);
        }
      }
    }
  }

  Widget _buildAllocationBanner(double total) {
    if (_splitType == SplitType.equal || total <= 0) {
      return const SizedBox.shrink();
    }

    if (_splitType == SplitType.unequal) {
      final allocated = _includedMembers.fold<double>(
        0.0,
        (sum, id) =>
            sum + (double.tryParse(_customAmountCtrls[id]?.text ?? '0') ?? 0.0),
      );
      final remaining = total - allocated;
      final isMatch = remaining.abs() <= 0.02;

      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color:
              isMatch
                  ? AppPalette.adapt(
                    context,
                    const Color(0xFFECECCE),
                    AppColorRole.subtle,
                  )
                  : AppPalette.adapt(
                    context,
                    const Color(0xFFFFEBEE),
                    AppColorRole.subtle,
                  ),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isMatch ? const Color(0xFF81C784) : const Color(0xFFE57373),
          ),
        ),
        child: Row(
          children: [
            Icon(
              isMatch ? Icons.check_circle : Icons.info_outline,
              size: 18,
              color:
                  isMatch ? const Color(0xFF2E7D32) : const Color(0xFFC62828),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                isMatch
                    ? 'Split matches total (₹${total.toStringAsFixed(2)})'
                    : 'Allocated: ₹${allocated.toStringAsFixed(2)} / ₹${total.toStringAsFixed(2)}  •  Remaining: ₹${remaining.toStringAsFixed(2)}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color:
                      isMatch
                          ? const Color(0xFF2E7D32)
                          : const Color(0xFFC62828),
                ),
              ),
            ),
          ],
        ),
      );
    } else {
      // Percentage
      final allocatedPct = _includedMembers.fold<double>(
        0.0,
        (sum, id) =>
            sum + (double.tryParse(_percentCtrls[id]?.text ?? '0') ?? 0.0),
      );
      final remainingPct = 100.0 - allocatedPct;
      final isMatch = remainingPct.abs() <= 0.05;

      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color:
              isMatch
                  ? AppPalette.adapt(
                    context,
                    const Color(0xFFECECCE),
                    AppColorRole.subtle,
                  )
                  : AppPalette.adapt(
                    context,
                    const Color(0xFFFFEBEE),
                    AppColorRole.subtle,
                  ),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isMatch ? const Color(0xFF81C784) : const Color(0xFFE57373),
          ),
        ),
        child: Row(
          children: [
            Icon(
              isMatch ? Icons.check_circle : Icons.info_outline,
              size: 18,
              color:
                  isMatch ? const Color(0xFF2E7D32) : const Color(0xFFC62828),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                isMatch
                    ? 'Total matches 100%'
                    : 'Allocated: ${allocatedPct.toStringAsFixed(1)}% / 100%  •  Remaining: ${remainingPct.toStringAsFixed(1)}%',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color:
                      isMatch
                          ? const Color(0xFF2E7D32)
                          : const Color(0xFFC62828),
                ),
              ),
            ),
          ],
        ),
      );
    }
  }

  IconData _getExpenseGroupIcon(String? icon) {
    switch (icon) {
      case 'family':
        return Icons.family_restroom;
      case 'friends':
        return Icons.people;
      case 'work':
        return Icons.work;
      case 'roommates':
        return Icons.home;
      case 'travel':
        return Icons.flight;
      case 'food':
        return Icons.restaurant;
      default:
        return Icons.group;
    }
  }

  Widget _buildParticipantsSection(
    List<_FolderGroupItem> folderGroups,
    double currentTotal,
  ) {
    final Set<String> groupedMemberIds = {};
    for (final fg in folderGroups) {
      groupedMemberIds.addAll(fg.memberIds);
    }

    final ungroupedMembers =
        widget.members.where((m) => !groupedMemberIds.contains(m.id)).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Split with',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
                color: AppPalette.adapt(
                  context,
                  Color(0xFF212510),
                  AppColorRole.text,
                ),
              ),
            ),
            Text(
              '${_includedMembers.length} of ${widget.members.length} selected',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppPalette.adapt(
                  context,
                  Color(0xFF64748B),
                  AppColorRole.muted,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _buildAllocationBanner(currentTotal),

        // If no groups exist, render flat list
        if (folderGroups.isEmpty) ...[
          ...widget.members.map(
            (m) => _MemberSplitRow(
              member: m,
              included: _includedMembers.contains(m.id),
              splitType: _splitType,
              customCtrl: _customAmountCtrls[m.id]!,
              percentCtrl: _percentCtrls[m.id]!,
              onToggle:
                  (v) => setState(() {
                    if (v) {
                      _includedMembers.add(m.id);
                    } else {
                      _includedMembers.remove(m.id);
                    }
                  }),
            ),
          ),
        ] else ...[
          // 1. Individual / Ungrouped Members on TOP
          if (ungroupedMembers.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 6),
              child: Row(
                children: [
                  Icon(
                    Icons.person_outline,
                    size: 15,
                    color: AppPalette.adapt(
                      context,
                      Color(0xFF64748B),
                      AppColorRole.muted,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Individual Members (${ungroupedMembers.length})',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF64748B),
                        AppColorRole.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ...ungroupedMembers.map(
              (m) => _MemberSplitRow(
                member: m,
                included: _includedMembers.contains(m.id),
                splitType: _splitType,
                customCtrl: _customAmountCtrls[m.id]!,
                percentCtrl: _percentCtrls[m.id]!,
                onToggle:
                    (v) => setState(() {
                      if (v) {
                        _includedMembers.add(m.id);
                      } else {
                        _includedMembers.remove(m.id);
                      }
                    }),
              ),
            ),
          ],

          // 2. Groups BELOW Individual Members (sleek & compact)
          if (folderGroups.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 6),
              child: Row(
                children: [
                  Icon(
                    Icons.folder_outlined,
                    size: 15,
                    color: AppPalette.adapt(
                      context,
                      Color(0xFF64748B),
                      AppColorRole.muted,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Groups (${folderGroups.length})',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF64748B),
                        AppColorRole.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ...folderGroups.map((group) {
              final groupMembers =
                  widget.members
                      .where((m) => group.memberIds.contains(m.id))
                      .toList();
              if (groupMembers.isEmpty) return const SizedBox.shrink();

              final selectedCount =
                  groupMembers
                      .where((m) => _includedMembers.contains(m.id))
                      .length;
              final bool? isGroupChecked =
                  selectedCount == 0
                      ? false
                      : (selectedCount == groupMembers.length ? true : null);

              final isCollapsed = !_expandedExpenseGroups.contains(group.id);

              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Sleek, compact folder header
                    Container(
                      decoration: BoxDecoration(
                        color:
                            isGroupChecked != false
                                ? AppPalette.adapt(
                                  context,
                                  const Color(0xFFEFF0D8),
                                  AppColorRole.subtle,
                                ).withValues(alpha: 0.6)
                                : AppPalette.adapt(
                                  context,
                                  const Color(0xFFF8FAFC),
                                  AppColorRole.subtle,
                                ),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color:
                              isGroupChecked != false
                                  ? AppColors.primary.withValues(alpha: 0.3)
                                  : AppPalette.adapt(
                                    context,
                                    const Color(0xFFE2E8F0),
                                    AppColorRole.subtle,
                                  ),
                        ),
                      ),
                      child: InkWell(
                        onTap:
                            () => setState(() {
                              if (isCollapsed) {
                                _expandedExpenseGroups.add(group.id);
                              } else {
                                _expandedExpenseGroups.remove(group.id);
                              }
                            }),
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                group.icon != null && group.icon != 'folder'
                                    ? _getExpenseGroupIcon(group.icon)
                                    : (isCollapsed
                                        ? Icons.folder_rounded
                                        : Icons.folder_open_rounded),
                                size: 18,
                                color: AppPalette.adapt(
                                  context,
                                  AppColors.primary,
                                  AppColorRole.accent,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        group.name,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                          color: AppPalette.adapt(
                                            context,
                                            Color(0xFF0F172A),
                                            AppColorRole.text,
                                          ),
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      '($selectedCount/${groupMembers.length})',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color:
                                            isGroupChecked != false
                                                ? AppPalette.adapt(
                                                  context,
                                                  AppColors.primary,
                                                  AppColorRole.accent,
                                                )
                                                : AppPalette.adapt(
                                                  context,
                                                  const Color(0xFF64748B),
                                                  AppColorRole.muted,
                                                ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                isCollapsed
                                    ? Icons.keyboard_arrow_right_rounded
                                    : Icons.keyboard_arrow_down_rounded,
                                size: 18,
                                color: AppPalette.adapt(
                                  context,
                                  const Color(0xFF64748B),
                                  AppColorRole.muted,
                                ),
                              ),
                              const SizedBox(width: 2),
                              // Tristate Group Checkbox
                              Checkbox(
                                tristate: true,
                                value: isGroupChecked,
                                activeColor: AppPalette.adapt(
                                  context,
                                  AppColors.primary,
                                  AppColorRole.accent,
                                ),
                                visualDensity: VisualDensity.compact,
                                onChanged:
                                    (_) => setState(() {
                                      if (isGroupChecked == true ||
                                          isGroupChecked == null) {
                                        // Deselect all members in this group
                                        for (final m in groupMembers) {
                                          _includedMembers.remove(m.id);
                                        }
                                      } else {
                                        // Select all members in this group
                                        for (final m in groupMembers) {
                                          _includedMembers.add(m.id);
                                        }
                                      }
                                    }),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    // Sub-members with compact Tree Lines
                    if (!isCollapsed) ...[
                      ...groupMembers.asMap().entries.map((entry) {
                        final i = entry.key;
                        final m = entry.value;
                        final isLast = (i == groupMembers.length - 1);

                        return IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Compact tree connector line
                              SizedBox(
                                width: 22,
                                child: CustomPaint(
                                  painter: _TreeBranchPainter(isLast: isLast),
                                ),
                              ),
                              // The individual member row
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: _MemberSplitRow(
                                    member: m,
                                    included: _includedMembers.contains(m.id),
                                    splitType: _splitType,
                                    customCtrl: _customAmountCtrls[m.id]!,
                                    percentCtrl: _percentCtrls[m.id]!,
                                    onToggle:
                                        (v) => setState(() {
                                          if (v) {
                                            _includedMembers.add(m.id);
                                          } else {
                                            _includedMembers.remove(m.id);
                                          }
                                        }),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              );
            }),
          ],
        ],
      ],
    );
  }

  Widget _buildReceiptSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Bill & Receipt',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: AppPalette.adapt(
                  context,
                  Color(0xFF212510),
                  AppColorRole.text,
                ),
              ),
            ),
            if (_receiptUrl != null)
              TextButton(
                onPressed: () {
                  if (_newlyUploadedReceiptUrl != null &&
                      _newlyUploadedReceiptUrl == _receiptUrl) {
                    CloudflareR2Service.instance.deleteByUrl(
                      _newlyUploadedReceiptUrl!,
                    );
                    _newlyUploadedReceiptUrl = null;
                  }
                  setState(() => _receiptUrl = null);
                },
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(
                  'Remove Bill',
                  style: TextStyle(
                    color: Colors.red,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (_receiptUrl == null)
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () async {
              final chosen = await showModalBottomSheet<String>(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (_) => ReceiptAttachmentSheet(groupId: widget.groupId),
              );
              if (chosen != null && chosen.isNotEmpty) {
                setState(() {
                  _receiptUrl = chosen;
                  _newlyUploadedReceiptUrl = chosen;
                });
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: AppPalette.adapt(
                  context,
                  Colors.white,
                  AppColorRole.surface,
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppPalette.adapt(
                    context,
                    const Color(0xFFCBD5E1),
                    AppColorRole.outline,
                  ),
                  width: 1.2,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _primaryColor.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.receipt_long_outlined,
                      color: AppPalette.adapt(
                        context,
                        AppColors.primary,
                        AppColorRole.accent,
                      ),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Attach Bill or Receipt Photo',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: AppPalette.adapt(
                              context,
                              AppColors.primary,
                              AppColorRole.accent,
                            ),
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Upload photo or take picture',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppPalette.adapt(
                              context,
                              Color(0xFF64748B),
                              AppColorRole.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.add_circle_outline,
                    color: AppPalette.adapt(
                      context,
                      AppColors.primary,
                      AppColorRole.accent,
                    ),
                    size: 20,
                  ),
                ],
              ),
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppPalette.adapt(
                context,
                Colors.white,
                AppColorRole.surface,
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: _primaryColor.withValues(alpha: 0.4),
                width: 1.5,
              ),
            ),
            child: Row(
              children: [
                GestureDetector(
                  onTap:
                      () => FullScreenReceiptViewer.show(
                        context,
                        imageUrl: _receiptUrl!,
                        title:
                            _titleCtrl.text.trim().isNotEmpty
                                ? _titleCtrl.text.trim()
                                : 'Receipt',
                      ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 54,
                      height: 54,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ReceiptImage(
                            _receiptUrl!,
                            fit: BoxFit.cover,
                            errorBuilder:
                                (_, __, ___) => Container(
                                  color: AppPalette.adapt(
                                    context,
                                    Colors.grey.shade200,
                                    AppColorRole.subtle,
                                  ),
                                  child: const Icon(
                                    Icons.broken_image,
                                    size: 20,
                                    color: Colors.grey,
                                  ),
                                ),
                          ),
                          Container(
                            color: Colors.black.withValues(alpha: 0.2),
                            child: const Icon(
                              Icons.zoom_in,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.check_circle,
                            color: AppPalette.adapt(
                              context,
                              AppColors.primary,
                              AppColorRole.accent,
                            ),
                            size: 15,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Receipt Attached',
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
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Receipt attached securely',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppPalette.adapt(
                            context,
                            Color(0xFF64748B),
                            AppColorRole.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed:
                      () => FullScreenReceiptViewer.show(
                        context,
                        imageUrl: _receiptUrl!,
                        title:
                            _titleCtrl.text.trim().isNotEmpty
                                ? _titleCtrl.text.trim()
                                : 'Receipt',
                      ),
                  child: Text(
                    'View',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      color: AppPalette.adapt(
                        context,
                        AppColors.primary,
                        AppColorRole.accent,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentTotal = double.tryParse(_amountCtrl.text.trim()) ?? 0.0;
    final isEditing = widget.expenseToEdit != null;
    final sp = context.watch<SplitProvider>();
    final expenseGroups = sp.getExpenseGroupsForGroup(widget.groupId);
    final settlementGroups = sp.getSettlementGroupsForGroup(widget.groupId);

    final List<_FolderGroupItem> allFolderGroups = [];
    final Set<String> seenGroupIds = {};

    for (final eg in expenseGroups) {
      if (seenGroupIds.add(eg.id)) {
        allFolderGroups.add(
          _FolderGroupItem(
            id: eg.id,
            name: eg.name,
            icon: eg.icon,
            memberIds: eg.memberIds,
          ),
        );
      }
    }

    for (final sg in settlementGroups) {
      if (!seenGroupIds.contains(sg.id)) {
        final alreadyExists = allFolderGroups.any(
          (g) => g.name.toLowerCase() == sg.name.toLowerCase(),
        );
        if (!alreadyExists) {
          seenGroupIds.add(sg.id);
          allFolderGroups.add(
            _FolderGroupItem(
              id: sg.id,
              name: sg.name,
              icon: 'folder',
              memberIds: sg.memberIds,
            ),
          );
        }
      }
    }

    return Walkthrough('split.entry', child: Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      decoration: BoxDecoration(
        color: AppPalette.adapt(
          context,
          Color(0xFFFAF3EB),
          AppColorRole.background,
        ),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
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
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  isEditing ? 'Edit Expense' : 'Add Expense',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppPalette.adapt(
                      context,
                      Color(0xFF212510),
                      AppColorRole.text,
                    ),
                  ),
                ),
                if (isEditing)
                  IconButton(
                    icon: Icon(
                      Icons.delete_outline,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFFA63832),
                        AppColorRole.danger,
                      ),
                    ),
                    tooltip: 'Delete expense',
                    onPressed: _isLoading ? null : _confirmDelete,
                  ),
              ],
            ),
            const SizedBox(height: 20),
            // Title
            _Field(
              controller: _titleCtrl,
              label: 'What was it for?',
              hint: 'e.g. Dinner at Barbeque Nation',
              icon: Icons.receipt_long_outlined,
            ),
            const SizedBox(height: 12),
            // Amount
            TourTip(1, 'Enter the full bill', 'Name the purchase and enter the whole amount before splitting it.', child: _Field(
              controller: _amountCtrl,
              label: 'Total Amount (₹)',
              hint: '0.00',
              icon: Icons.currency_rupee,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            )),
            const SizedBox(height: 12),
            // Paid by
            Text(
              'Paid by',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: AppPalette.adapt(
                  context,
                  Color(0xFF212510),
                  AppColorRole.text,
                ),
              ),
            ),
            const SizedBox(height: 8),
            TourTip(2, 'Who paid?', 'Choose the person who covered this bill.', child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children:
                    widget.members
                        .map(
                          (m) => GestureDetector(
                            onTap: () => setState(() => _paidByMemberId = m.id),
                            child: Container(
                              margin: const EdgeInsets.only(right: 8),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    _paidByMemberId == m.id
                                        ? _primaryColor
                                        : AppPalette.adapt(
                                          context,
                                          Colors.white,
                                          AppColorRole.surface,
                                        ),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color:
                                      _paidByMemberId == m.id
                                          ? _primaryColor
                                          : AppPalette.adapt(
                                            context,
                                            const Color(0xFFC9C3AB),
                                            AppColorRole.outline,
                                          ),
                                ),
                              ),
                              child: Text(
                                m.name,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                  color:
                                      _paidByMemberId == m.id
                                          ? Colors.white
                                          : AppPalette.adapt(
                                            context,
                                            const Color(0xFF212510),
                                            AppColorRole.text,
                                          ),
                                ),
                              ),
                            ),
                          ),
                        )
                        .toList(),
              ),
            )),
            const SizedBox(height: 16),
            // Split type
            Text(
              'Split Type',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: AppPalette.adapt(
                  context,
                  Color(0xFF212510),
                  AppColorRole.text,
                ),
              ),
            ),
            const SizedBox(height: 8),
            TourTip(3, 'Divide the cost', 'Pick a split method and select the participants below.', child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(
              children:
                  SplitType.values
                      .map(
                        (t) => GestureDetector(
                          onTap:
                              () => setState(() {
                                _splitType = t;
                                _expandedExpenseGroups.clear();
                                if (t != SplitType.equal) {
                                  _expandedExpenseGroups.addAll(
                                    allFolderGroups.map((group) => group.id),
                                  );
                                }
                              }),
                          child: Container(
                            margin: const EdgeInsets.only(right: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  _splitType == t
                                      ? const Color(0xFF426F8C)
                                      : AppPalette.adapt(
                                        context,
                                        Colors.white,
                                        AppColorRole.surface,
                                      ),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color:
                                    _splitType == t
                                        ? const Color(0xFF426F8C)
                                        : AppPalette.adapt(
                                          context,
                                          const Color(0xFFC9C3AB),
                                          AppColorRole.outline,
                                        ),
                              ),
                            ),
                            child: Text(
                              t.label,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                                color:
                                    _splitType == t
                                        ? Colors.white
                                        : AppPalette.adapt(
                                          context,
                                          const Color(0xFF212510),
                                          AppColorRole.text,
                                        ),
                              ),
                            ),
                          ),
                        ),
                      )
                      .toList(),
            ))),
            const SizedBox(height: 16),
            // Group-aware participant selection
            _buildParticipantsSection(allFolderGroups, currentTotal),
            const SizedBox(height: 12),
            // Note
            _Field(
              controller: _noteCtrl,
              label: 'Note (optional)',
              hint: 'e.g. split hotel cost',
              icon: Icons.notes_outlined,
            ),
            const SizedBox(height: 14),
            // Bill & Receipt Attachment
            TourTip(4, 'Keep the receipt', 'Attach the bill so the group can check the details.', child: _buildReceiptSection()),
            const SizedBox(height: 24),
            Text(
              'Added by: ${widget.members.where((member) => member.id == _addedByMemberId).firstOrNull?.name ?? 'Member'}',
            ),
            const SizedBox(height: 16),
            SplitModalErrorBanner(error: _formError),
            const SizedBox(height: 4),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _submit,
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
                        : Text(
                          isEditing ? 'Update Expense' : 'Add Expense',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
              ),
            ),
            if (isEditing) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: _isLoading ? null : _confirmDelete,
                  icon: Icon(
                    Icons.delete_outline,
                    color: AppPalette.adapt(
                      context,
                      Color(0xFFA63832),
                      AppColorRole.danger,
                    ),
                    size: 20,
                  ),
                  label: Text(
                    'Delete Expense',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFFA63832),
                        AppColorRole.danger,
                      ),
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(
                      color: AppPalette.adapt(
                        context,
                        Color(0xFFFFCDD2),
                        AppColorRole.dangerFill,
                      ),
                      width: 1.5,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    ));
  }
}

class _MemberSplitRow extends StatelessWidget {
  final SplitMember member;
  final bool included;
  final SplitType splitType;
  final TextEditingController customCtrl, percentCtrl;
  final ValueChanged<bool> onToggle;
  const _MemberSplitRow({
    required this.member,
    required this.included,
    required this.splitType,
    required this.customCtrl,
    required this.percentCtrl,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color:
              included
                  ? AppColors.primary.withValues(alpha: 0.3)
                  : AppPalette.adapt(
                    context,
                    const Color(0xFFC9C3AB),
                    AppColorRole.outline,
                  ),
        ),
      ),
      child: Row(
        children: [
          Checkbox(
            value: included,
            onChanged: (v) => onToggle(v ?? false),
            activeColor: AppPalette.adapt(
              context,
              AppColors.primary,
              AppColorRole.accent,
            ),
            visualDensity: VisualDensity.compact,
          ),
          Expanded(
            child: Text(
              member.name,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          if (included && splitType == SplitType.unequal)
            SizedBox(
              width: 80,
              child: TextField(
                controller: customCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  hintText: '0.00',
                  prefixText: '₹',
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  border: OutlineInputBorder(),
                  focusedBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: AppColors.primary),
                  ),
                ),
                style: const TextStyle(fontSize: 13),
              ),
            ),
          if (included && splitType == SplitType.percentage)
            SizedBox(
              width: 80,
              child: TextField(
                controller: percentCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  hintText: '0',
                  suffixText: '%',
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  border: OutlineInputBorder(),
                  focusedBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF426F8C)),
                  ),
                ),
                style: const TextStyle(fontSize: 13),
              ),
            ),
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  final TextEditingController controller;
  final String label, hint;
  final IconData icon;
  final TextInputType? keyboardType;
  const _Field({
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    this.keyboardType,
  });

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    keyboardType: keyboardType,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(
        icon,
        size: 20,
        color: AppPalette.adapt(
          context,
          const Color(0xFF6D7A72),
          AppColorRole.muted,
        ),
      ),
      filled: true,
      fillColor: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: AppPalette.adapt(
            context,
            Color(0xFFC9C3AB),
            AppColorRole.border,
          ),
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: AppPalette.adapt(
            context,
            Color(0xFFC9C3AB),
            AppColorRole.border,
          ),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
    ),
  );
}

class _FolderGroupItem {
  final String id;
  final String name;
  final String? icon;
  final List<String> memberIds;

  _FolderGroupItem({
    required this.id,
    required this.name,
    this.icon,
    required this.memberIds,
  });
}

class _TreeBranchPainter extends CustomPainter {
  final bool isLast;

  const _TreeBranchPainter({required this.isLast});

  @override
  void paint(Canvas canvas, Size size) {
    final paint =
        Paint()
          ..color = const Color(0xFFCBD5E1)
          ..strokeWidth = 1.8
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round;

    final double midX = size.width / 2;
    final double midY = size.height / 2;

    // Vertical line:
    // If not last, draw from top to bottom.
    // If last, draw from top to center midY.
    canvas.drawLine(
      Offset(midX, 0),
      Offset(midX, isLast ? midY : size.height),
      paint,
    );

    // Horizontal arm branching out to the right
    canvas.drawLine(Offset(midX, midY), Offset(size.width, midY), paint);
  }

  @override
  bool shouldRepaint(covariant _TreeBranchPainter oldDelegate) =>
      oldDelegate.isLast != isLast;
}
