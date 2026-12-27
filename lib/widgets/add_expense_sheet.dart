import 'package:expense_tracker/services/usage_metrics.dart';
import 'package:expense_tracker/services/play_prompts.dart';
import 'package:expense_tracker/widgets/walkthrough.dart';
import 'dart:async';
import 'package:expense_tracker/core/theme/app_palette.dart';
import '../services/family_finance.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../models/expense.dart';
import '../providers/expense_provider.dart';
import '../providers/budget_provider.dart';
import '../providers/split_provider.dart';
import '../utils/category_icons.dart';
import '../utils/haptics.dart';
import '../services/cloudflare_r2_service.dart';
import 'common/responsive_layout.dart';
import 'searchable_selection_sheet.dart';
import 'category_icon_picker_dialog.dart';
import 'receipt_attachment_sheet.dart';
import 'expense_receipt_section.dart';
import 'transaction_details_expander.dart';
import 'multiple_entries_form.dart';
import 'transaction_type_picker.dart';
import '../core/theme/app_colors.dart';

class AddExpenseSheet extends StatefulWidget {
  final Expense? expenseToEdit;
  final double? initialAmount;
  final String? initialCategory;
  final String? initialPaymentMethod;
  final String? initialComment;
  final bool isAutoDetected;
  final bool autoSaveOnDismiss;
  final TransactionType? initialType;
  final bool autoOpenSelection;

  const AddExpenseSheet({
    super.key,
    this.expenseToEdit,
    this.initialAmount,
    this.initialCategory,
    this.initialPaymentMethod,
    this.initialComment,
    this.isAutoDetected = false,
    this.autoSaveOnDismiss = false,
    this.initialType,
    this.autoOpenSelection = false,
  });

  static Future<void> showForNewEntry(
    BuildContext context, {
    bool autoOpenSelection = true,
  }) async {
    final type = autoOpenSelection
        ? await TransactionTypePicker.show(context)
        : TransactionType.expense;
    if (type == null || !context.mounted) return;
    final before = PlayPrompts.saves;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => AddExpenseSheet(
          initialType: type,
          autoOpenSelection: autoOpenSelection,
        ),
      ),
    );
    if (context.mounted) unawaited(PlayPrompts.afterSave(context, before));
  }

  static Future<void> showToEdit(BuildContext context, Expense expense) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => AddExpenseSheet(expenseToEdit: expense),
        ),
      );

  @override
  State<AddExpenseSheet> createState() => _AddExpenseSheetState();
}

