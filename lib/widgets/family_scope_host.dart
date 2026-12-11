import 'dart:async';
import '../services/transaction_detection_service.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/family_app_scope.dart';
import '../providers/expense_provider.dart';
import '../providers/budget_provider.dart';
import '../providers/reminder_provider.dart';
import '../providers/split_provider.dart';

class FamilyScopeHost extends StatefulWidget {
  const FamilyScopeHost({super.key, required this.child, this.scope});
  final Widget child;
  final FamilyAppScope? scope;
  @override
  State<FamilyScopeHost> createState() => _FamilyScopeHostState();
}

class _FamilyScopeHostState extends State<FamilyScopeHost> {
  late final scope = widget.scope ?? FamilyAppScope();
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  (bool, String?, String?)? _routeScope;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        TransactionDetectionService.initialize(_navigatorKey);
      }
    });
  }

  @override
  void dispose() {
    scope.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final personalExpenses = context.read<ExpenseProvider>();
    final personalBudgets = context.read<BudgetProvider>();
    final personalReminders = context.read<ReminderProvider>();
    final personalSplits = context.read<SplitProvider>();
    scope.personalExpenses = personalExpenses;
    return ListenableBuilder(
      listenable: scope,
      builder:
          (context, _) => MultiProvider(
            providers: [
              ChangeNotifierProvider<FamilyAppScope>.value(value: scope),
              ChangeNotifierProvider<ExpenseProvider>.value(
                value: scope.active ? scope.expenses : personalExpenses,
              ),
              ChangeNotifierProvider<BudgetProvider>.value(
                value: scope.active ? scope.budgets : personalBudgets,
              ),
              ChangeNotifierProvider<ReminderProvider>.value(
                value: scope.active ? scope.reminders : personalReminders,
              ),
              ChangeNotifierProvider<SplitProvider>.value(
                value: scope.active ? scope.split : personalSplits,
              ),
            ],
            child: Builder(
              builder: (context) {
                final next = (
                  scope.active,
                  scope.active ? scope.finance.selected : null,
                  scope.selectedMembers.join(','),
                );
                if (_routeScope != next) {
                  final hadScope = _routeScope != null;
                  _routeScope = next;
                  if (hadScope) {
                    // Keep the primary shell and its back history mounted while
                    // unwinding any sub-routes pushed under the prior scope.
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) {
                        _navigatorKey.currentState?.popUntil(
                          (route) => route.isFirst,
                        );
                      }
                    });
                  }
                }
                return NavigatorPopHandler(
                  onPopWithResult: (result) {
                    unawaited(_navigatorKey.currentState?.maybePop(result));
                  },
                  child: Navigator(
                    key: _navigatorKey,
                    onGenerateRoute:
                        (_) => MaterialPageRoute(builder: (_) => widget.child),
                  ),
                );
              },
            ),
          ),
    );
  }
}
