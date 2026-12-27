import 'package:expense_tracker/services/usage_metrics.dart';
import 'package:expense_tracker/services/play_prompts.dart';
import 'package:expense_tracker/widgets/walkthrough.dart';
import 'dart:async';
import 'package:expense_tracker/core/theme/app_palette.dart';
import '../core/theme/app_motion.dart';
import '../services/family_finance.dart';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_colors.dart';
import '../models/expense.dart';
import '../providers/budget_provider.dart';
import '../providers/expense_provider.dart';
import '../services/auth_service.dart';
import '../services/cloudflare_r2_service.dart';
import '../utils/category_icons.dart';
import '../utils/haptics.dart';
import 'common/responsive_layout.dart';
import 'receipt_attachment_sheet.dart';
import 'expense_receipt_section.dart';
import 'transaction_details_expander.dart';
import 'searchable_selection_sheet.dart';

class _AddAnotherEntryButton extends StatelessWidget {
  const _AddAnotherEntryButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.add_rounded, size: 19),
        label: const Text('Add Another Entry'),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          foregroundColor: AppPalette.adapt(
            context,
            AppColors.primary,
            AppColorRole.accent,
          ),
          side: BorderSide(
            color: AppPalette.adapt(
              context,
              AppColors.outlineVariant,
              AppColorRole.outline,
            ),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }
}

class MultipleEntriesForm extends StatefulWidget {
  const MultipleEntriesForm({
    super.key,
    required this.firstEntry,
    required this.firstAmountText,
    required this.addCustomOption,
    required this.onInitialReceiptSaved,
    this.autoOpenSelection = false,
  });

  final Expense firstEntry;
  final String firstAmountText;
  final Future<String?> Function(bool isCategory, bool isIncome, String? query)
  addCustomOption;
  final VoidCallback onInitialReceiptSaved;
  final bool autoOpenSelection;

  @override
  State<MultipleEntriesForm> createState() => _MultipleEntriesFormState();
}

