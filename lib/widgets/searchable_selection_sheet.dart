import 'package:expense_tracker/core/theme/app_palette.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/expense_provider.dart';
import '../utils/category_icons.dart';
import '../core/theme/app_colors.dart';

class SearchableSelectionSheet extends StatefulWidget {
  final String title;
  final List<String> items;
  final String? selectedItem;
  final bool isCategory;
  final bool isIncomeCategory;
  final Function? onAddNew;
  final bool compact;

  const SearchableSelectionSheet({
    super.key,
    required this.title,
    required this.items,
    this.selectedItem,
    required this.isCategory,
    this.isIncomeCategory = false,
    this.onAddNew,
    this.compact = false,
  });

  static Future<String?> show(
    BuildContext context, {
    required String title,
    required List<String> items,
    String? selectedItem,
    required bool isCategory,
    bool isIncomeCategory = false,
    Function? onAddNew,
    bool compact = false,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => SearchableSelectionSheet(
            title: title,
            items: items,
            selectedItem: selectedItem,
            isCategory: isCategory,
            isIncomeCategory: isIncomeCategory,
            onAddNew: onAddNew,
            compact: compact,
          ),
    );
  }

  @override
  State<SearchableSelectionSheet> createState() =>
      _SearchableSelectionSheetState();
}