class _AddExpenseSheetState extends State<AddExpenseSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _commentController = TextEditingController();
  final _amountFocusNode = FocusNode();
  final _noteFocusNode = FocusNode();

  String? _category;
  String? _paymentMethod;
  String? _receiptUrl;
  String? _newlyUploadedReceiptUrl;
  bool _isSaved = false;
  bool _routeToActiveTrip = true;
  bool _entryCardsOpened = false;
  bool _hasStartedGuidedFlow = false;
  late DateTime _selectedDate;
  List<FamilyMap> _transferMatches = [];
  String? _splitPayment;
  List<FamilyMap> _splitMatches = [];
  bool? _familyHidden;
  late TransactionType _type;

  bool get isEditing => widget.expenseToEdit != null;

  @override
  void initState() {
    super.initState();
    final editingEntry = widget.expenseToEdit;
    if (editingEntry != null &&
        !context.read<ExpenseProvider>().canEditExpense(editingEntry)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context);
      });
    }

    final editing = widget.expenseToEdit;
    final family = FamilyFinance.instance;
    final amount = editing?.amount ?? widget.initialAmount;
    if (family.contributing && amount != null) {
      final date =
          editing == null
              ? DateTime.now()
              : DateTime.fromMillisecondsSinceEpoch(editing.expenseDate);
      final day = FamilyFinance.date(date);
      final type =
          editing?.type ?? widget.initialType ?? TransactionType.expense;
      final query = {'month': day, 'day': day, 'paise': (amount * 100).round()};
      if (widget.isAutoDetected) {
        family
            .rpc('matches', p: {...query, 'direction': type.name})
            .then((rows) {
              if (mounted)
                setState(() => _transferMatches = List<FamilyMap>.from(rows));
            })
            .catchError((_) {});
      }
      if (type == TransactionType.expense) {
        family
            .rpc('split_matches', p: query)
            .then((rows) {
              if (mounted)
                setState(() => _splitMatches = List<FamilyMap>.from(rows));
            })
            .catchError((_) {});
      }
    }
    if (editing != null) {
      _familyHidden = editing.familyHidden;
      _splitPayment = editing.splitPaymentId;
    }
    if (widget.expenseToEdit != null) {
      final e = widget.expenseToEdit!;
      _type = e.type;
      _amountController.text = e.amount.toStringAsFixed(
        e.amount.truncateToDouble() == e.amount ? 0 : 2,
      );
      _category = context.read<ExpenseProvider>().categoryLabel(
        e.category,
        _type,
      );
      _paymentMethod = e.paymentMethod;
      _commentController.text = e.comment ?? '';
      _receiptUrl = e.receiptUrl;
      _selectedDate = DateTime.fromMillisecondsSinceEpoch(e.expenseDate);
    } else {
      _type = widget.initialType ?? TransactionType.expense;
      if (widget.initialAmount != null && widget.initialAmount! > 0) {
        _amountController.text = widget.initialAmount!.toStringAsFixed(
          widget.initialAmount!.truncateToDouble() == widget.initialAmount!
              ? 0
              : 2,
        );
      }
      if (widget.initialCategory != null) {
        final provider = context.read<ExpenseProvider>();
        final label = provider.categoryLabel(widget.initialCategory!, _type);
        final available =
            _type == TransactionType.income
                ? provider.incomeCategories
                : provider.categories;
        _category =
            !widget.isAutoDetected || available.contains(label) ? label : null;
      }
      if (widget.initialPaymentMethod != null) {
        _paymentMethod = widget.initialPaymentMethod;
      }
      if (widget.initialComment != null) {
        _commentController.text = widget.initialComment!;
      }
      _selectedDate = DateTime.now();
    }
  }

  @override
  void dispose() {
    if (!_isSaved && _newlyUploadedReceiptUrl != null) {
      CloudflareR2Service.instance.deleteByUrl(_newlyUploadedReceiptUrl!);
    }
    _amountController.dispose();
    _commentController.dispose();
    _amountFocusNode.dispose();
    _noteFocusNode.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );

    if (picked != null) {
      final now = DateTime.now();
      setState(() {
        _selectedDate = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _selectedDate.hour != 0 ? _selectedDate.hour : now.hour,
          _selectedDate.minute != 0 ? _selectedDate.minute : now.minute,
        );
      });
    }
  }

  String _formatDisplayDate(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dateOnly = DateTime(dt.year, dt.month, dt.day);

    if (dateOnly == today) {
      return 'Today, ${DateFormat('d MMM yyyy').format(dt)}';
    } else if (dateOnly == today.subtract(const Duration(days: 1))) {
      return 'Yesterday, ${DateFormat('d MMM yyyy').format(dt)}';
    }
    return DateFormat('EEE, d MMM yyyy').format(dt);
  }

  Future<String?> _promptAddCustom(
    BuildContext context,
    bool isCategory, {
    bool isIncome = false,
    String? initialText,
    bool updateSelection = true,
  }) async {
    final controller = TextEditingController(text: initialText ?? '');
    final isInc = isIncome;
    String? selectedIconKey;

    return await showDialog<String>(
      context: context,
      builder:
          (dialogCtx) => StatefulBuilder(
            builder:
                (ctx, setDialogState) => AlertDialog(
                  backgroundColor: AppPalette.adapt(
                    context,
                    Colors.white,
                    AppColorRole.surface,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  title: Text(
                    isCategory
                        ? (isInc
                            ? 'Add New Income Category'
                            : 'Add New Category')
                        : 'Add Payment Method',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 18,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF212510),
                        AppColorRole.text,
                      ),
                    ),
                  ),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: controller,
                        autofocus: true,
                        onChanged: (_) => setDialogState(() {}),
                        textCapitalization: TextCapitalization.words,
                        decoration: InputDecoration(
                          hintText:
                              isCategory
                                  ? (isInc
                                      ? 'e.g. Bonus, Consulting, Dividend'
                                      : 'e.g. Health, Coffee, Fuel')
                                  : 'e.g. NetBanking, Forex',
                          filled: true,
                          fillColor: AppPalette.adapt(
                            context,
                            const Color(0xFFF8FAFC),
                            AppColorRole.subtle,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                              color: AppPalette.adapt(
                                context,
                                Color(0xFFE2E8F0),
                                AppColorRole.border,
                              ),
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                              color: AppPalette.adapt(
                                context,
                                Color(0xFFE2E8F0),
                                AppColorRole.border,
                              ),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: AppColors.primary,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                      if (isCategory) ...[
                        const SizedBox(height: 14),
                        InkWell(
                          onTap: () async {
                            final picked = await CategoryIconPickerDialog.show(
                              ctx,
                              currentIconKey:
                                  selectedIconKey ??
                                  CategoryIcons.getKeyForCategory(
                                    controller.text,
                                  ),
                            );
                            if (picked != null) {
                              setDialogState(() {
                                selectedIconKey = picked.key;
                              });
                            }
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: AppPalette.adapt(
                                context,
                                const Color(0xFFF8FAFC),
                                AppColorRole.subtle,
                              ),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppPalette.adapt(
                                  context,
                                  const Color(0xFFE2E8F0),
                                  AppColorRole.subtle,
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 34,
                                      height: 34,
                                      decoration: BoxDecoration(
                                        color: AppColors.primary.withValues(
                                          alpha: 0.15,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Icon(
                                        CategoryIcons.optionForKey(
                                          selectedIconKey ??
                                              CategoryIcons.getKeyForCategory(
                                                controller.text,
                                              ),
                                        ).icon,
                                        color: AppPalette.adapt(
                                          context,
                                          AppColors.primary,
                                          AppColorRole.accent,
                                        ),
                                        size: 18,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      'Category Icon',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppPalette.adapt(
                                          context,
                                          Color(0xFF212510),
                                          AppColorRole.text,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                Row(
                                  children: [
                                    Text(
                                      'Choose',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: AppPalette.adapt(
                                          context,
                                          AppColors.primary,
                                          AppColorRole.accent,
                                        ),
                                      ),
                                    ),
                                    Icon(
                                      Icons.chevron_right,
                                      size: 18,
                                      color: AppPalette.adapt(
                                        context,
                                        AppColors.primary,
                                        AppColorRole.accent,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogCtx),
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
                      onPressed: () async {
                        final text = controller.text.trim();
                        if (text.isNotEmpty) {
                          final provider = Provider.of<ExpenseProvider>(
                            context,
                            listen: false,
                          );
                          if (isCategory) {
                            final iconKey = selectedIconKey;
                            if (iconKey != null)
                              await CategoryIcons.setCustomIcon(text, iconKey);
                            if (isInc) {
                              await provider.addIncomeCategory(text);
                            } else {
                              await provider.addCategory(text);
                            }
                            if (mounted && updateSelection)
                              setState(() => _category = text);
                          } else {
                            await provider.addPaymentMethod(text);
                            if (mounted && updateSelection)
                              setState(() => _paymentMethod = text);
                          }
                          if (dialogCtx.mounted) {
                            Navigator.pop(dialogCtx, text);
                          }
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Add',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
          ),
    );
  }

  void _confirmDelete() async {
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
            content: const Text(
              'Are you sure you want to remove this transaction from the ledger?',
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
      final provider = Provider.of<ExpenseProvider>(context, listen: false);
      if (widget.expenseToEdit!.id != null) {
        await provider.deleteExpense(
          widget.expenseToEdit!.id!,
          createdAt: widget.expenseToEdit!.createdAt,
        );
      }
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Expense deleted from ledger'),
            backgroundColor: AppPalette.adapt(
              context,
              Color(0xFFA63832),
              AppColorRole.danger,
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _submit() async {
    if (_formKey.currentState!.validate()) {
      final amount = double.tryParse(_amountController.text.trim()) ?? 0.0;
      final provider = Provider.of<ExpenseProvider>(context, listen: false);
      final defaultCategory =
          _type == TransactionType.income
              ? 'Salary'
              : (provider.categories.isNotEmpty
                  ? provider.categories.first
                  : 'Food & Dining');
      final finalCategory = provider.categoryLabel(
        _category ?? defaultCategory,
        _type,
      );
      final finalPaymentMethod =
          _paymentMethod ??
          (provider.paymentMethods.isNotEmpty
              ? provider.paymentMethods.first
              : 'UPI');
      final comment =
          _commentController.text.trim().isEmpty
              ? null
              : _commentController.text.trim();

      try {
        if (isEditing) {
          final updated = widget.expenseToEdit!.copyWith(
            amount: amount,
            category: finalCategory,
            paymentMethod: finalPaymentMethod,
            comment: comment,
            receiptUrl: _receiptUrl,
            expenseDate: _selectedDate.millisecondsSinceEpoch,
            updatedAt: DateTime.now().millisecondsSinceEpoch,
            type: _type,
            familyHidden: _familyHidden ?? widget.expenseToEdit!.familyHidden,
            splitPaymentId: _splitPayment,
            clearSplitPaymentId: _splitPayment == null,
          );

          await provider.updateExpense(
            updated,
            familyHidden: _familyHidden,
            splitPayment: _splitPayment,
          );
          if (_type == TransactionType.income &&
              !provider.incomeCategories.any(
                (c) => c.toLowerCase() == finalCategory.toLowerCase(),
              )) {
            await provider.addIncomeCategory(finalCategory);
          }
          _isSaved = true;
          unawaited(AppHaptics.successPulse());
          if (!mounted) return;
          if (_type == TransactionType.expense) {
            context.read<BudgetProvider>().checkForOverspend(
              updated,
              provider.expenses,
            );
          }
          Navigator.of(context).pop();

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                _type == TransactionType.income
                    ? 'Updated income: ₹${amount.toStringAsFixed(2)} ($finalCategory)'
                    : 'Updated spend: ₹${amount.toStringAsFixed(2)} ($finalCategory)',
              ),
              backgroundColor: AppColors.primary,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          );
        } else {
          SplitProvider? splitProv;
          try {
            splitProv = context.read<SplitProvider>();
          } catch (_) {}

          if (_routeToActiveTrip &&
              splitProv != null &&
              splitProv.isTripModeActive &&
              splitProv.activeTripGroup != null) {
            final groupName = splitProv.activeTripGroup!.name;
            final success = await splitProv.addTripModeExpense(
              amount: amount,
              title: finalCategory,
              category: finalCategory,
              note: (comment != null && comment.isNotEmpty) ? comment : null,
              receiptUrl: _receiptUrl,
            );
            _isSaved = true;
            if (success) unawaited(AppHaptics.successPulse());
            if (!mounted) return;
            Navigator.of(context).pop();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  success
                      ? '✈️ Added ₹${amount.toStringAsFixed(2)} to $groupName trip!'
                      : 'Failed to add to trip group',
                ),
                backgroundColor:
                    success
                        ? AppColors.primary
                        : AppPalette.adapt(
                          context,
                          const Color(0xFFA63832),
                          AppColorRole.danger,
                        ),
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            );
            return;
          }

          final newExpense = Expense(
            amount: amount,
            category: finalCategory,
            paymentMethod: finalPaymentMethod,
            comment: comment,
            receiptUrl: _receiptUrl,
            expenseDate: _selectedDate.millisecondsSinceEpoch,
            createdAt: DateTime.now().millisecondsSinceEpoch,
            updatedAt: DateTime.now().millisecondsSinceEpoch,
            type: _type,
            familyHidden: _familyHidden ?? false,
            splitPaymentId: _splitPayment,
          );

          await provider.addExpense(
            newExpense,
            familyHidden: _familyHidden,
            splitPayment: _splitPayment,
          );
          PlayPrompts.saved();
          if (_type == TransactionType.expense) {
            UsageMetrics.record(UsageEvent.expenseCreated);
          }
          if (_type == TransactionType.income &&
              !provider.incomeCategories.any(
                (c) => c.toLowerCase() == finalCategory.toLowerCase(),
              )) {
            await provider.addIncomeCategory(finalCategory);
          }
          _isSaved = true;
          unawaited(AppHaptics.successPulse());
          if (!mounted) return;
          final overspendWarning =
              _type == TransactionType.expense
                  ? context.read<BudgetProvider>().checkForOverspend(
                    newExpense,
                    provider.expenses,
                  )
                  : null;
          Navigator.of(context).pop();

          if (overspendWarning != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Budget limit exceeded for $finalCategory!',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                backgroundColor: AppPalette.adapt(
                  context,
                  const Color(0xFFA63832),
                  AppColorRole.danger,
                ),
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                duration: const Duration(seconds: 4),
              ),
            );
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  _type == TransactionType.income
                      ? 'Added income: ₹${amount.toStringAsFixed(2)} ($finalCategory)'
                      : 'Added ₹${amount.toStringAsFixed(2)} to $finalCategory',
                ),
                backgroundColor: AppColors.primary,
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            );
          }
        }
      } catch (e) {
        if (_newlyUploadedReceiptUrl != null) {
          CloudflareR2Service.instance.deleteByUrl(_newlyUploadedReceiptUrl!);
          _newlyUploadedReceiptUrl = null;
          if (mounted) setState(() => _receiptUrl = null);
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to save transaction: $e'),
              backgroundColor: AppPalette.adapt(
                context,
                const Color(0xFFA63832),
                AppColorRole.danger,
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
  }

  Future<String?> _pickCategoryOption(
    List<String> categories,
    String currentCategory,
  ) async {
    final isIncome = _type == TransactionType.income;
    String? chosen;
    final selected = await SearchableSelectionSheet.show(
      context,
      title: isIncome ? 'Select Income Category' : 'Select Category',
      items: categories,
      selectedItem: currentCategory,
      isCategory: true,
      isIncomeCategory: isIncome,
      onAddNew: (query) async {
        final created = await _promptAddCustom(
          context,
          true,
          isIncome: isIncome,
          initialText: query,
        );
        if (created != null && mounted) {
          chosen = created;
          setState(() => _category = created);
        }
      },
    );
    if (selected != null && mounted) {
      chosen = selected;
      setState(() => _category = selected);
    }
    return chosen;
  }

  Future<String?> _pickPaymentOption(
    List<String> paymentMethods,
    String currentPayment,
  ) async {
    String? chosen;
    final selected = await SearchableSelectionSheet.show(
      context,
      title:
          _type == TransactionType.income
              ? 'Select Received In'
              : 'Select Payment Method',
      items: paymentMethods,
      selectedItem: currentPayment,
      isCategory: false,
      onAddNew: () async {
        final created = await _promptAddCustom(context, false);
        if (created != null && mounted) {
          chosen = created;
          setState(() => _paymentMethod = created);
        }
      },
    );
    if (selected != null && mounted) {
      chosen = selected;
      setState(() => _paymentMethod = selected);
    }
    return chosen;
  }

  Future<void> _runSingleGuidedFlow(
    List<String> categories,
    String effectiveCategory,
    List<String> paymentMethods,
    String effectivePayment,
  ) async {
    if (_hasStartedGuidedFlow || !mounted) return;
    _hasStartedGuidedFlow = true;
    final pickedCategory = await _pickCategoryOption(
      categories,
      effectiveCategory,
    );
    if (!mounted || pickedCategory == null) return;
    final pickedPayment = await _pickPaymentOption(
      paymentMethods,
      effectivePayment,
    );
    if (!mounted || pickedPayment == null) return;
    await Future<void>.delayed(const Duration(milliseconds: 220));
    if (!mounted) return;
    _amountFocusNode.requestFocus();
  }

  void _moveFromAmountToNote() {
    if (!mounted) return;
    _noteFocusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<ExpenseProvider>(context);
    final categories =
        _type == TransactionType.income
            ? provider.incomeCategories
            : (provider.categories.isNotEmpty
                ? provider.categories
                : [
                  'Food & Dining',
                  'Shopping',
                  'Transport',
                  'Bills & Utilities',
                  'Entertainment',
                  'Health & Wellness',
                  'Investment',
                  'General',
                ]);
    final paymentMethods =
        provider.paymentMethods.isNotEmpty
            ? provider.paymentMethods
            : ['UPI', 'Card', 'Cash', 'Transfer'];

    final effectiveCategory =
        categories.contains(_category) ? _category! : categories.first;
    final effectivePayment =
        paymentMethods.contains(_paymentMethod)
            ? _paymentMethod!
            : paymentMethods.first;
    final split = context.watch<SplitProvider?>();
    final routingToTrip =
        widget.initialType != TransactionType.income &&
        _routeToActiveTrip &&
        split?.isTripModeActive == true &&
        split?.activeTripGroup != null;
    if (!isEditing &&
        !widget.isAutoDetected &&
        (_entryCardsOpened || !routingToTrip)) {
      _entryCardsOpened = true;
      final now = DateTime.now().millisecondsSinceEpoch;
      return MultipleEntriesForm(
        firstEntry: Expense(
          amount: 0,
          category: effectiveCategory,
          paymentMethod: effectivePayment,
          comment: _commentController.text,
          receiptUrl: _receiptUrl,
          expenseDate: _selectedDate.millisecondsSinceEpoch,
          createdAt: now,
          updatedAt: now,
          type: _type,
        ),
        firstAmountText: _amountController.text,
        addCustomOption:
            (kind, isIncome, query) => _promptAddCustom(
              context,
              kind,
              isIncome: isIncome,
              initialText: query,
              updateSelection: false,
            ),
        onInitialReceiptSaved: () => _isSaved = true,
        autoOpenSelection: widget.autoOpenSelection,
      );
    }

    if (widget.autoOpenSelection &&
        !isEditing &&
        !widget.isAutoDetected &&
        !_hasStartedGuidedFlow) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _runSingleGuidedFlow(
          categories,
          effectiveCategory,
          paymentMethods,
          effectivePayment,
        );
      });
    }

    final headerTitle =
        isEditing
            ? (_type == TransactionType.income ? 'Edit Income' : 'Edit Expense')
            : widget.isAutoDetected
            ? (_type == TransactionType.income
                ? 'Income Detected'
                : 'Spend Detected')
            : (_type == TransactionType.income ? 'Add Income' : 'Add Spend');
    final headerSubtitle =
        isEditing
            ? 'Modify or update transaction details'
            : widget.isAutoDetected
            ? (_type == TransactionType.income
                ? 'Auto-filled from credit SMS'
                : 'Auto-filled from debit SMS')
            : (_type == TransactionType.income
                ? 'Record an inflow into your personal ledger'
                : 'Record an outflow into your personal ledger');

    final formFields = _buildSingleFormFields(
      provider: provider,
      categories: categories,
      paymentMethods: paymentMethods,
      effectiveCategory: effectiveCategory,
      effectivePayment: effectivePayment,
    );

    if (widget.isAutoDetected) {
      return Walkthrough(isEditing ? 'entries.edit' : 'entries.trip', child: PopScope(
        canPop: true,
        onPopInvokedWithResult: (didPop, result) {
          // Discard without logging on cancel or dismiss
        },
        child: Container(
          padding: EdgeInsets.only(
            left: 24,
            right: 24,
            top: 24,
            bottom: MediaQuery.of(context).viewInsets.bottom + 24,
          ),
          decoration: BoxDecoration(
            color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1F0F172A),
                blurRadius: 28,
                offset: Offset(0, -6),
              ),
            ],
          ),
          child: Form(
            key: _formKey,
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
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              headerTitle,
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                color: AppPalette.adapt(
                                  context,
                                  const Color(0xFF212510),
                                  AppColorRole.text,
                                ),
                                letterSpacing: -0.4,
                              ),
                            ),
                            Text(
                              headerSubtitle,
                              style: TextStyle(
                                fontSize: 12,
                                color: AppPalette.adapt(
                                  context,
                                  const Color(0xFF6D7A72),
                                  AppColorRole.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: AppPalette.adapt(
                              context,
                              const Color(0xFF131B2E),
                              AppColorRole.text,
                            ).withValues(alpha: 0.08),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.close,
                            size: 18,
                            color: AppPalette.adapt(
                              context,
                              const Color(0xFF212510),
                              AppColorRole.text,
                            ),
                          ),
                        ),
                        tooltip: 'Discard',
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  ...formFields,
                ],
              ),
            ),
          ),
        ),
      ));
    }

    return Walkthrough(isEditing ? 'entries.edit' : 'entries.trip', child: PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        // Discard without logging on cancel or dismiss
      },
      child: Scaffold(
        backgroundColor: AppPalette.adapt(
          context,
          AppColors.background,
          AppColorRole.background,
        ),
        appBar: AppBar(
          backgroundColor: AppPalette.adapt(
            context,
            AppColors.surface,
            AppColorRole.surface,
          ),
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            icon: Icon(
              Icons.arrow_back_rounded,
              color: AppPalette.adapt(
                context,
                const Color(0xFF212510),
                AppColorRole.text,
              ),
            ),
            tooltip: isEditing ? 'Back' : 'Discard',
            onPressed: () => Navigator.of(context).pop(),
          ),
          titleSpacing: 4,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                headerTitle,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: AppPalette.adapt(
                    context,
                    const Color(0xFF212510),
                    AppColorRole.text,
                  ),
                  letterSpacing: -0.3,
                ),
              ),
              Text(
                headerSubtitle,
                style: TextStyle(
                  fontSize: 11.5,
                  color: AppPalette.adapt(
                    context,
                    const Color(0xFF6D7A72),
                    AppColorRole.muted,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            if (isEditing)
              IconButton(
                icon: Icon(
                  Icons.delete_outline,
                  color: AppPalette.adapt(
                    context,
                    const Color(0xFFA63832),
                    AppColorRole.danger,
                  ),
                ),
                tooltip: 'Delete transaction',
                onPressed: _confirmDelete,
              ),
          ],
        ),
        body: ResponsiveCenter(
          maxWidth: 680,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: formFields,
              ),
            ),
          ),
        ),
      ),
    ));
  }

  List<Widget> _buildSingleFormFields({
    required ExpenseProvider provider,
    required List<String> categories,
    required List<String> paymentMethods,
    required String effectiveCategory,
    required String effectivePayment,
  }) => [

                // Trip Mode Auto-Route Card
                Builder(
                  builder: (context) {
                    SplitProvider? splitProv;
                    try {
                      splitProv = Provider.of<SplitProvider>(context);
                    } catch (_) {}
                    final activeGroup = splitProv?.activeTripGroup;
                    if (isEditing ||
                        splitProv == null ||
                        !splitProv.isTripModeActive ||
                        activeGroup == null) {
                      return const SizedBox.shrink();
                    }

                    return Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color:
                            _routeToActiveTrip
                                ? AppPalette.adapt(
                                  context,
                                  const Color(0xFFEDF1D9),
                                  AppColorRole.subtle,
                                )
                                : AppPalette.adapt(
                                  context,
                                  const Color(0xFFF8FAFC),
                                  AppColorRole.subtle,
                                ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color:
                              _routeToActiveTrip
                                  ? const Color(0xFFD3D9AC)
                                  : AppPalette.adapt(
                                    context,
                                    const Color(0xFFE2E8F0),
                                    AppColorRole.subtle,
                                  ),
                          width: 1.5,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color:
                                  _routeToActiveTrip
                                      ? AppColors.primary
                                      : AppPalette.adapt(
                                        context,
                                        const Color(0xFF64748B),
                                        AppColorRole.muted,
                                      ),
                              shape: BoxShape.circle,
                            ),
                            child: const Center(
                              child: Icon(
                                Icons.flight_takeoff_rounded,
                                color: Colors.white,
                                size: 18,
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
                                    Text(
                                      'Trip Mode: ${activeGroup.name}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                        color:
                                            _routeToActiveTrip
                                                ? AppPalette.adapt(
                                                  context,
                                                  const Color(0xFF516433),
                                                  AppColorRole.accent,
                                                )
                                                : AppPalette.adapt(
                                                  context,
                                                  const Color(0xFF1E293B),
                                                  AppColorRole.text,
                                                ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color:
                                            _routeToActiveTrip
                                                ? AppColors.primary.withValues(
                                                  alpha: 0.15,
                                                )
                                                : AppPalette.adapt(
                                                  context,
                                                  const Color(0xFFE2E8F0),
                                                  AppColorRole.subtle,
                                                ),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        _routeToActiveTrip ? 'SPLIT' : 'SOLO',
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w700,
                                          color:
                                              _routeToActiveTrip
                                                  ? AppPalette.adapt(
                                                    context,
                                                    const Color(0xFF516433),
                                                    AppColorRole.accent,
                                                  )
                                                  : AppPalette.adapt(
                                                    context,
                                                    const Color(0xFF64748B),
                                                    AppColorRole.muted,
                                                  ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _routeToActiveTrip
                                      ? 'Splits equally in trip group (You paid)'
                                      : 'Logs as private personal expense only',
                                  style: TextStyle(
                                    fontSize: 11.5,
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
                            value: _routeToActiveTrip,
                            activeColor: AppPalette.adapt(
                              context,
                              AppColors.primary,
                              AppColorRole.accent,
                            ),
                            onChanged: (val) {
                              setState(() => _routeToActiveTrip = val);
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),

                // Transaction Type Pill Toggle (Expense vs Income)
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppPalette.adapt(
                      context,
                      const Color(0xFFF1F5F9),
                      AppColorRole.subtle,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppPalette.adapt(
                        context,
                        const Color(0xFFE2E8F0),
                        AppColorRole.subtle,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            if (_type != TransactionType.expense) {
                              setState(() {
                                _type = TransactionType.expense;
                                if (_category != null &&
                                    !provider.categories.contains(_category)) {
                                  _category =
                                      provider.categories.isNotEmpty
                                          ? provider.categories.first
                                          : 'Food & Dining';
                                }
                              });
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color:
                                  _type == TransactionType.expense
                                      ? AppPalette.adapt(
                                        context,
                                        Colors.white,
                                        AppColorRole.surface,
                                      )
                                      : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                              boxShadow:
                                  _type == TransactionType.expense
                                      ? [
                                        BoxShadow(
                                          color: Colors.black.withValues(
                                            alpha: 0.06,
                                          ),
                                          blurRadius: 4,
                                          offset: const Offset(0, 2),
                                        ),
                                      ]
                                      : null,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.arrow_upward_rounded,
                                  size: 16,
                                  color:
                                      _type == TransactionType.expense
                                          ? AppPalette.adapt(
                                            context,
                                            const Color(0xFFA63832),
                                            AppColorRole.danger,
                                          )
                                          : AppPalette.adapt(
                                            context,
                                            const Color(0xFF6D7A72),
                                            AppColorRole.muted,
                                          ),
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    'Expense (Debit)',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color:
                                          _type == TransactionType.expense
                                              ? AppPalette.adapt(
                                                context,
                                                const Color(0xFFA63832),
                                                AppColorRole.danger,
                                              )
                                              : AppPalette.adapt(
                                                context,
                                                const Color(0xFF6D7A72),
                                                AppColorRole.muted,
                                              ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            if (_type != TransactionType.income) {
                              setState(() {
                                _type = TransactionType.income;
                                if (_category != null &&
                                    !provider.incomeCategories.contains(
                                      _category,
                                    )) {
                                  _category = provider.incomeCategories.first;
                                }
                              });
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color:
                                  _type == TransactionType.income
                                      ? AppPalette.adapt(
                                        context,
                                        Colors.white,
                                        AppColorRole.surface,
                                      )
                                      : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                              boxShadow:
                                  _type == TransactionType.income
                                      ? [
                                        BoxShadow(
                                          color: Colors.black.withValues(
                                            alpha: 0.06,
                                          ),
                                          blurRadius: 4,
                                          offset: const Offset(0, 2),
                                        ),
                                      ]
                                      : null,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.arrow_downward_rounded,
                                  size: 16,
                                  color:
                                      _type == TransactionType.income
                                          ? AppPalette.adapt(
                                            context,
                                            AppColors.primary,
                                            AppColorRole.accent,
                                          )
                                          : AppPalette.adapt(
                                            context,
                                            const Color(0xFF6D7A72),
                                            AppColorRole.muted,
                                          ),
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    'Income (Credit)',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color:
                                          _type == TransactionType.income
                                              ? AppPalette.adapt(
                                                context,
                                                AppColors.primary,
                                                AppColorRole.accent,
                                              )
                                              : AppPalette.adapt(
                                                context,
                                                const Color(0xFF6D7A72),
                                                AppColorRole.muted,
                                              ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Side-by-Side Category and Payment Method
                TourTip(1, 'Classify the transaction', 'Choose the category and how the money was paid or received.', child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Category Dropdown
                    Expanded(
                      child: InkWell(
                        onTap:
                            () => _pickCategoryOption(
                              categories,
                              effectiveCategory,
                            ),
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: AppPalette.adapt(
                              context,
                              const Color(0xFFF8FAFC),
                              AppColorRole.subtle,
                            ),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: AppPalette.adapt(
                                context,
                                const Color(0xFFE2E8F0),
                                AppColorRole.subtle,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withValues(
                                    alpha: 0.15,
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  CategoryIcons.get(effectiveCategory),
                                  size: 18,
                                  color: AppPalette.adapt(
                                    context,
                                    AppColors.primary,
                                    AppColorRole.accent,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Category',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppPalette.adapt(
                                          context,
                                          const Color(0xFF6D7A72),
                                          AppColorRole.muted,
                                        ),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      effectiveCategory,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: AppPalette.adapt(
                                          context,
                                          const Color(0xFF212510),
                                          AppColorRole.text,
                                        ),
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.arrow_drop_down,
                                size: 20,
                                color: AppPalette.adapt(
                                  context,
                                  const Color(0xFF6D7A72),
                                  AppColorRole.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    // Payment Method / Received In Dropdown
                    Expanded(
                      child: InkWell(
                        onTap:
                            () => _pickPaymentOption(
                              paymentMethods,
                              effectivePayment,
                            ),
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: AppPalette.adapt(
                              context,
                              const Color(0xFFF8FAFC),
                              AppColorRole.subtle,
                            ),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: AppPalette.adapt(
                                context,
                                const Color(0xFFE2E8F0),
                                AppColorRole.subtle,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withValues(
                                    alpha: 0.12,
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  CategoryIcons.getPaymentMethodIcon(
                                    effectivePayment,
                                  ),
                                  size: 18,
                                  color: AppPalette.adapt(
                                    context,
                                    AppColors.primary,
                                    AppColorRole.accent,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _type == TransactionType.income
                                          ? 'Received In'
                                          : 'Payment',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppPalette.adapt(
                                          context,
                                          const Color(0xFF6D7A72),
                                          AppColorRole.muted,
                                        ),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      effectivePayment,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: AppPalette.adapt(
                                          context,
                                          const Color(0xFF212510),
                                          AppColorRole.text,
                                        ),
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.arrow_drop_down,
                                size: 20,
                                color: AppPalette.adapt(
                                  context,
                                  const Color(0xFF6D7A72),
                                  AppColorRole.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                )),
                const SizedBox(height: 16),

                // Amount Field (placed right before Note)
                TourTip(2, 'Check the amount', 'Confirm the amount and add a note or payee below so you can find the entry later.', child: TextFormField(
                  controller: _amountController,
                  focusNode: _amountFocusNode,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textInputAction: TextInputAction.next,
                  onFieldSubmitted: (_) => _moveFromAmountToNote(),
                  autofocus: !isEditing && !widget.autoOpenSelection,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    color:
                        _type == TransactionType.income
                            ? AppPalette.adapt(
                              context,
                              AppColors.primary,
                              AppColorRole.accent,
                            )
                            : AppPalette.adapt(
                              context,
                              const Color(0xFF212510),
                              AppColorRole.text,
                            ),
                  ),
                  decoration: InputDecoration(
                    prefixText: _type == TransactionType.income ? '+ ₹ ' : '₹ ',
                    prefixStyle: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      color:
                          _type == TransactionType.income
                              ? AppPalette.adapt(
                                context,
                                AppColors.primary,
                                AppColorRole.accent,
                              )
                              : AppPalette.adapt(
                                context,
                                const Color(0xFF212510),
                                AppColorRole.text,
                              ),
                    ),
                    labelText:
                        _type == TransactionType.income
                            ? 'Income Amount'
                            : 'Spend Amount',
                    labelStyle: TextStyle(
                      color: AppPalette.adapt(
                        context,
                        const Color(0xFF6D7A72),
                        AppColorRole.muted,
                      ),
                    ),
                    suffixIconConstraints: const BoxConstraints(
                      minWidth: 0,
                      minHeight: 0,
                    ),
                    suffixIcon: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: TextButton(
                        onPressed: _moveFromAmountToNote,
                        child: const Text(
                          'Next',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    filled: true,
                    fillColor: AppPalette.adapt(
                      context,
                      const Color(0xFFF8FAFC),
                      AppColorRole.subtle,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(
                        color: AppPalette.adapt(
                          context,
                          const Color(0xFFE2E8F0),
                          AppColorRole.border,
                        ),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(
                        color: AppPalette.adapt(
                          context,
                          const Color(0xFFE2E8F0),
                          AppColorRole.border,
                        ),
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(
                        color: AppColors.primary,
                        width: 2,
                      ),
                    ),
                  ),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) {
                      return 'Enter amount';
                    }
                    final num = double.tryParse(val.trim());
                    if (num == null || num <= 0) return 'Enter a valid amount';
                    return null;
                  },
                )),
                const SizedBox(height: 16),

                // Note / Payee
                TextFormField(
                  controller: _commentController,
                  focusNode: _noteFocusNode,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => FocusScope.of(context).unfocus(),
                  decoration: InputDecoration(
                    labelText: 'Note / Payee (Optional)',
                    labelStyle: TextStyle(
                      color: AppPalette.adapt(
                        context,
                        const Color(0xFF6D7A72),
                        AppColorRole.muted,
                      ),
                    ),
                    filled: true,
                    fillColor: AppPalette.adapt(
                      context,
                      const Color(0xFFF8FAFC),
                      AppColorRole.subtle,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(
                        color: AppPalette.adapt(
                          context,
                          const Color(0xFFE2E8F0),
                          AppColorRole.border,
                        ),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(
                        color: AppPalette.adapt(
                          context,
                          const Color(0xFFE2E8F0),
                          AppColorRole.border,
                        ),
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(
                        color: AppColors.primary,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Date Picker Selector Card
                InkWell(
                  onTap: _pickDate,
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: AppPalette.adapt(
                        context,
                        const Color(0xFFF8FAFC),
                        AppColorRole.subtle,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: AppPalette.adapt(
                          context,
                          const Color(0xFFE2E8F0),
                          AppColorRole.subtle,
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withValues(
                                    alpha: 0.12,
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  Icons.calendar_today,
                                  color: AppPalette.adapt(
                                    context,
                                    AppColors.primary,
                                    AppColorRole.accent,
                                  ),
                                  size: 18,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Transaction Date',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppPalette.adapt(
                                          context,
                                          const Color(0xFF6D7A72),
                                          AppColorRole.muted,
                                        ),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _formatDisplayDate(_selectedDate),
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: AppPalette.adapt(
                                          context,
                                          const Color(0xFF212510),
                                          AppColorRole.text,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppPalette.adapt(
                              context,
                              Colors.white,
                              AppColorRole.surface,
                            ),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: AppPalette.adapt(
                                context,
                                const Color(0xFFE2E8F0),
                                AppColorRole.subtle,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              Text(
                                'Change',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: AppPalette.adapt(
                                    context,
                                    AppColors.primary,
                                    AppColorRole.accent,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 2),
                              Icon(
                                Icons.arrow_drop_down,
                                size: 18,
                                color: AppPalette.adapt(
                                  context,
                                  AppColors.primary,
                                  AppColorRole.accent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                if (_type == TransactionType.expense &&
                    double.tryParse(_amountController.text) ==
                        (widget.expenseToEdit?.amount ?? widget.initialAmount))
                  for (final split in _splitMatches)
                    CheckboxListTile(
                      title: Text('Link Split payment: ${split['title']}'),
                      subtitle: const Text(
                        'Count only household shares in Family spending.',
                      ),
                      value: _splitPayment == split['id'],
                      onChanged:
                          (v) => setState(
                            () =>
                                _splitPayment = v == true ? split['id'] : null,
                          ),
                    ),
                if (_type == (widget.initialType ?? TransactionType.expense) &&
                    double.tryParse(_amountController.text) ==
                        widget.initialAmount &&
                    DateUtils.isSameDay(_selectedDate, DateTime.now()))
                  for (final transfer in _transferMatches)
                    ListTile(
                      leading: const Icon(Icons.swap_horiz),
                      title: Text(
                        'Already recorded as a family transfer on ${transfer['day']}?',
                      ),
                      trailing: TextButton(
                        onPressed: () {
                          _isSaved = true;
                          Navigator.pop(context, true);
                        },
                        child: const Text('Match'),
                      ),
                    ),
                TourTip(3, 'Receipt and privacy', 'Attach a receipt here. Family members can also hide transaction details.', child: TransactionDetailsExpander(
                  hidden: _familyHidden,
                  onHiddenChanged:
                      (value) => setState(() => _familyHidden = value),
                  hasReceipt: _receiptUrl != null,
                  receipt: _buildReceiptSection(),
                )),
                const SizedBox(height: 24),

                // Cancel + Submit Buttons
                if (widget.isAutoDetected) ...[
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 52,
                          child: OutlinedButton(
                            onPressed: () {
                              Navigator.of(context).pop();
                            },
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppPalette.adapt(
                                context,
                                const Color(0xFFA63832),
                                AppColorRole.danger,
                              ),
                              side: BorderSide(
                                color: AppPalette.adapt(
                                  context,
                                  Color(0xFFA63832),
                                  AppColorRole.danger,
                                ),
                                width: 1.5,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: const Text(
                              'Cancel',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: SizedBox(
                          height: 52,
                          child: ElevatedButton(
                            onPressed: _submit,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              elevation: 4,
                              shadowColor: AppColors.primary.withValues(
                                alpha: 0.3,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: Text(
                              _type == TransactionType.income
                                  ? 'Save Income'
                                  : 'Save Spend',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  // Normal Submit Button
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        elevation: 4,
                        shadowColor: AppColors.primary.withValues(alpha: 0.3),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Text(
                        isEditing
                            ? (_type == TransactionType.income
                                ? 'Update Income'
                                : 'Update Spend')
                            : (_type == TransactionType.income
                                ? 'Save Income'
                                : 'Save Spend'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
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
                        onPressed: _confirmDelete,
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
                          _type == TransactionType.income
                              ? 'Delete Income'
                              : 'Delete Expense',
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
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ];

  Widget _buildReceiptSection() => ExpenseReceiptSection(
    receiptUrl: _receiptUrl,
    title:
        _commentController.text.trim().isNotEmpty
            ? _commentController.text.trim()
            : '${_category ?? 'Transaction'} Bill',
    onRemove: () {
      if (_newlyUploadedReceiptUrl != null &&
          _newlyUploadedReceiptUrl == _receiptUrl) {
        CloudflareR2Service.instance.deleteByUrl(_newlyUploadedReceiptUrl!);
        _newlyUploadedReceiptUrl = null;
      }
      setState(() => _receiptUrl = null);
    },
    onAttach: () async {
      final chosen = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => const ReceiptAttachmentSheet(),
      );
      if (chosen == null || chosen.isEmpty || !mounted) return;
      setState(() {
        _receiptUrl = chosen;
        _newlyUploadedReceiptUrl = chosen;
      });
    },
  );
}