class _MultipleEntriesFormState extends State<MultipleEntriesForm> {
  final _formKey = GlobalKey<FormState>();
  final _currency = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );
  late final List<_EntryDraft> _entries;
  final _draftReceipts = <String>{};
  bool _saving = false;
  bool _hasStartedGuidedFlow = false;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    final first = widget.firstEntry;
    final entry = _EntryDraft(
      amount: widget.firstAmountText,
      note: first.comment ?? '',
      date: first.dateTime,
      type: first.type,
      category: first.category,
      paymentMethod: first.paymentMethod,
      receiptUrl: first.receiptUrl,
    );
    _entries = [entry];
    if (widget.autoOpenSelection) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _runInitialSelectionFlow(entry);
      });
    }
  }

  @override
  void dispose() {
    for (final entry in _entries) {
      entry.dispose();
    }
    for (final url in _draftReceipts) {
      CloudflareR2Service.instance.deleteByUrl(url);
    }
    super.dispose();
  }

  Future<void> _runInitialSelectionFlow(_EntryDraft entry) async {
    if (_hasStartedGuidedFlow || !mounted || !_entries.contains(entry)) return;
    _hasStartedGuidedFlow = true;
    final selectedCategory = await _pickOption(entry, isCategory: true);
    if (!mounted || !_entries.contains(entry) || selectedCategory == null) {
      return;
    }
    final selectedPayment = await _pickOption(entry, isCategory: false);
    if (!mounted || !_entries.contains(entry) || selectedPayment == null) {
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 220));
    if (!mounted || !_entries.contains(entry)) return;
    entry.amountFocus.requestFocus();
    _scrollTo(entry);
  }

  void _moveFromAmountToNote(_EntryDraft entry) {
    if (!mounted || !_entries.contains(entry)) return;
    entry.noteFocus.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_entries.contains(entry)) return;
      final target = entry.noteField.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          duration: AppMotion.duration(context),
          alignment: 0.25,
        );
      }
    });
  }

  Future<void> _attachReceipt(_EntryDraft entry) async {
    final url = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const ReceiptAttachmentSheet(),
    );
    if (url == null || url.isEmpty) return;
    if (!mounted || !_entries.contains(entry)) {
      CloudflareR2Service.instance.deleteByUrl(url);
      return;
    }
    setState(() {
      _draftReceipts.add(url);
      entry.receiptUrl = url;
    });
  }

  void _discardReceipt(_EntryDraft entry) {
    final url = entry.receiptUrl;
    entry.receiptUrl = null;
    if (url != null && _draftReceipts.remove(url)) {
      CloudflareR2Service.instance.deleteByUrl(url);
    }
  }

  _EntryDraft _blankAfter(_EntryDraft previous) => _EntryDraft(
    date: previous.date,
    type: previous.type,
    category: previous.category,
    paymentMethod: previous.paymentMethod,
  );

  void _addEntry() {
    FocusScope.of(context).unfocus();
    final entry = _blankAfter(_entries.last);
    setState(() => _entries.add(entry));
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollTo(entry));
  }

  void _scrollTo(_EntryDraft entry) {
    final target = entry.amountField.currentContext;
    if (!mounted || target == null) return;
    Scrollable.ensureVisible(
      target,
      duration: AppMotion.duration(context),
      alignment: 0.15,
    );
  }

  List<String> _categories(ExpenseProvider provider, TransactionType type) =>
      type == TransactionType.income
          ? provider.incomeCategories
          : provider.categories;

  Future<String?> _pickOption(
    _EntryDraft entry, {
    required bool isCategory,
  }) async {
    final provider = context.read<ExpenseProvider>();
    final isIncome = entry.type == TransactionType.income;
    String? chosen;
    final selected = await SearchableSelectionSheet.show(
      context,
      title:
          isCategory
              ? (isIncome ? 'Select Income Category' : 'Select Category')
              : 'Select Payment Method',
      items:
          isCategory
              ? _categories(provider, entry.type)
              : provider.paymentMethods,
      selectedItem: isCategory ? entry.category : entry.paymentMethod,
      isCategory: isCategory,
      isIncomeCategory: isCategory && isIncome,
      compact: true,
      onAddNew: (String? query) async {
        final created = await widget.addCustomOption(
          isCategory,
          isIncome,
          query,
        );
        if (created != null) {
          chosen = created;
          _setOption(entry, created, isCategory: isCategory);
        }
      },
    );
    if (selected != null) {
      chosen = selected;
      _setOption(entry, selected, isCategory: isCategory);
    }
    return chosen;
  }

  void _setOption(
    _EntryDraft entry,
    String choice, {
    required bool isCategory,
  }) {
    if (!mounted || !_entries.contains(entry)) return;
    setState(() {
      if (isCategory) {
        entry.category = choice;
      } else {
        entry.paymentMethod = choice;
      }
    });
  }

  Future<void> _pickDate(_EntryDraft entry) async {
    final selected = await showDatePicker(
      context: context,
      initialDate: entry.date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (selected == null || !mounted || !_entries.contains(entry)) return;
    setState(
      () =>
          entry.date = DateTime(
            selected.year,
            selected.month,
            selected.day,
            entry.date.hour,
            entry.date.minute,
          ),
    );
  }

  Future<void> _saveEntries() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) {
      _scrollTo(_entries.firstWhere((entry) => entry.parsedAmount == null));
      return;
    }

    FocusScope.of(context).unfocus();
    final provider = context.read<ExpenseProvider>();
    final budgets = context.read<BudgetProvider?>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final userId = AuthService.instance.currentUser?.id;
    final usedTimestamps =
        provider.expenses.map((expense) => expense.createdAt).toSet();
    final drafts = List.of(_entries);
    final exceededCategories = <String>{};
    var timestamp = DateTime.now().millisecondsSinceEpoch;
    var savedCount = 0;

    setState(() {
      _saving = true;
      _saveError = null;
    });

    for (final entry in drafts) {
      if (!mounted || AuthService.instance.currentUser?.id != userId) break;
      while (!usedTimestamps.add(timestamp)) {
        timestamp++;
      }
      final expense = Expense(
        amount: entry.parsedAmount!,
        category: entry.category,
        paymentMethod: entry.paymentMethod,
        comment: entry.note.trim().isEmpty ? null : entry.note.trim(),
        receiptUrl: entry.receiptUrl,
        expenseDate: entry.date.millisecondsSinceEpoch,
        createdAt: timestamp,
        updatedAt: timestamp,
        type: entry.type,
      );
      try {
        await provider.addExpense(
          expense,
          familyHidden:
              entry.familyHidden ??
              (FamilyFinance.instance.home?['hidden'] == true),
        );
      } catch (error) {
        debugPrint('Could not save entry: $error');
        break;
      }
      savedCount++;
      PlayPrompts.saved();
      if (expense.type == TransactionType.expense) {
        UsageMetrics.record(UsageEvent.expenseCreated);
      }
      final receipt = expense.receiptUrl;
      if (receipt != null) {
        _draftReceipts.remove(receipt);
        if (receipt == widget.firstEntry.receiptUrl) {
          widget.onInitialReceiptSaved();
        }
      }
      if (mounted &&
          budgets?.checkForOverspend(expense, provider.expenses) != null) {
        exceededCategories.add(expense.category);
      }
    }

    if (!mounted) return;
    if (savedCount == drafts.length) {
      final noun = savedCount == 1 ? 'entry' : 'entries';
      // The banner already identifies the most recent over-limit category.
      final budgetNotice = exceededCategories.length > 1
          ? ' ${exceededCategories.length} budgets exceeded.'
          : '';
      unawaited(AppHaptics.successPulse());
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(content: Text('Saved $savedCount $noun.$budgetNotice')),
      );
      return;
    }

    setState(() {
      _entries.removeRange(0, savedCount);
      _saving = false;
      _saveError =
          savedCount == 0
              ? 'Couldn’t save the entries. Your drafts are still here. Try again.'
              : 'Saved $savedCount. ${_entries.length} left to save. Try again.';
    });
  }

  void _changeType(_EntryDraft entry, TransactionType type) {
    if (_saving || entry.type == type) return;
    setState(() {
      entry.type = type;
      entry.category = _categories(context.read<ExpenseProvider>(), type).first;
    });
  }

  Widget _typeToggle(_EntryDraft entry) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppPalette.adapt(
          context,
          AppColors.surfaceSubtle,
          AppColorRole.subtle,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppPalette.adapt(
            context,
            AppColors.borderSubtle,
            AppColorRole.border,
          ),
        ),
      ),
      child: Row(
        children: [
          for (final type in TransactionType.values)
            Expanded(
              child: TextButton.icon(
                onPressed: _saving ? null : () => _changeType(entry, type),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  backgroundColor:
                      entry.type == type
                          ? AppPalette.adapt(
                            context,
                            AppColors.surface,
                            AppColorRole.surface,
                          )
                          : Colors.transparent,
                  foregroundColor:
                      entry.type != type
                          ? AppPalette.adapt(
                            context,
                            AppColors.textMuted,
                            AppColorRole.muted,
                          )
                          : type == TransactionType.expense
                          ? AppPalette.adapt(
                            context,
                            AppColors.error,
                            AppColorRole.danger,
                          )
                          : AppPalette.adapt(
                            context,
                            AppColors.primary,
                            AppColorRole.accent,
                          ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: Icon(
                  type == TransactionType.expense
                      ? Icons.arrow_upward_rounded
                      : Icons.arrow_downward_rounded,
                  size: 16,
                ),
                label: Text(
                  type == TransactionType.expense
                      ? 'Expense (Debit)'
                      : 'Income (Credit)',
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = _entries.fold(
      0.0,
      (sum, entry) => sum + (entry.parsedAmount ?? 0),
    );
    final surfaceColor = AppPalette.adapt(
      context,
      AppColors.surface,
      AppColorRole.surface,
    );
    final bgColor = AppPalette.adapt(
      context,
      AppColors.background,
      AppColorRole.background,
    );
    final title =
        _entries.length > 1
            ? 'Add Transactions'
            : _entries.single.type == TransactionType.income
            ? 'Add Income'
            : 'Add Spend';
    final subtitle =
        _entries.length > 1
            ? 'Record transactions in your personal ledger'
            : _entries.single.type == TransactionType.income
            ? 'Record an inflow into your personal ledger'
            : 'Record an outflow into your personal ledger';

    return Walkthrough('entries.add', child: PopScope(
      canPop: !_saving,
      child: Scaffold(
        backgroundColor: bgColor,
        appBar: AppBar(
          backgroundColor: surfaceColor,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            tooltip: 'Close entries',
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            icon: Icon(
              Icons.arrow_back_rounded,
              color: AppPalette.adapt(
                context,
                AppColors.textPrimary,
                AppColorRole.text,
              ),
            ),
          ),
          titleSpacing: 4,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: AppPalette.adapt(
                    context,
                    AppColors.textPrimary,
                    AppColorRole.text,
                  ),
                  letterSpacing: -.3,
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11.5,
                  color: AppPalette.adapt(
                    context,
                    AppColors.textMuted,
                    AppColorRole.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
        body: ResponsiveCenter(
          maxWidth: 680,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: AppPalette.adapt(
                    context,
                    AppColors.primaryLight,
                    AppColorRole.accentFill,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Text(
                      'Entries (${_entries.length})',
                      style: TextStyle(
                        color: AppPalette.adapt(
                          context,
                          AppColors.primaryDark,
                          AppColorRole.accent,
                        ),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Semantics(
                      label: 'Entry total',
                      child: Text(
                        _currency.format(total),
                        style: TextStyle(
                          color: AppPalette.adapt(
                            context,
                            AppColors.primaryDark,
                            AppColorRole.accent,
                          ),
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: AbsorbPointer(
                    absorbing: _saving,
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_entries.length == 1) TourTip(1, 'Expense or income?', 'Choose whether money went out or came in. Each type has its own categories.', child: _typeToggle(_entries.single)),
                          for (final (index, entry) in _entries.indexed) ...[
                            AppReveal(
                              key: ObjectKey(entry),
                              child: index == 0
                                  ? TourTip(2, 'Fill in the details', 'Choose a category and payment method, enter the amount and check the date.', child: _buildEntry(entry, index))
                                  : _buildEntry(entry, index),
                            ),
                            const SizedBox(height: 16),
                          ],
                          TourTip(4, 'Record several at once', 'Add another entry to save multiple transactions together.', child: _AddAnotherEntryButton(
                            onPressed: _saving ? null : _addEntry,
                          )),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: surfaceColor,
                  border: Border(
                    top: BorderSide(
                      color: AppPalette.adapt(
                        context,
                        AppColors.borderSubtle,
                        AppColorRole.border,
                      ),
                    ),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_saveError != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Semantics(
                              liveRegion: true,
                              child: Text(
                                _saveError!,
                                style: TextStyle(
                                  color: AppPalette.adapt(
                                    context,
                                    AppColors.error,
                                    AppColorRole.danger,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        FilledButton(
                          onPressed: _saving ? null : _saveEntries,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 50),
                          ),
                          child: Text(
                            _saving
                                ? 'Saving…'
                                : _entries.length == 1
                                ? 'Save Entry'
                                : 'Save ${_entries.length} Entries',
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
      ),
    ));
  }

  Widget _buildEntry(_EntryDraft entry, int index) {
    final isIncome = entry.type == TransactionType.income;
    final amount = TextFormField(
      key: entry.amountField,
      focusNode: entry.amountFocus,
      initialValue: entry.amount,
      enabled: !_saving,
      onChanged: (value) => setState(() => entry.amount = value),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction: TextInputAction.next,
      onFieldSubmitted: (_) => _moveFromAmountToNote(entry),
      style: TextStyle(
        fontSize: 16,
        height: 22 / 16,
        fontWeight: FontWeight.w700,
        color:
            isIncome
                ? AppPalette.adapt(
                  context,
                  AppColors.primary,
                  AppColorRole.accent,
                )
                : AppPalette.adapt(
                  context,
                  AppColors.textPrimary,
                  AppColorRole.text,
                ),
      ),
      decoration: _fieldDecoration(
        'Amount',
        prefixText: isIncome ? '+ ₹ ' : '₹ ',
      ).copyWith(
        constraints: const BoxConstraints(minHeight: 50),
        suffixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
        suffixIcon: Padding(
          padding: const EdgeInsets.only(right: 6),
          child: TextButton(
            key: ValueKey<String>('entry_amount_next_$index'),
            onPressed: _saving ? null : () => _moveFromAmountToNote(entry),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'Next',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
            ),
          ),
        ),
      ),
      validator:
          (_) => entry.parsedAmount == null ? 'Enter a valid amount' : null,
    );
    final category = _EntrySelector(
      caption: 'Category',
      label: entry.category,
      tooltip: 'Category for entry ${index + 1}',
      icon: CategoryIcons.get(entry.category),
      onPressed: _saving ? null : () => _pickOption(entry, isCategory: true),
    );
    final payment = _EntrySelector(
      caption: isIncome ? 'Received In' : 'Payment Method',
      label: entry.paymentMethod,
      tooltip: 'Payment method for entry ${index + 1}',
      icon: CategoryIcons.getPaymentMethodIcon(entry.paymentMethod),
      onPressed: _saving ? null : () => _pickOption(entry, isCategory: false),
    );
    final date = _EntrySelector(
      caption: 'Date',
      label:
          DateUtils.isSameDay(entry.date, DateTime.now())
              ? 'Today, ${DateFormat('d MMM').format(entry.date)}'
              : DateFormat('d MMM yyyy').format(entry.date),
      tooltip: 'Date for entry ${index + 1}',
      icon: Icons.calendar_today_outlined,
      onPressed: _saving ? null : () => _pickDate(entry),
    );
    final note = TextFormField(
      key: entry.noteField,
      focusNode: entry.noteFocus,
      style: const TextStyle(fontSize: 14, height: 20 / 14),
      initialValue: entry.note,
      enabled: !_saving,
      onChanged: (value) => entry.note = value,
      textInputAction: TextInputAction.done,
      onFieldSubmitted: (_) => FocusScope.of(context).unfocus(),
      decoration: _fieldDecoration(
        'Note (optional)',
        icon: Icons.notes_rounded,
      ),
    );
    return Container(
      key: ObjectKey(entry),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: AppPalette.adapt(
          context,
          AppColors.surface,
          AppColorRole.surface,
        ),
        border: Border.all(
          color: AppPalette.adapt(
            context,
            AppColors.borderSubtle,
            AppColorRole.border,
          ),
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final pairAmountAndNote = constraints.maxWidth >= 460;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_entries.length > 1)
                Row(
                  children: [
                    CircleAvatar(
                      radius: 12,
                      backgroundColor: AppPalette.adapt(
                        context,
                        AppColors.primaryLight,
                        AppColorRole.accentFill,
                      ),
                      foregroundColor: AppPalette.adapt(
                        context,
                        AppColors.primaryDark,
                        AppColorRole.accent,
                      ),
                      child: Text(
                        '${index + 1}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    const Spacer(),
                    PopupMenuButton<TransactionType>(
                      enabled: !_saving,
                      tooltip: 'Transaction type for entry ${index + 1}',
                      initialValue: entry.type,
                      onSelected: (type) => _changeType(entry, type),
                      itemBuilder:
                          (_) => const [
                            PopupMenuItem(
                              value: TransactionType.expense,
                              child: Text('Expense'),
                            ),
                            PopupMenuItem(
                              value: TransactionType.income,
                              child: Text('Income'),
                            ),
                          ],
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 12,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              isIncome ? 'Income' : 'Expense',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Icon(
                              Icons.expand_more,
                              size: 16,
                              color: AppPalette.adapt(
                                context,
                                AppColors.primary,
                                AppColorRole.accent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove entry ${index + 1}',
                      onPressed:
                          _saving || _entries.length == 1
                              ? null
                              : () {
                                setState(() {
                                  _discardReceipt(entry);
                                  entry.dispose();
                                  _entries.remove(entry);
                                });
                              },
                      icon: const Icon(Icons.delete_outline_rounded, size: 19),
                    ),
                  ],
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: category),
                  const SizedBox(width: 8),
                  Expanded(child: payment),
                ],
              ),
              const SizedBox(height: 8),
              if (pairAmountAndNote)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 2, child: amount),
                    const SizedBox(width: 8),
                    Expanded(flex: 3, child: note),
                  ],
                )
              else ...[
                amount,
                const SizedBox(height: 8),
                note,
              ],
              const SizedBox(height: 8),
              date,
              const Divider(height: 20),
              TourTip(3, 'Receipt and privacy', 'Expand to attach a receipt or hide the details of this transaction from your family.', enabled: index == 0, child: TransactionDetailsExpander(
                key: _EntryDetailsKey(entry),
                hidden: entry.familyHidden,
                onHiddenChanged:
                    (value) => setState(
                      () => entry.familyHidden = value,
                    ),
                hasReceipt: entry.receiptUrl != null,
                receipt: ExpenseReceiptSection(
                  receiptUrl: entry.receiptUrl,
                  title:
                      entry.note.trim().isEmpty
                          ? '${entry.category} Bill'
                          : entry.note.trim(),
                  onAttach:
                      _saving
                          ? null
                          : () => _attachReceipt(entry),
                  onRemove:
                      _saving
                          ? null
                          : () => setState(
                            () => _discardReceipt(entry),
                          ),
                ),
              )),
            ],
          );
        },
      ),
    );
  }

  InputDecoration _fieldDecoration(
    String label, {
    String? prefixText,
    IconData? icon,
  }) {
    return InputDecoration(
      labelText: label,
      floatingLabelBehavior: FloatingLabelBehavior.never,
      isDense: true,
      constraints: const BoxConstraints(minHeight: 48),
      prefixText: prefixText,
      prefixIcon:
          icon == null
              ? null
              : Icon(
                icon,
                size: 17,
                color: AppPalette.adapt(
                  context,
                  AppColors.primary,
                  AppColorRole.accent,
                ),
              ),
      prefixIconConstraints: const BoxConstraints(minWidth: 34),
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      filled: true,
      fillColor: AppPalette.adapt(
        context,
        AppColors.surfaceSubtle,
        AppColorRole.subtle,
      ),
      border: _fieldBorder(context),
      enabledBorder: _fieldBorder(context),
    );
  }
}

OutlineInputBorder _fieldBorder(BuildContext context) => OutlineInputBorder(
  borderRadius: BorderRadius.all(Radius.circular(10)),
  borderSide: BorderSide(
    color: AppPalette.adapt(
      context,
      AppColors.borderSubtle,
      AppColorRole.border,
    ),
  ),
);

class _EntrySelector extends StatelessWidget {
  const _EntrySelector({
    required this.caption,
    required this.label,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String caption;
  final String label;
  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          minimumSize: const Size(0, 52),
          backgroundColor: AppPalette.adapt(
            context,
            AppColors.surfaceSubtle,
            AppColorRole.subtle,
          ),
          foregroundColor: AppPalette.adapt(
            context,
            AppColors.textPrimary,
            AppColorRole.text,
          ),
          side: BorderSide(
            color: AppPalette.adapt(
              context,
              AppColors.borderSubtle,
              AppColorRole.border,
            ),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 18,
              color: AppPalette.adapt(
                context,
                AppColors.primary,
                AppColorRole.accent,
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      height: 1.1,
                      fontWeight: FontWeight.w600,
                      color: AppPalette.adapt(
                        context,
                        AppColors.textMuted,
                        AppColorRole.muted,
                      ),
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.expand_more,
              size: 16,
              color: AppPalette.adapt(
                context,
                AppColors.textMuted,
                AppColorRole.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EntryDetailsKey extends ObjectKey {
  const _EntryDetailsKey(super.value);
}

class _EntryDraft {
  bool? familyHidden;
  _EntryDraft({
    this.amount = '',
    this.note = '',
    required this.date,
    required this.type,
    required this.category,
    required this.paymentMethod,
    this.receiptUrl,
  });

  final amountField = GlobalKey<FormFieldState<String>>();
  final amountFocus = FocusNode();
  final noteField = GlobalKey();
  final noteFocus = FocusNode();
  String amount;
  String note;
  DateTime date;
  TransactionType type;
  String category;
  String paymentMethod;
  String? receiptUrl;

  double? get parsedAmount {
    final value = double.tryParse(amount.trim().replaceAll(',', ''));
    return value != null && value.isFinite && value > 0 ? value : null;
  }

  void dispose() {
    amountFocus.dispose();
    noteFocus.dispose();
  }
}