class _SearchableSelectionSheetState extends State<SearchableSelectionSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  void _triggerAddNew() {
    Navigator.pop(context);
    if (widget.onAddNew != null) {
      final q = _query.trim().isNotEmpty ? _query.trim() : null;
      if (widget.onAddNew is void Function(String?)) {
        (widget.onAddNew as void Function(String?))(q);
      } else if (widget.onAddNew is VoidCallback) {
        (widget.onAddNew as VoidCallback)();
      } else {
        try {
          (widget.onAddNew as dynamic)(q);
        } catch (_) {
          (widget.onAddNew as dynamic)();
        }
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ExpenseProvider>();

    final filteredItems =
        widget.items.where((item) {
          if (_query.isEmpty) return true;
          return item.toLowerCase().contains(_query.toLowerCase().trim());
        }).toList();

    final height = MediaQuery.sizeOf(context).height;
    return Container(
      height:
          widget.compact
              ? math.min(height, math.max(280.0, height * .54))
              : height * .75,
      decoration: BoxDecoration(
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 12),
          // Drag handle
          Container(
            width: 44,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.black12,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 14),

          // Header Row
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    widget.title,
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
                ),
                const SizedBox(width: 8),
                if (widget.onAddNew != null)
                  TextButton.icon(
                    onPressed: _triggerAddNew,
                    icon: Icon(
                      Icons.add,
                      size: 16,
                      color: AppPalette.adapt(
                        context,
                        AppColors.primary,
                        AppColorRole.accent,
                      ),
                    ),
                    label: Text(
                      'Add New',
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
                  )
                else
                  IconButton(
                    icon: Icon(
                      Icons.close,
                      size: 20,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF6D7A72),
                        AppColorRole.muted,
                      ),
                    ),
                    onPressed: () => Navigator.pop(context),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Search Field
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: TextField(
              controller: _searchController,
              autofocus: false,
              onChanged: (val) => setState(() => _query = val),
              decoration: InputDecoration(
                hintText:
                    widget.isCategory
                        ? 'Search category...'
                        : 'Search payment method...',
                hintStyle: TextStyle(
                  fontSize: 14,
                  color: AppPalette.adapt(
                    context,
                    Color(0xFF6D7A72),
                    AppColorRole.muted,
                  ),
                ),
                prefixIcon: Icon(
                  Icons.search,
                  size: 20,
                  color: AppPalette.adapt(
                    context,
                    AppColors.primary,
                    AppColorRole.accent,
                  ),
                ),
                suffixIcon:
                    _query.isNotEmpty
                        ? IconButton(
                          icon: Icon(
                            Icons.clear,
                            size: 18,
                            color: AppPalette.adapt(
                              context,
                              Color(0xFF6D7A72),
                              AppColorRole.muted,
                            ),
                          ),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                        )
                        : null,
                filled: true,
                fillColor: AppPalette.adapt(
                  context,
                  const Color(0xFFF8FAFC),
                  AppColorRole.subtle,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(
                    color: AppPalette.adapt(
                      context,
                      Color(0xFFE2E8F0),
                      AppColorRole.border,
                    ),
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(
                    color: AppPalette.adapt(
                      context,
                      Color(0xFFE2E8F0),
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
          ),
          const SizedBox(height: 12),

          // Item Count & Sort Indicator
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${filteredItems.length} available',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppPalette.adapt(
                      context,
                      Color(0xFF6D7A72),
                      AppColorRole.muted,
                    ),
                  ),
                ),
                Row(
                  children: [
                    Icon(
                      Icons.sort,
                      size: 13,
                      color: AppPalette.adapt(
                        context,
                        Color(0xFF6D7A72),
                        AppColorRole.muted,
                      ),
                    ),
                    SizedBox(width: 4),
                    Text(
                      'Most used first',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF6D7A72),
                          AppColorRole.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 16),

          // List of Searchable Items
          Expanded(
            child:
                filteredItems.isEmpty
                    ? Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              widget.isCategory
                                  ? Icons.category_outlined
                                  : Icons.payment_outlined,
                              size: 40,
                              color: AppPalette.adapt(
                                context,
                                const Color(0xFFC9C3AB),
                                AppColorRole.outline,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'No matches found for "$_query"',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppPalette.adapt(
                                  context,
                                  Color(0xFF212510),
                                  AppColorRole.text,
                                ),
                              ),
                            ),
                            if (widget.onAddNew != null) ...[
                              const SizedBox(height: 16),
                              ElevatedButton.icon(
                                onPressed: _triggerAddNew,
                                icon: const Icon(
                                  Icons.add,
                                  size: 16,
                                  color: Colors.white,
                                ),
                                label: Text(
                                  'Create "$_query"',
                                  style: const TextStyle(color: Colors.white),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    )
                    : ListView.separated(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      itemCount: filteredItems.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (context, index) {
                        final item = filteredItems[index];
                        final isSelected =
                            widget.selectedItem?.toLowerCase().trim() ==
                            item.toLowerCase().trim();
                        final usageCount =
                            widget.isCategory
                                ? (widget.isIncomeCategory
                                    ? provider.getIncomeCategoryUsageCount(item)
                                    : provider.getCategoryUsageCount(item))
                                : provider.getPaymentMethodUsageCount(item);
                        final icon =
                            widget.isCategory
                                ? CategoryIcons.get(item)
                                : CategoryIcons.getPaymentMethodIcon(item);

                        return InkWell(
                          onTap: () => Navigator.pop(context, item),
                          borderRadius: BorderRadius.circular(16),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  isSelected
                                      ? AppPalette.adapt(
                                        context,
                                        const Color(0xFFEDF1D9),
                                        AppColorRole.subtle,
                                      )
                                      : AppPalette.adapt(
                                        context,
                                        const Color(0xFFF9FAFC),
                                        AppColorRole.subtle,
                                      ),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color:
                                    isSelected
                                        ? AppColors.primary
                                        : AppPalette.adapt(
                                          context,
                                          const Color(0xFFE2E8F0),
                                          AppColorRole.subtle,
                                        ),
                                width: 1.2,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color:
                                        isSelected
                                            ? AppColors.primary
                                            : AppColors.primary.withValues(
                                              alpha: 0.12,
                                            ),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    icon,
                                    size: 20,
                                    color:
                                        isSelected
                                            ? Colors.white
                                            : AppPalette.adapt(
                                              context,
                                              AppColors.primary,
                                              AppColorRole.accent,
                                            ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight:
                                              isSelected
                                                  ? FontWeight.w700
                                                  : FontWeight.w600,
                                          color: AppPalette.adapt(
                                            context,
                                            const Color(0xFF212510),
                                            AppColorRole.text,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        usageCount > 0
                                            ? '$usageCount transactions logged'
                                            : 'Not used yet',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color:
                                              usageCount > 0
                                                  ? AppPalette.adapt(
                                                    context,
                                                    const Color(0xFF516433),
                                                    AppColorRole.accent,
                                                  )
                                                  : AppPalette.adapt(
                                                    context,
                                                    const Color(0xFF6D7A72),
                                                    AppColorRole.muted,
                                                  ),
                                          fontWeight:
                                              usageCount > 0
                                                  ? FontWeight.w600
                                                  : FontWeight.normal,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (isSelected)
                                  Icon(
                                    Icons.check_circle,
                                    color: AppPalette.adapt(
                                      context,
                                      AppColors.primary,
                                      AppColorRole.accent,
                                    ),
                                    size: 22,
                                  )
                                else if (usageCount > 0)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppPalette.adapt(
                                        context,
                                        const Color(0xFFEAEDFF),
                                        AppColorRole.subtle,
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '${usageCount}x',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF3323CC),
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
        ],
      ),
    );
  }
}
