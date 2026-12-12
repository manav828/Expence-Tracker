import 'package:expense_tracker/core/theme/app_palette.dart';
import '../providers/family_app_scope.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_colors.dart';
import '../utils/category_icons.dart';
import '../models/budget.dart';
import '../providers/budget_provider.dart';
import '../providers/expense_provider.dart';

class SetBudgetSheet extends StatefulWidget {
  final Budget? budgetToEdit;
  final String? initialCategory;
  final double? initialAmount;

  const SetBudgetSheet({
    super.key,
    this.budgetToEdit,
    this.initialCategory,
    this.initialAmount,
  });

  @override
  State<SetBudgetSheet> createState() => _SetBudgetSheetState();
}

class _SetBudgetSheetState extends State<SetBudgetSheet> {
  final TextEditingController _amountController = TextEditingController();
  String? _selectedCategory;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    if (widget.budgetToEdit != null) {
      _selectedCategory = widget.budgetToEdit!.category;
      _amountController.text = widget.budgetToEdit!.monthlyLimit
          .toStringAsFixed(0);
    } else if (widget.initialCategory != null) {
      _selectedCategory = widget.initialCategory;
      if (widget.initialAmount != null) {
        _amountController.text = widget.initialAmount!.toStringAsFixed(0);
      }
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  void _addQuickAmount(double delta) {
    final current = double.tryParse(_amountController.text.trim()) ?? 0.0;
    final updated = current + delta;
    _amountController.text = updated.toStringAsFixed(0);
    setState(() {});
  }

  Future<void> _saveBudget() async {
    if (_selectedCategory == null || _selectedCategory!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a category'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final limit = double.tryParse(_amountController.text.trim());
    if (limit == null || limit <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a valid monthly limit'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      await context.read<BudgetProvider>().setBudget(_selectedCategory!, limit);
      if (mounted) {
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Monthly budget of ₹${limit.toStringAsFixed(0)} saved for $_selectedCategory',
            ),
            backgroundColor: AppColors.primary,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving budget: $e'),
            backgroundColor: AppPalette.adapt(
              context,
              const Color(0xFFA63832),
              AppColorRole.danger,
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _deleteBudget() async {
    final confirmed = await showDialog<bool>(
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
            title: Text(
              'Remove Limit',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: AppPalette.adapt(
                  context,
                  Color(0xFF212510),
                  AppColorRole.text,
                ),
              ),
            ),
            content: Text('Remove monthly budget for $_selectedCategory?'),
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
                  'Remove',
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
          ),
    );

    if (confirmed == true && mounted) {
      if (widget.budgetToEdit?.id != null) {
        await context.read<BudgetProvider>().deleteBudget(
          widget.budgetToEdit!.id!,
        );
      } else if (_selectedCategory != null) {
        await context.read<BudgetProvider>().deleteBudgetByCategory(
          _selectedCategory!,
        );
      }
      if (mounted) {
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Budget limit removed'),
            backgroundColor: AppColors.primary,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final budgetProvider = context.watch<BudgetProvider>();
    final categories =
        budgetProvider is FamilyBudgets
            ? budgetProvider.targets.keys.toList()
            : context.watch<ExpenseProvider>().categories;
    final isEditing = widget.budgetToEdit != null;

    if (_selectedCategory == null && categories.isNotEmpty) {
      _selectedCategory = categories.first;
    }

    return Container(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      decoration: BoxDecoration(
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        boxShadow: [
          BoxShadow(
            color: Color(0x1F131B2E),
            blurRadius: 32,
            offset: Offset(0, -8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag Handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppPalette.adapt(
                  context,
                  const Color(0xFFC9C3AB),
                  AppColorRole.outline,
                ).withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Sheet Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isEditing ? 'Edit Budget' : 'Add Budget',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF212510),
                        AppColorRole.text,
                      ),
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Monthly category spending limit',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF6D7A72),
                        AppColorRole.muted,
                      ),
                    ),
                  ),
                ],
              ),
              InkWell(
                onTap: () => Navigator.of(context).pop(),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: AppPalette.adapt(
                      context,
                      Color(0xFFF2F3FF),
                      AppColorRole.subtle,
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.close,
                    size: 18,
                    color: AppPalette.adapt(
                      context,
                      Color(0xFF6D7A72),
                      AppColorRole.muted,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Category Selector Label
          Text(
            'CATEGORY',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
              color: AppPalette.adapt(
                context,
                Color(0xFF6D7A72),
                AppColorRole.muted,
              ),
            ),
          ),
          const SizedBox(height: 8),

          // Horizontal Category Pills
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final cat = categories[index];
                final isSelected = _selectedCategory == cat;
                final catIcon = CategoryIcons.get(cat);

                return InkWell(
                  onTap: () {
                    setState(() {
                      _selectedCategory = cat;
                      final existing = context
                          .read<BudgetProvider>()
                          .getBudgetForCategory(cat);
                      if (existing != null) {
                        _amountController.text = existing.monthlyLimit
                            .toStringAsFixed(0);
                      }
                    });
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color:
                          isSelected
                              ? AppPalette.adapt(
                                context,
                                AppColors.primaryLight,
                                AppColorRole.accentFill,
                              )
                              : AppPalette.adapt(
                                context,
                                AppColors.surfaceSubtle,
                                AppColorRole.subtle,
                              ),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color:
                            isSelected
                                ? AppPalette.adapt(
                                  context,
                                  AppColors.primaryBorder,
                                  AppColorRole.accentBorder,
                                )
                                : Colors.transparent,
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          catIcon,
                          size: 15,
                          color:
                              isSelected
                                  ? AppPalette.adapt(
                                    context,
                                    AppColors.primaryDark,
                                    AppColorRole.accent,
                                  )
                                  : AppPalette.adapt(
                                    context,
                                    AppColors.textPrimary,
                                    AppColorRole.text,
                                  ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          cat,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight:
                                isSelected ? FontWeight.w700 : FontWeight.w600,
                            color:
                                isSelected
                                    ? AppPalette.adapt(
                                      context,
                                      AppColors.primaryDark,
                                      AppColorRole.accent,
                                    )
                                    : AppPalette.adapt(
                                      context,
                                      AppColors.textPrimary,
                                      AppColorRole.text,
                                    ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 18),

          // Amount Input Header with Clear Action
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'MONTHLY LIMIT',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                  color: AppPalette.adapt(
                    context,
                    Color(0xFF6D7A72),
                    AppColorRole.muted,
                  ),
                ),
              ),
              InkWell(
                onTap: () {
                  _amountController.clear();
                  setState(() {});
                },
                child: Text(
                  'Clear',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppPalette.adapt(
                      context,
                      Color(0xFFA63832),
                      AppColorRole.danger,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Amount Input Container
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: AppPalette.adapt(
                context,
                const Color(0xFFF2F3FF),
                AppColorRole.subtle,
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppPalette.adapt(
                  context,
                  const Color(0xFFC9C3AB),
                  AppColorRole.outline,
                ).withValues(alpha: 0.2),
              ),
            ),
            child: Row(
              children: [
                Text(
                  '₹',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    color: AppPalette.adapt(
                      context,
                      Color(0xFF212510),
                      AppColorRole.text,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _amountController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF212510),
                        AppColorRole.text,
                      ),
                    ),
                    decoration: const InputDecoration(
                      hintText: '0',
                      hintStyle: TextStyle(
                        fontSize: 26,
                        color: Color(0xFF8C9BA2),
                        fontWeight: FontWeight.w700,
                      ),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Quick Increment Buttons
          Row(
            children: [
              _buildQuickIncrementChip('+₹1k', 1000),
              const SizedBox(width: 8),
              _buildQuickIncrementChip('+₹2.5k', 2500),
              const SizedBox(width: 8),
              _buildQuickIncrementChip('+₹5k', 5000),
              const SizedBox(width: 8),
              _buildQuickIncrementChip('+₹10k', 10000),
            ],
          ),
          const SizedBox(height: 20),

          // Save Envelope Budget CTA
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: _isSaving ? null : _saveBudget,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
                elevation: 3,
                shadowColor: AppColors.primary.withValues(alpha: 0.25),
              ),
              child:
                  _isSaving
                      ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                      : const Text(
                        'Save Budget',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
            ),
          ),

          // Delete Limit CTA (if editing)
          if (isEditing) ...[
            const SizedBox(height: 8),
            Center(
              child: TextButton.icon(
                onPressed: _deleteBudget,
                icon: Icon(
                  Icons.delete_outline,
                  size: 18,
                  color: AppPalette.adapt(
                    context,
                    Color(0xFFA63832),
                    AppColorRole.danger,
                  ),
                ),
                label: Text(
                  'Remove Limit',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppPalette.adapt(
                      context,
                      Color(0xFFA63832),
                      AppColorRole.danger,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildQuickIncrementChip(String label, double amount) {
    return Expanded(
      child: InkWell(
        onTap: () => _addQuickAmount(amount),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: AppPalette.adapt(
              context,
              AppColors.primaryLight,
              AppColorRole.accentFill,
            ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AppPalette.adapt(
                context,
                AppColors.primaryBorder,
                AppColorRole.accentBorder,
              ).withValues(alpha: 0.5),
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppPalette.adapt(
                  context,
                  AppColors.primaryDark,
                  AppColorRole.accent,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
