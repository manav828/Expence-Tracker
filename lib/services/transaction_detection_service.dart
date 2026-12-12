import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/expense.dart';
import '../providers/expense_provider.dart';
import '../providers/family_app_scope.dart';
import '../widgets/add_expense_sheet.dart';
import 'database_service.dart';
import 'family_finance.dart';

class TransactionDetectionService {
  static const MethodChannel _channel = MethodChannel(
    'com.manav.expense/transaction_detection',
  );
  static bool _isListening = false;
  static GlobalKey<NavigatorState>? _navigatorKey;
  static bool _openingSmsEdit = false;

  /// Initialize listener for native background SMS detection broadcasts when app is alive
  static void initialize(GlobalKey<NavigatorState> navigatorKey) {
    _navigatorKey = navigatorKey;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    unawaited(_openSmsEdit());
    if (_isListening) return;
    _isListening = true;

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onSmsEdit') {
        unawaited(_openSmsEdit());
        return;
      }
      if (call.method == 'onTransactionDetected') {
        if (FamilyFinance.instance.requiresCloud) {
          unawaited(DatabaseService.instance.runScheduledBackupIfDue());
        }
        final data = Map<String, dynamic>.from(call.arguments as Map);
        final amount = (data['amount'] as num?)?.toDouble() ?? 0.0;
        final category = data['category'] as String?;
        final paymentMethod = data['paymentMethod'] as String?;
        final comment = data['comment'] as String?;
        final isExpense =
            data['isExpense'] as bool? ??
            (data['type'] == 'income' ? false : true);
        final type =
            (data['type'] == 'income' || isExpense == false)
                ? TransactionType.income
                : TransactionType.expense;

        final context = _navigatorKey?.currentContext;
        if (amount > 0 && context != null) {
          showDetectedTransactionPopup(
            context,
            amount: amount,
            category: category,
            paymentMethod: paymentMethod,
            comment: comment,
            type: type,
          );
        }
      }
    });
  }

  static Future<void> _openSmsEdit() async {
    final context = _navigatorKey?.currentContext;
    if (_openingSmsEdit || context == null || !context.mounted) return;
    _openingSmsEdit = true;
    var opened = false;
    try {
      final edit = await _channel.invokeMapMethod<String, int>('takeSmsEdit');
      if (edit == null) return;
      final entries = await DatabaseService.instance.getLocalExpenses();
      final expense =
          entries
              .where(
                (item) =>
                    item.id == edit['id'] && item.expenseDate == edit['date'],
              )
              .firstOrNull;
      if (expense == null || !context.mounted) return;
      await FamilyFinance.instance.discover();
      if (!context.mounted) return;
      final provider =
          context.read<FamilyAppScope?>()?.personalExpenses ??
          context.read<ExpenseProvider>();
      opened = true;
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder:
              (_) => ChangeNotifierProvider<ExpenseProvider>.value(
                value: provider,
                child: AddExpenseSheet(expenseToEdit: expense),
              ),
        ),
      );
    } on MissingPluginException {
      // Older Android builds do not expose the notification edit channel.
    } on PlatformException catch (error) {
      debugPrint('Could not open SMS transaction editor: ${error.code}');
    } finally {
      _openingSmsEdit = false;
      if (opened) unawaited(_openSmsEdit());
    }
  }

  /// Opens the interactive popup with pre-filled amount and details.
  /// If the user confirms/saves, it saves with the chosen category.
  /// If the user cancels or dismisses, the transaction is discarded and not recorded.
  static void showDetectedTransactionPopup(
    BuildContext context, {
    required double amount,
    String? category,
    String? paymentMethod,
    String? comment,
    TransactionType? type,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => AddExpenseSheet(
            initialAmount: amount,
            initialCategory: category,
            initialPaymentMethod: paymentMethod,
            initialComment: comment,
            isAutoDetected: true,
            autoSaveOnDismiss: false,
            initialType: type,
          ),
    );
  }
}
