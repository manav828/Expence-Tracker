import 'package:expense_tracker/widgets/walkthrough.dart';
import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_colors.dart';
import '../models/payment_reminder.dart';
import '../services/membership_access.dart';
import '../providers/expense_provider.dart';
import '../providers/reminder_provider.dart';
import '../utils/category_icons.dart';
import 'category_icon_picker_dialog.dart';
import 'searchable_selection_sheet.dart';

class AddEditReminderSheet extends StatefulWidget {
  final PaymentReminder? reminderToEdit;

  const AddEditReminderSheet({super.key, this.reminderToEdit});

  @override
  State<AddEditReminderSheet> createState() => _AddEditReminderSheetState();
}

class _AddEditReminderSheetState extends State<AddEditReminderSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _amountController;
  late final TextEditingController _customDaysController;
  late final TextEditingController _notesController;

  late String _selectedCategory;
  late String _selectedPaymentMethod;
  late ReminderFrequency _selectedFrequency;
  late DateTime _selectedDueDate;
  int? _dueDay;

  @override
  void initState() {
    super.initState();
    final rem = widget.reminderToEdit;
    _titleController = TextEditingController(text: rem?.title ?? '');
    _amountController = TextEditingController(
      text: rem != null && rem.amount > 0 ? rem.amount.toString() : '',
    );
    _customDaysController = TextEditingController(
      text: rem?.customIntervalDays?.toString() ?? '30',
    );
    _notesController = TextEditingController(text: rem?.notes ?? '');

    _selectedCategory = rem?.category ?? 'Bills & Utilities';
    _selectedPaymentMethod = rem?.paymentMethod ?? 'UPI';
    _selectedFrequency = rem?.frequency ?? ReminderFrequency.monthly;
    _selectedDueDate =
        rem?.nextDueDate ?? DateTime.now().add(const Duration(days: 1));
    _dueDay = rem?.dueDay ?? _selectedDueDate.day;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _customDaysController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<String?> _promptAddCustom(
    BuildContext context,
    bool isCategory, {
    String? initialText,
  }) async {
    final controller = TextEditingController(text: initialText ?? '');
    String? selectedIconKey;

    return await showDialog<String>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder: (ctx, setDialogState) {
              return AlertDialog(
                backgroundColor: AppPalette.adapt(
                  context,
                  Colors.white,
                  AppColorRole.surface,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                title: Text(
                  isCategory ? 'New Category' : 'New Payment Method',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: controller,
                      autofocus: true,
                      onChanged: (_) => setDialogState(() {}),
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(
                        hintText:
                            isCategory
                                ? 'e.g. Wi-Fi, Rent'
                                : 'e.g. Credit Card, Wallet',
                        filled: true,
                        fillColor: AppPalette.adapt(
                          context,
                          const Color(0xFFF8FAFC),
                          AppColorRole.subtle,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                            color: AppPalette.adapt(
                              context,
                              Color(0xFFE2E8F0),
                              AppColorRole.border,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (isCategory) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final suggestion =
                              selectedIconKey ??
                              CategoryIcons.getKeyForCategory(controller.text);
                          final picked = await CategoryIconPickerDialog.show(
                            ctx,
                            currentIconKey: suggestion,
                          );
                          if (picked != null && ctx.mounted) {
                            setDialogState(() => selectedIconKey = picked.key);
                          }
                        },
                        icon: Icon(
                          CategoryIcons.optionForKey(
                            selectedIconKey ??
                                CategoryIcons.getKeyForCategory(
                                  controller.text,
                                ),
                          ).icon,
                        ),
                        label: const Text('Choose icon'),
                      ),
                    ],
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(
                      'Cancel',
                      style: TextStyle(
                        color: AppPalette.adapt(
                          context,
                          AppColors.textMuted,
                          AppColorRole.muted,
                        ),
                      ),
                    ),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: () async {
                      final text = controller.text.trim();
                      if (text.isNotEmpty) {
                        final provider = ctx.read<ExpenseProvider>();
                        if (isCategory) {
                          final iconKey = selectedIconKey;
                          if (iconKey != null)
                            await CategoryIcons.setCustomIcon(text, iconKey);
                          await provider.addCategory(text);
                        } else {
                          await provider.addPaymentMethod(text);
                        }
                        if (ctx.mounted) Navigator.pop(ctx, text);
                      }
                    },
                    child: const Text(
                      'Add',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ],
              );
            },
          ),
    );
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final earliest = now.subtract(const Duration(days: 365));
    final latest = now.add(const Duration(days: 365 * 5));
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDueDate,
      firstDate: _selectedDueDate.isBefore(earliest) ? _selectedDueDate : earliest,
      lastDate: _selectedDueDate.isAfter(latest) ? _selectedDueDate : latest,
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDueDate = picked;
        _dueDay = picked.day;
      });
    }
  }

  void _save() async {
    if (!_formKey.currentState!.validate()) return;

    final expenseProvider = context.read<ExpenseProvider>();
    final categories = expenseProvider.getSortedCategories();
    final paymentMethods = expenseProvider.getSortedPaymentMethods();
    final effectiveCategory =
        categories.contains(_selectedCategory)
            ? _selectedCategory
            : (categories.firstOrNull ?? _selectedCategory);
    final effectivePayment =
        paymentMethods.contains(_selectedPaymentMethod)
            ? _selectedPaymentMethod
            : (paymentMethods.firstOrNull ?? _selectedPaymentMethod);

    final title = _titleController.text.trim();
    final amount = double.tryParse(_amountController.text.trim()) ?? 0.0;
    final customDays =
        _selectedFrequency == ReminderFrequency.customDays
            ? int.tryParse(_customDaysController.text.trim())
            : null;

    final reminder = PaymentReminder(
      id: widget.reminderToEdit?.id,
      userId: widget.reminderToEdit?.userId,
      title: title,
      amount: amount,
      category: effectiveCategory,
      paymentMethod: effectivePayment,
      frequency: _selectedFrequency,
      customIntervalDays: customDays,
      dueDay: _selectedFrequency != ReminderFrequency.oneTime ? _dueDay : null,
      dueDate:
          _selectedFrequency == ReminderFrequency.oneTime
              ? _selectedDueDate
              : null,
      nextDueDate: _selectedDueDate,
      lastPaidDate: widget.reminderToEdit?.lastPaidDate,
      notifiedDayBeforeAt: widget.reminderToEdit?.notifiedDayBeforeAt,
      notifiedDueDayAt: widget.reminderToEdit?.notifiedDueDayAt,
      isActive: widget.reminderToEdit?.isActive ?? true,
      isCompleted: widget.reminderToEdit?.isCompleted ?? false,
      splitGroupId: widget.reminderToEdit?.splitGroupId,
      splitType: widget.reminderToEdit?.splitType ?? ReminderSplitType.personal,
      splitTargetMemberId: widget.reminderToEdit?.splitTargetMemberId,
      notes:
          _notesController.text.trim().isNotEmpty
              ? _notesController.text.trim()
              : null,
    );

    final provider = context.read<ReminderProvider>();
    final addsRecurring =
        reminder.frequency != ReminderFrequency.oneTime &&
        (widget.reminderToEdit == null ||
            widget.reminderToEdit!.frequency == ReminderFrequency.oneTime);
    if (addsRecurring &&
        provider.activeReminders
                .where((r) => r.frequency != ReminderFrequency.oneTime)
                .length >=
            3) {
      if (!await MembershipAccess.allowPlus(
            context,
            'More recurring reminders',
          ) ||
          !mounted)
        return;
    }
    if (widget.reminderToEdit == null) {
      await provider.addReminder(reminder);
    } else {
      await provider.updateReminder(reminder);
    }

    if (mounted) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.reminderToEdit == null
                ? 'Reminder for "$title" scheduled!'
                : 'Reminder "$title" updated!',
          ),
          backgroundColor: AppColors.primary,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Widget _buildSearchableSelectorField({
    required String label,
    required String value,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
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
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  icon,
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
                      label,
                      style: TextStyle(
                        fontSize: 11,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF6D7A72),
                          AppColorRole.muted,
                        ),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppPalette.adapt(
                          context,
                          AppColors.textPrimary,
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
                  Color(0xFF6D7A72),
                  AppColorRole.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final expenseProvider = context.watch<ExpenseProvider>();
    final categories = expenseProvider.getSortedCategories();
    final paymentMethods = expenseProvider.getSortedPaymentMethods();
    final effectiveCategory =
        categories.contains(_selectedCategory)
            ? _selectedCategory
            : (categories.firstOrNull ?? _selectedCategory);
    final effectivePayment =
        paymentMethods.contains(_selectedPaymentMethod)
            ? _selectedPaymentMethod
            : (paymentMethods.firstOrNull ?? _selectedPaymentMethod);

    return Walkthrough('bills.edit', child: Container(
      decoration: BoxDecoration(
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
            left: 20,
            right: 20,
            top: 16,
          ),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header Handle
                  Center(
                    child: Container(
                      width: 44,
                      height: 5,
                      decoration: BoxDecoration(
                        color: AppPalette.adapt(
                          context,
                          Colors.grey.shade300,
                          AppColorRole.outline,
                        ),
                        borderRadius: BorderRadius.circular(2.5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Sheet Title
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.alarm_add_rounded,
                          color: AppPalette.adapt(
                            context,
                            AppColors.primary,
                            AppColorRole.accent,
                          ),
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          widget.reminderToEdit == null
                              ? 'Add Payment Reminder'
                              : 'Edit Payment Reminder',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            color: AppPalette.adapt(
                              context,
                              AppColors.textPrimary,
                              AppColorRole.text,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Title & Amount
                  TourTip(1, 'Name your bill', 'Give the reminder a recognisable name, like Rent or Credit card.', child: TextFormField(
                    controller: _titleController,
                    decoration: InputDecoration(
                      labelText: 'Bill / Reminder Name',
                      hintText: 'e.g., Flat Rent, Electricity, Wi-Fi',
                      prefixIcon: const Icon(Icons.receipt_long_rounded),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    validator:
                        (v) =>
                            v == null || v.trim().isEmpty
                                ? 'Enter reminder title'
                                : null,
                  )),
                  const SizedBox(height: 14),

                  TourTip(2, 'Amount is optional', 'Leave this blank if the amount changes. Enter the actual amount when you pay.', child: TextFormField(
                    controller: _amountController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Amount (optional)',
                      hintText: '15000',
                      prefixIcon: const Icon(Icons.currency_rupee_rounded),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    validator: (value) {
                      final input = value?.trim() ?? '';
                      if (input.isEmpty) return null;
                      final amount = double.tryParse(input);
                      return amount == null ||
                              !amount.isFinite ||
                              amount <= 0 ||
                              amount > 9999999999.99
                          ? 'Enter a valid amount'
                          : null;
                    },
                  )),
                  const SizedBox(height: 18),

                  // Frequency Selector
                  Text(
                    'Frequency / Recurrence',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: AppPalette.adapt(
                        context,
                        AppColors.textPrimary,
                        AppColorRole.text,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TourTip(3, 'Choose how often', 'Set a one-time reminder or repeat it at a regular interval.', child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children:
                        ReminderFrequency.values.map((freq) {
                          final isSelected = _selectedFrequency == freq;
                          return ChoiceChip(
                            label: Text(freq.label),
                            selected: isSelected,
                            onSelected: (val) {
                              if (val)
                                setState(() => _selectedFrequency = freq);
                            },
                            selectedColor: AppColors.primary,
                            labelStyle: TextStyle(
                              color:
                                  isSelected
                                      ? Colors.white
                                      : AppPalette.adapt(
                                        context,
                                        AppColors.textPrimary,
                                        AppColorRole.text,
                                      ),
                              fontWeight:
                                  isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                              fontSize: 12.5,
                            ),
                            backgroundColor: AppPalette.adapt(
                              context,
                              AppColors.surfaceSubtle,
                              AppColorRole.subtle,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          );
                        }).toList(),
                  )),
                  const SizedBox(height: 14),

                  // Custom Interval Input (if customDays)
                  if (_selectedFrequency == ReminderFrequency.customDays) ...[
                    TextFormField(
                      controller: _customDaysController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Repeat Every (Days)',
                        hintText: 'e.g. 28 for mobile prepaid plan',
                        prefixIcon: const Icon(Icons.repeat_rounded),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      validator: (v) {
                        final n = int.tryParse(v ?? '');
                        if (n == null || n <= 0) return 'Enter valid days';
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                  ],

                  // Due Date Selector
                  TourTip(4, 'Set the due date', 'Choose when the payment is due, then select when to be reminded.', child: InkWell(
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
                          AppColors.surfaceSubtle,
                          AppColorRole.subtle,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppPalette.adapt(
                            context,
                            Colors.grey.shade300,
                            AppColorRole.outline,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.calendar_month_rounded,
                            color: AppPalette.adapt(
                              context,
                              AppColors.primary,
                              AppColorRole.accent,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _selectedFrequency ==
                                          ReminderFrequency.oneTime
                                      ? 'Due Date (One-Time)'
                                      : 'Next Due Date (Repeats ${_selectedFrequency.label.toLowerCase()})',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppPalette.adapt(
                                      context,
                                      AppColors.textMuted,
                                      AppColorRole.muted,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  DateFormat(
                                    'EEEE, d MMMM yyyy',
                                  ).format(_selectedDueDate),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 14,
                            color: AppPalette.adapt(
                              context,
                              AppColors.textMuted,
                              AppColorRole.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )),
                  const SizedBox(height: 18),

                  // Searchable Category & Payment Method Selectors
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildSearchableSelectorField(
                        label: 'Category',
                        value: effectiveCategory,
                        icon: CategoryIcons.get(effectiveCategory),
                        onTap: () async {
                          final selected = await SearchableSelectionSheet.show(
                            context,
                            title: 'Select Category',
                            items: categories,
                            selectedItem: effectiveCategory,
                            isCategory: true,
                            onAddNew: (query) async {
                              final created = await _promptAddCustom(
                                context,
                                true,
                                initialText: query,
                              );
                              if (created != null && mounted) {
                                setState(() => _selectedCategory = created);
                              }
                            },
                          );
                          if (selected != null && mounted) {
                            setState(() => _selectedCategory = selected);
                          }
                        },
                      ),
                      const SizedBox(width: 10),
                      _buildSearchableSelectorField(
                        label: 'Payment Method',
                        value: effectivePayment,
                        icon: CategoryIcons.getPaymentMethodIcon(
                          effectivePayment,
                        ),
                        onTap: () async {
                          final selected = await SearchableSelectionSheet.show(
                            context,
                            title: 'Select Payment Method',
                            items: paymentMethods,
                            selectedItem: effectivePayment,
                            isCategory: false,
                            onAddNew: (query) async {
                              final created = await _promptAddCustom(
                                context,
                                false,
                                initialText: query,
                              );
                              if (created != null && mounted) {
                                setState(
                                  () => _selectedPaymentMethod = created,
                                );
                              }
                            },
                          );
                          if (selected != null && mounted) {
                            setState(() => _selectedPaymentMethod = selected);
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Optional Notes
                  TextFormField(
                    controller: _notesController,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'Notes / Account Details (Optional)',
                      hintText:
                          'e.g. Account number, consumer ID, landlord UPI',
                      prefixIcon: const Icon(Icons.notes_rounded),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Save Button
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        elevation: 2,
                      ),
                      child: Text(
                        widget.reminderToEdit == null
                            ? 'Set Payment Reminder'
                            : 'Update Reminder',
                        style: const TextStyle(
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
        ),
      ),
    ));
  }
}
