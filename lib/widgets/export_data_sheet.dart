import 'package:expense_tracker/widgets/walkthrough.dart';
import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/expense_provider.dart';
import '../services/data_export_service.dart';
import '../core/theme/app_colors.dart';

class ExportDataSheet extends StatefulWidget {
  const ExportDataSheet({super.key});

  @override
  State<ExportDataSheet> createState() => _ExportDataSheetState();
}

class _ExportDataSheetState extends State<ExportDataSheet>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isExporting = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _exportCsv() async {
    final provider = Provider.of<ExpenseProvider>(context, listen: false);
    if (provider.expenses.isEmpty) {
      _showEmptyNotice();
      return;
    }

    setState(() => _isExporting = true);
    try {
      await DataExportService.instance.exportCsvFile(
        await provider.expensesForExport(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('CSV Export ready! File downloaded / shared.'),
            backgroundColor: AppColors.primary,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Export error: $e'),
            backgroundColor: AppPalette.adapt(
              context,
              const Color(0xFFA63832),
              AppColorRole.danger,
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _exportJson() async {
    final provider = Provider.of<ExpenseProvider>(context, listen: false);
    if (provider.expenses.isEmpty) {
      _showEmptyNotice();
      return;
    }

    setState(() => _isExporting = true);
    try {
      await DataExportService.instance.exportJsonFile(
        await provider.expensesForExport(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('JSON Backup ready! File downloaded / shared.'),
            backgroundColor: AppColors.primary,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Export error: $e'),
            backgroundColor: AppPalette.adapt(
              context,
              const Color(0xFFA63832),
              AppColorRole.danger,
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _copyCsv() async {
    final provider = Provider.of<ExpenseProvider>(context, listen: false);
    if (provider.expenses.isEmpty) {
      _showEmptyNotice();
      return;
    }
    final csv = DataExportService.instance.generateCsv(
      await provider.expensesForExport(),
    );
    await DataExportService.instance.copyToClipboard(csv);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'CSV data copied to clipboard! You can paste it directly into Excel or Google Sheets.',
          ),
          backgroundColor: AppColors.primary,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _copyJson() async {
    final provider = Provider.of<ExpenseProvider>(context, listen: false);
    if (provider.expenses.isEmpty) {
      _showEmptyNotice();
      return;
    }
    final json = DataExportService.instance.generateJson(provider.expenses);
    await DataExportService.instance.copyToClipboard(json);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('JSON raw backup copied to clipboard!'),
          backgroundColor: AppColors.primary,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _showEmptyNotice() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('No expense records in ledger to export.'),
        backgroundColor: AppPalette.adapt(
          context,
          Color(0xFF6D7A72),
          AppColorRole.muted,
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<ExpenseProvider>(context);
    final count = provider.expenses.length;
    final total = provider.totalExpenses;

    return Container(
      height: MediaQuery.of(context).size.height * 0.82,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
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
          const SizedBox(height: 16),

          // Title Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.file_download_outlined,
                      color: AppPalette.adapt(
                        context,
                        AppColors.primary,
                        AppColorRole.accent,
                      ),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Export Ledger Data',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          color: AppPalette.adapt(
                            context,
                            Color(0xFF212510),
                            AppColorRole.text,
                          ),
                        ),
                      ),
                      Text(
                        'Download spreadsheet CSV or raw JSON backup',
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
                ],
              ),
              IconButton(
                icon: Icon(
                  Icons.close,
                  color: AppPalette.adapt(
                    context,
                    Color(0xFF484D33),
                    AppColorRole.secondaryText,
                  ),
                ),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Overview Stats Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppPalette.adapt(
                context,
                const Color(0xFFF2F3FF),
                AppColorRole.subtle,
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Column(
                  children: [
                    Text(
                      'TOTAL ENTRIES',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF6D7A72),
                          AppColorRole.muted,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$count Records',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF212510),
                          AppColorRole.text,
                        ),
                      ),
                    ),
                  ],
                ),
                Container(width: 1, height: 30, color: const Color(0x1F000000)),
                Column(
                  children: [
                    Text(
                      'ACCUMULATED SUM',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF6D7A72),
                          AppColorRole.muted,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '₹${total.toStringAsFixed(2)}',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppPalette.adapt(
                          context,
                          AppColors.primary,
                          AppColorRole.accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          TabWalkthrough('export', controller: _tabController, tips: const [
            ('Spreadsheet export', 'Use CSV to open your ledger in a spreadsheet. Keep the downloaded file private.'),
            ('JSON backup', 'Export a structured copy of your records. Store it securely because it contains financial details.'),
          ], child: TabBar(
            controller: _tabController,
            labelColor: AppColors.primary,
            unselectedLabelColor: AppPalette.adapt(
              context,
              const Color(0xFF6D7A72),
              AppColorRole.muted,
            ),
            indicatorColor: AppColors.primary,
            tabs: const [
              Tab(text: 'Excel / CSV (.csv)'),
              Tab(text: 'Full JSON Backup (.json)'),
            ],
          )),
          const SizedBox(height: 16),

          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                // CSV Tab
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Comma Separated Values (CSV)',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF212510),
                          AppColorRole.text,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Standard format compatible with Microsoft Excel, Google Sheets, Apple Numbers, and Notion tables.',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF484D33),
                          AppColorRole.secondaryText,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: _isExporting ? null : _exportCsv,
                        icon: const Icon(
                          Icons.download,
                          color: Colors.white,
                          size: 18,
                        ),
                        label: const Text(
                          'Download / Share CSV File',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: Colors.white,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: OutlinedButton.icon(
                        onPressed: _copyCsv,
                        icon: Icon(
                          Icons.copy,
                          size: 16,
                          color: AppPalette.adapt(
                            context,
                            AppColors.primary,
                            AppColorRole.accent,
                          ),
                        ),
                        label: Text(
                          'Copy CSV Content to Clipboard',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                            color: AppPalette.adapt(
                              context,
                              AppColors.primary,
                              AppColorRole.accent,
                            ),
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.primary),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                // JSON Tab
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Structured JSON Backup',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF212510),
                          AppColorRole.text,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Full raw JSON backup including dates, categories, accounts, and transaction notes for complete data portability.',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppPalette.adapt(
                          context,
                          Color(0xFF484D33),
                          AppColorRole.secondaryText,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: _isExporting ? null : _exportJson,
                        icon: const Icon(
                          Icons.download,
                          color: Colors.white,
                          size: 18,
                        ),
                        label: const Text(
                          'Download / Share JSON File',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: Colors.white,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppPalette.adapt(
                            context,
                            const Color(0xFF212510),
                            AppColorRole.text,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: OutlinedButton.icon(
                        onPressed: _copyJson,
                        icon: Icon(
                          Icons.copy,
                          size: 16,
                          color: AppPalette.adapt(
                            context,
                            Color(0xFF212510),
                            AppColorRole.text,
                          ),
                        ),
                        label: Text(
                          'Copy JSON Content to Clipboard',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                            color: AppPalette.adapt(
                              context,
                              Color(0xFF212510),
                              AppColorRole.text,
                            ),
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(
                            color: AppPalette.adapt(
                              context,
                              Color(0xFF212510),
                              AppColorRole.outline,
                            ),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
