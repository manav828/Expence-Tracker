import '../widgets/common/reading_layout.dart';
import 'package:expense_tracker/widgets/walkthrough.dart';
import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:flutter/material.dart';
import '../widgets/common/responsive_layout.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../models/expense.dart';
import '../providers/expense_provider.dart';
import '../utils/category_icons.dart';
import '../widgets/add_expense_sheet.dart';
import '../widgets/receipt_attachment_sheet.dart';
import 'search_screen.dart';
import '../core/theme/app_colors.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  TransactionType? _typeFilter;

  void _openEditSheet(BuildContext context, Expense expense) {
    AddExpenseSheet.showToEdit(context, expense);
  }

  @override
  Widget build(BuildContext context) {
    return Walkthrough('history', child: Scaffold(
      backgroundColor: AppPalette.adapt(
        context,
        const Color(0xFFFAF3EB),
        AppColorRole.background,
      ),
      body: ResponsiveCenter(
        maxWidth: 980,
        padding: EdgeInsets.zero,
        child: Consumer<ExpenseProvider>(
          builder: (context, provider, child) {
            if (provider.isLoading) {
              return const Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              );
            }

            if (provider.expenses.isEmpty) {
              return TourTip(1, 'Your transaction history', 'Expenses and income appear here as you record them.', child: _buildEmptyState());
            }

            final filteredExpenses =
                _typeFilter == null
                    ? provider.expenses
                    : provider.expenses
                        .where((e) => e.type == _typeFilter)
                        .toList();

            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
              itemCount: filteredExpenses.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  final expenseCount =
                      provider.expenses.where((e) => e.isExpense).length;
                  final incomeCount =
                      provider.expenses.where((e) => e.isIncome).length;

                  return TourTip(1, 'Review past entries', 'Check your totals and filter the ledger by expenses or income.', child: Padding(
                    padding: const EdgeInsets.only(
                      bottom: 14,
                      left: 4,
                      right: 4,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FlowHeader(

                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Transaction History',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    color: AppPalette.adapt(
                                      context,
                                      Color(0xFF212510),
                                      AppColorRole.text,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Tap any record to edit details or change date',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppPalette.adapt(
                                      context,
                                      const Color(0xFF6D7A72),
                                      AppColorRole.muted,
                                    ).withValues(alpha: 0.9),
                                  ),
                                ),
                              ],
                            ),
                            Row(mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  onPressed: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => const SearchScreen(),
                                      ),
                                    );
                                  },
                                  icon: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary.withValues(
                                        alpha: 0.1,
                                      ),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      Icons.search,
                                      size: 18,
                                      color: AppPalette.adapt(
                                        context,
                                        AppColors.primary,
                                        AppColorRole.accent,
                                      ),
                                    ),
                                  ),
                                  tooltip: 'Search & Filter',
                                ),
                                const SizedBox(width: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.primary.withValues(
                                      alpha: 0.1,
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    '${provider.expenses.length} Total',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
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
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Filter chips: All, Expenses, Income
                        Wrap(runSpacing: 8,
                          children: [
                            _buildFilterChip(
                              'All (${provider.expenses.length})',
                              null,
                            ),
                            const SizedBox(width: 8),
                            _buildFilterChip(
                              'Expenses ($expenseCount)',
                              TransactionType.expense,
                            ),
                            const SizedBox(width: 8),
                            _buildFilterChip(
                              'Income ($incomeCount)',
                              TransactionType.income,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ));
                }

                final expense = filteredExpenses[index - 1];
                final dateStr = DateFormat(
                  'EEE, d MMM yyyy • hh:mm a',
                ).format(expense.dateTime);
                final isInc = expense.isIncome;

                return Dismissible(
                  key: Key(expense.id.toString()),
                  background: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      color: AppPalette.adapt(
                        context,
                        const Color(0xFFA63832),
                        AppColorRole.danger,
                      ),
                    ),
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          'Delete',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(width: 8),
                        Icon(
                          Icons.delete_outline,
                          color: Colors.white,
                          size: 24,
                        ),
                      ],
                    ),
                  ),
                  direction: DismissDirection.endToStart,
                  confirmDismiss: (direction) async {
                    return await showDialog(
                      context: context,
                      builder: (BuildContext ctx) {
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
                            isInc ? 'Delete Income' : 'Delete Expense',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: AppPalette.adapt(
                                context,
                                Color(0xFF212510),
                                AppColorRole.text,
                              ),
                            ),
                          ),
                          content: const Text(
                            'Are you sure you want to delete this recorded transaction?',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop(false),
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
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop(true),
                              child: Text(
                                'Delete',
                                style: TextStyle(
                                  color: AppPalette.adapt(
                                    context,
                                    Color(0xFFA63832),
                                    AppColorRole.danger,
                                  ),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    );
                  },
                  onDismissed: (direction) {
                    provider.deleteExpense(expense.id!);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: const Text('Transaction removed from ledger'),
                        backgroundColor: AppColors.primary,
                        behavior: SnackBarBehavior.floating,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    );
                  },
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: AppPalette.adapt(
                        context,
                        Colors.white,
                        AppColorRole.surface,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: const Color(0x0A000000),
                        width: 1,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x06000000),
                          blurRadius: 6,
                          offset: Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => _openEditSheet(context, expense),
                        borderRadius: BorderRadius.circular(16),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color:
                                      isInc
                                          ? AppColors.primary.withValues(
                                            alpha: 0.12,
                                          )
                                          : AppColors.primary.withValues(
                                            alpha: 0.08,
                                          ),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  CategoryIcons.get(expense.category),
                                  color: AppPalette.adapt(
                                    context,
                                    AppColors.primary,
                                    AppColorRole.accent,
                                  ),
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          expense.category,
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                            color: AppPalette.adapt(
                                              context,
                                              Color(0xFF212510),
                                              AppColorRole.text,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Icon(
                                          Icons.edit_outlined,
                                          size: 14,
                                          color: AppPalette.adapt(
                                            context,
                                            AppColors.primary,
                                            AppColorRole.accent,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      dateStr,
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: AppPalette.adapt(
                                          context,
                                          Color(0xFF6D7A72),
                                          AppColorRole.muted,
                                        ),
                                      ),
                                    ),
                                    if (expense.comment != null &&
                                        expense.comment!.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        expense.comment!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: AppPalette.adapt(
                                            context,
                                            Color(0xFF484D33),
                                            AppColorRole.secondaryText,
                                          ),
                                        ),
                                      ),
                                    ],
                                    if (expense.receiptUrl != null &&
                                        expense.receiptUrl!.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      GestureDetector(
                                        onTap:
                                            () => FullScreenReceiptViewer.show(
                                              context,
                                              imageUrl: expense.receiptUrl!,
                                              title:
                                                  '${expense.category} Receipt',
                                            ),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 2.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.primary.withValues(
                                              alpha: 0.1,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                            border: Border.all(
                                              color: AppColors.primary
                                                  .withValues(alpha: 0.25),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.receipt_long,
                                                size: 12,
                                                color: AppPalette.adapt(
                                                  context,
                                                  AppColors.primary,
                                                  AppColorRole.accent,
                                                ),
                                              ),
                                              SizedBox(width: 4),
                                              Text(
                                                'Bill Attached',
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: AppPalette.adapt(
                                                    context,
                                                    AppColors.primary,
                                                    AppColorRole.accent,
                                                  ),
                                                ),
                                              ),
                                              SizedBox(width: 2),
                                              Icon(
                                                Icons.zoom_in,
                                                size: 12,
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
                                    ],
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    isInc
                                        ? '+₹${expense.amount.toStringAsFixed(2)}'
                                        : '-₹${expense.amount.toStringAsFixed(2)}',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color:
                                          isInc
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
                                  ),
                                  const SizedBox(height: 3),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          isInc
                                              ? AppPalette.adapt(
                                                context,
                                                AppColors.primaryLight,
                                                AppColorRole.accentFill,
                                              )
                                              : AppPalette.adapt(
                                                context,
                                                const Color(0xFFF2F3FF),
                                                AppColorRole.subtle,
                                              ),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      expense.paymentMethod,
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w600,
                                        color:
                                            isInc
                                                ? AppPalette.adapt(
                                                  context,
                                                  AppColors.primaryDark,
                                                  AppColorRole.accent,
                                                )
                                                : AppPalette.adapt(
                                                  context,
                                                  const Color(0xFF484D33),
                                                  AppColorRole.secondaryText,
                                                ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    ));
  }

  Widget _buildFilterChip(String label, TransactionType? type) {
    final isSelected = _typeFilter == type;
    return GestureDetector(
      onTap: () {
        setState(() {
          _typeFilter = type;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color:
              isSelected
                  ? AppColors.primary
                  : AppPalette.adapt(
                    context,
                    Colors.white,
                    AppColorRole.surface,
                  ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? AppColors.primary : const Color(0x1F000000),
          ),
          boxShadow:
              isSelected
                  ? [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.2),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ]
                  : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color:
                isSelected
                    ? Colors.white
                    : AppPalette.adapt(
                      context,
                      const Color(0xFF484D33),
                      AppColorRole.secondaryText,
                    ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.history_toggle_off,
            size: 70,
            color: AppPalette.adapt(
              context,
              Color(0xFFC9C3AB),
              AppColorRole.muted,
            ),
          ),
          SizedBox(height: 16),
          Text(
            'No transactions recorded yet.',
            style: TextStyle(
              color: AppPalette.adapt(
                context,
                Color(0xFF484D33),
                AppColorRole.secondaryText,
              ),
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
