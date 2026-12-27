import 'package:expense_tracker/widgets/walkthrough.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_palette.dart';

class PaymentHistoryScreen extends StatefulWidget {
  const PaymentHistoryScreen({super.key});

  @override
  State<PaymentHistoryScreen> createState() => _PaymentHistoryScreenState();
}

class _PaymentHistoryScreenState extends State<PaymentHistoryScreen> {
  final _currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
  late final _client = Supabase.instance.client;
  late Future<void> _loading = _load();
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _subscriptions = [];
  bool _busy = false;

  Future<void> _load() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw StateError('Sign in to view your payment history.');
    final results = await Future.wait<dynamic>([
      _client
          .from('billing_orders')
          .select('amount_paise,status,term,plan_kind,access_from,access_until,provider')
          .eq('user_id', uid)
          .order('created_at', ascending: false)
          .limit(30),
      _client
          .from('billing_subscriptions')
          .select('id,plan_kind,term,status')
          .eq('user_id', uid)
          .order('created_at', ascending: false)
          .limit(20),
    ]);
    _orders = List<Map<String, dynamic>>.from(results[0] as List);
    _subscriptions = List<Map<String, dynamic>>.from(results[1] as List);
  }

  Future<void> _refresh() async {
    setState(() => _loading = _load());
    await _loading;
  }

  Future<void> _checkStatus(String subscriptionId) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _client.functions.invoke(
        'console-billing',
        body: {'action': 'check', 'subscription': subscriptionId},
      );
      await _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not check subscription status right now.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _formatDate(dynamic raw) {
    final dt = DateTime.tryParse(raw?.toString() ?? '');
    if (dt == null) return null;
    return MaterialLocalizations.of(context).formatMediumDate(dt.toLocal());
  }

  String _formatAmount(int paise) {
    final rupees = paise / 100;
    return _currency.format(rupees);
  }

  @override
  Widget build(BuildContext context) {
    return Walkthrough('payments', child: Scaffold(
      appBar: AppBar(title: TourTip(1, 'Membership payments', 'Find your subscription renewals and membership invoices here.', child: const Text('Payment History'))),
      body: FutureBuilder<void>(
        future: _loading,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: TextButton(
                onPressed: _refresh,
                child: const Text('Could not load payment history. Retry'),
              ),
            );
          }
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (_orders.isEmpty && _subscriptions.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.receipt_long_outlined,
                      size: 44,
                      color: AppPalette.of(context).textSecondary,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'No payments yet',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Your membership invoices and renewals will appear here.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppPalette.of(context).textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: _refresh,
            color: AppColors.primary,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (_subscriptions.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 8),
                        child: Text(
                          'Subscriptions',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Card(
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 18),
                        child: Column(
                          children: [
                            for (var i = 0; i < _subscriptions.length; i++) ...[
                              if (i > 0) const Divider(height: 1),
                              ListTile(
                                leading: const Icon(Icons.autorenew_rounded),
                                title: Text(
                                  '${_subscriptions[i]['plan_kind'] == 'family' ? 'Family' : 'Personal'} ${_subscriptions[i]['term']}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  '${_subscriptions[i]['status']}',
                                ),
                                trailing: TextButton(
                                  onPressed:
                                      _busy
                                          ? null
                                          : () => _checkStatus(
                                            _subscriptions[i]['id'] as String,
                                          ),
                                  child: const Text('Check status'),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    if (_orders.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 8),
                        child: Text(
                          'Orders & Renewals',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Card(
                        elevation: 0,
                        margin: EdgeInsets.zero,
                        child: Column(
                          children: [
                            for (var i = 0; i < _orders.length; i++) ...[
                              if (i > 0) const Divider(height: 1),
                              Builder(
                                builder: (context) {
                                  final order = _orders[i];
                                  final isPaid = order['status'] == 'paid';
                                  final starts = _formatDate(
                                    order['access_from'],
                                  );
                                  final ends = _formatDate(
                                    order['access_until'],
                                  );
                                  return ListTile(
                                    leading: Icon(
                                      isPaid
                                          ? Icons.check_circle_outline_rounded
                                          : Icons.schedule_rounded,
                                      color:
                                          isPaid
                                              ? AppColors.primary
                                              : AppPalette.of(
                                                context,
                                              ).textSecondary,
                                    ),
                                    title: Text(
                                      '${order['plan_kind'] == 'family' ? 'Family' : 'Personal'} ${order['term']}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    subtitle: Text(
                                      [
                                        isPaid
                                            ? 'Paid'
                                            : 'Awaiting confirmation',
                                        if (starts != null) 'Starts $starts',
                                        if (ends != null) 'Ends $ends',
                                      ].join(' · '),
                                    ),
                                    trailing: Text(
                                      _formatAmount(
                                        (order['amount_paise'] as num).toInt(),
                                      ),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ));
  }
}
