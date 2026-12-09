import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'family_invitations_screen.dart';
import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/membership_checkout_stub.dart'
    if (dart.library.js_interop) '../services/membership_checkout_web.dart';

class MembershipScreen extends StatefulWidget {
  const MembershipScreen({super.key});

  @override
  State<MembershipScreen> createState() => _MembershipScreenState();
}

class _MembershipScreenState extends State<MembershipScreen> {
  static const ink = Color(0xff092b22);
  static const mint = Color(0xffb8f5cc);
  final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
  late final client = Supabase.instance.client;
  late Future<void> loading = load();
  Map<String, dynamic> access = {};
  Map<String, dynamic> family = {};
  List<Map<String, dynamic>> prices = [];
  List<Map<String, dynamic>> subscriptions = [];
  List<Map<String, dynamic>> orders = [];
  int seats = 1;
  bool busy = false;
  bool hasFamilyAccess = false;
  bool ownsFamilyPlan = false;

  String money(int paise) =>
      paise % 100 == 0 ? '₹${paise ~/ 100}' : currency.format(paise / 100);

  Future<void> load() async {
    final uid = client.auth.currentUser?.id;
    if (uid == null) throw StateError('Sign in to view your membership.');
    final results = await Future.wait<dynamic>([
      client
          .rpc('membership_launch', params: {'action': 'start'})
          .then((value) => value),
      client
          .from('plus_prices')
          .select('term,amount_paise')
          .then((value) => value),
      client
          .from('billing_subscriptions')
          .select('id,plan_kind,term,status')
          .eq('user_id', uid)
          .order('created_at', ascending: false)
          .limit(20)
          .then((value) => value),
      client.rpc('membership_family').then((value) => value),
      client
          .rpc('family_finance', params: {'action': 'discover'})
          .then<dynamic>((value) => value)
          .catchError((_) => <dynamic>[]),
      client
          .from('billing_orders')
          .select('amount_paise,status,term,plan_kind')
          .eq('user_id', uid)
          .order('created_at', ascending: false)
          .limit(20)
          .then((value) => value),
    ]);
    access = Map<String, dynamic>.from(results[0] as Map);
    prices = List<Map<String, dynamic>>.from(results[1] as List);
    subscriptions = List<Map<String, dynamic>>.from(results[2] as List);
    family = Map<String, dynamic>.from(results[3] as Map);
    hasFamilyAccess = (results[4] as List).any(
      (item) => item is Map && item['readOnly'] != true,
    );
    orders = List<Map<String, dynamic>>.from(results[5] as List);
    try {
      ownsFamilyPlan = (await familyInviteAction('status'))['active'] == true;
    } catch (_) {
      ownsFamilyPlan = false;
    }
  }

  Future<void> refresh() async {
    setState(() => loading = load());
    await loading;
  }

  Future<Map<String, dynamic>> billing(
    String action, [
    Map<String, dynamic> fields = const {},
  ]) async {
    final response = await client.functions.invoke(
      'console-billing',
      body: {'action': action, ...fields},
    );
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) {
        final details = error is FunctionException ? error.details : null;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              details is Map && details['error'] is String
                  ? details['error'] as String
                  : 'Couldn’t complete that action. Please try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> checkout(
    String term,
    int recurring, {
    int extra = 0,
    bool reward = false,
  }) async {
    final options = await billing('checkout_options');
    if (!mounted) return;
    if (extra > 0 && options['familySeatCheckout'] != true) {
      throw StateError(
        'Family checkout is temporarily unavailable. Please try again later.',
      );
    }
    final initial = reward ? (recurring * .9).round() : recurring;
    final interval = term == 'yearly' ? 'year' : 'month';
    final inputs = await showDialog<Map<String, dynamic>>(
      context: context,
      builder:
          (_) => _MandateReview(
            requiresPhone: options['requiresPhone'] == true,
            test: options['mode'] == 'sandbox',
            plan: extra > 0 ? 'Family' : 'Personal',
            additionalSeats: extra,
            firstCharge: money(initial),
            renewal: '${money(recurring)} / $interval',
            provider:
                options['provider'] == 'cashfree' ? 'Cashfree' : 'Razorpay',
            usesAccountPhone: options['usesAccountPhone'] == true,
            allowOneTime:
                options['oneTimePersonal'] == true && extra == 0 && !reward,
          ),
    );
    if (inputs == null || !mounted) return;
    if (inputs['oneTime'] == true) {
      final order = await billing('create_order', {
        'term': term,
        'amount': initial,
        'currency': 'INR',
      });
      if (!mounted) return;
      final outcome = await openMembershipCheckout(order);
      final payment = outcome?['payment'];
      if (outcome?['status'] != 'submitted' || payment is! Map) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                outcome?['status'] == 'failed'
                    ? 'Payment failed. You can try again.'
                    : 'Checkout closed.',
              ),
            ),
          );
        }
        return;
      }
      final verified = await billing('verify_payment', {
        'order': order['orderId'],
        'razorpay_order_id': payment['razorpay_order_id'],
        'razorpay_payment_id': payment['razorpay_payment_id'],
        'razorpay_signature': payment['razorpay_signature'],
      });
      if (!mounted) return;
      await refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              verified['status'] == 'paid'
                  ? 'Payment confirmed. Your membership has been updated.'
                  : 'Payment is awaiting confirmation. If you were charged, wait before trying again.',
            ),
          ),
        );
      }
      return;
    }
    if (reward && access['rewardAvailable'] == true) {
      await client.rpc('membership_launch', params: {'action': 'reveal'});
    }
    final result = await billing('checkout', {
      ...inputs,
      'term': term,
      'kind': extra == 0 ? 'personal' : 'family',
      if (extra > 0) 'extraSeats': extra,
      'provider': options['provider'],
      'expectedAmount': initial,
      'expectedRecurring': recurring,
      'useReward': reward,
    });
    try {
      await openMembershipCheckout(result);
    } catch (_) {
      if (mounted) await refresh();
      rethrow;
    }
    if (mounted) await checkStatus(result['id'] as String);
  }

  bool get hasAutoRenewal {
    final subscription = access['activeSubscription'];
    return subscription is Map &&
        subscription['cancelAtPeriodEnd'] != true &&
        const [
          'authenticated',
          'active',
          'past_due',
          'paused',
        ].contains(subscription['status']);
  }

  Future<void> cancelAutoRenewal() async {
    final subscription = access['activeSubscription'] as Map;
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Cancel auto-renewal?'),
            content: const Text(
              'You keep access through the end of the paid period.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Keep subscription'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Cancel auto-renewal'),
              ),
            ],
          ),
    );
    if (confirmed != true || !mounted) return;
    await billing('cancel_subscription', {'subscription': subscription['id']});
    if (mounted) await refresh();
  }

  void openFamilyInvitations() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const FamilyInvitationsScreen()),
    );
  }

  Future<bool> showFamilyCelebration(String subscription) async {
    final status = await familyInviteAction('status');
    if (!mounted ||
        status['active'] != true ||
        status['subscription'] != subscription) {
      return false;
    }
    final prefs = await SharedPreferences.getInstance();
    final key =
        'family_purchase_celebrated.${client.auth.currentUser?.id}.$subscription';
    if (!mounted || prefs.getBool(key) == true) return false;
    await prefs.setBool(key, true);
    if (!mounted) return false;
    final add = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Your Family plan is active'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TweenAnimationBuilder<double>(
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutBack,
                  tween: Tween(begin: .85, end: 1),
                  builder:
                      (_, scale, child) =>
                          Transform.scale(scale: scale, child: child),
                  child: const FamilyInvitationIllustration(),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Your seats are ready. Share an invitation link whenever you’re ready to add someone.',
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Later'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Add members'),
              ),
            ],
          ),
    );
    if (add == true && mounted) openFamilyInvitations();
    return true;
  }

  Future<void> checkStatus(String id) async {
    final result = await billing('verify_subscription', {'subscription': id});
    if (!mounted) return;
    await refresh();
    if (mounted && ownsFamilyPlan && await showFamilyCelebration(id)) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result['status'] == 'active'
                ? 'Your subscription mandate is active.'
                : 'Status: ${result['status'] ?? 'pending'}. You can check again below.',
          ),
        ),
      );
    }
  }

  Widget plan({
    required String title,
    required String price,
    required String period,
    required String note,
    required List<String> benefits,
    String? badge,
    String? regular,
    Widget? extra,
    VoidCallback? subscribe,
    bool paid = false,
    bool featured = false,
  }) {
    final fg =
        featured
            ? Colors.white
            : AppPalette.adapt(context, Color(0xff092b22), AppColorRole.text);
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient:
            featured
                ? const LinearGradient(colors: [ink, Color(0xff08624a)])
                : null,
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color:
              featured
                  ? const Color(0xff337c61)
                  : AppPalette.adapt(
                    context,
                    const Color(0xffd7e5dd),
                    AppColorRole.outline,
                  ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
              if (badge != null)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppPalette.adapt(
                      context,
                      Color(0xffb8f5cc),
                      AppColorRole.accentFill,
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    child: Text(
                      badge,
                      style: TextStyle(
                        color: AppPalette.adapt(
                          context,
                          Color(0xff092b22),
                          AppColorRole.text,
                        ),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (regular != null)
                Text(
                  regular,
                  style: TextStyle(
                    color: fg.withValues(alpha: .82),
                    decoration: TextDecoration.lineThrough,
                    decorationColor: fg,
                  ),
                ),
              Text(
                price,
                style: TextStyle(
                  fontSize: 40,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
              Text(period, style: TextStyle(color: fg)),
            ],
          ),
          Text(note, style: TextStyle(color: fg.withValues(alpha: .86))),
          if (extra != null) ...[const SizedBox(height: 10), extra],
          if (paid) ...[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  backgroundColor:
                      featured
                          ? AppPalette.adapt(
                            context,
                            Color(0xffb8f5cc),
                            AppColorRole.accentFill,
                          )
                          : ink,
                  foregroundColor:
                      featured
                          ? AppPalette.adapt(
                            context,
                            Color(0xff092b22),
                            AppColorRole.text,
                          )
                          : Colors.white,
                ),
                onPressed: subscribe,
                child: Text(
                  access['enabled'] == true
                      ? hasAutoRenewal
                          ? 'Auto-renewal active'
                          : 'Choose $title'
                      : 'Checkout paused',
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          for (final benefit in benefits)
            Padding(
              padding: const EdgeInsets.only(top: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: featured ? mint : const Color(0xff087251),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(benefit, style: TextStyle(color: fg))),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const personal = [
      'Spending calendar',
      'Unlimited recurring reminders',
      '2 GB of photos per Split group you create',
      '5 group photo boosts each paid year',
    ];
    return Scaffold(
      backgroundColor: AppPalette.adapt(
        context,
        const Color(0xfff1f7f3),
        AppColorRole.subtle,
      ),
      appBar: AppBar(title: const Text('Membership')),
      body: SafeArea(
        child: FutureBuilder<void>(
          future: loading,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: TextButton(
                  onPressed: () => run(refresh),
                  child: const Text('Couldn’t load membership. Try again'),
                ),
              );
            }
            // FutureBuilder rebuilds after load() updates access; the parent
            // build does not run again, so these must use the loaded response.
            final enabled =
                access['enabled'] == true &&
                !busy &&
                membershipCheckoutAvailable &&
                !hasAutoRenewal;
            final reward =
                access['firstMonthOffer'] == true ||
                access['rewardAvailable'] == true ||
                (DateTime.tryParse(
                      '${access['rewardUntil']}',
                    )?.isAfter(DateTime.now()) ??
                    false);
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 580),
                child: ListView(
                  padding: const EdgeInsets.all(18),
                  children: [
                    Text(
                      'More room to plan',
                      style: Theme.of(
                        context,
                      ).textTheme.headlineMedium?.copyWith(
                        color: AppPalette.adapt(
                          context,
                          Color(0xff092b22),
                          AppColorRole.text,
                        ),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Current access · ${access['plan'] == 'Plus' ? (hasFamilyAccess ? 'Family' : 'Plus') : 'Free'}',
                    ),
                    if (busy) const LinearProgressIndicator(),
                    if (hasAutoRenewal)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: busy ? null : () => run(cancelAutoRenewal),
                          child: const Text('Cancel auto-renewal'),
                        ),
                      ),
                    const SizedBox(height: 20),
                    for (final term in ['yearly', 'monthly'])
                      for (final item in prices.where((p) => p['term'] == term))
                        plan(
                          title:
                              term == 'yearly'
                                  ? 'Personal yearly'
                                  : 'Personal monthly',
                          price: money(
                            term == 'monthly' && reward
                                ? ((item['amount_paise'] as int) * .9).round()
                                : item['amount_paise'] as int,
                          ),
                          period:
                              term == 'yearly'
                                  ? '/ year'
                                  : reward
                                  ? 'first month'
                                  : '/ month',
                          badge:
                              term == 'yearly' && access['launchOffer'] == true
                                  ? 'Launch offer'
                                  : term == 'monthly' && reward
                                  ? '10% off'
                                  : null,
                          regular:
                              term == 'yearly' &&
                                      access['launchOffer'] == true &&
                                      item['amount_paise'] == 39900
                                  ? '₹599'
                                  : null,
                          note:
                              'Auto-renews at ${money(item['amount_paise'] as int)} per ${term == 'yearly' ? 'year' : 'month'}. Cancel anytime.',
                          benefits: personal,
                          featured: term == 'yearly',
                          paid: true,
                          subscribe:
                              enabled
                                  ? () => run(
                                    () => checkout(
                                      term,
                                      item['amount_paise'] as int,
                                      reward: term == 'monthly' && reward,
                                    ),
                                  )
                                  : null,
                        ),
                    for (final item in prices.where(
                      (p) => p['term'] == 'yearly',
                    ))
                      plan(
                        title: 'Family yearly',
                        price: money(
                          (item['amount_paise'] as int) + 34900 * seats,
                        ),
                        period: '/ year',
                        note:
                            'Personal yearly + ₹349 per extra member. Auto-renews yearly.',
                        benefits: const [
                          'Private ledger for every member',
                          'Each person gets their own 2 GB per group and 5 annual boosts',
                        ],
                        extra: DropdownButton<int>(
                          value: seats,
                          onChanged:
                              busy
                                  ? null
                                  : (value) => setState(() => seats = value!),
                          items: [
                            for (int count = 1; count <= 4; count++)
                              DropdownMenuItem(
                                value: count,
                                child: Text(
                                  '$count extra ${count == 1 ? 'member' : 'members'}',
                                ),
                              ),
                          ],
                        ),
                        paid: true,
                        subscribe:
                            enabled
                                ? () => run(
                                  () => checkout(
                                    'yearly',
                                    (item['amount_paise'] as int) +
                                        34900 * seats,
                                    extra: seats,
                                  ),
                                )
                                : null,
                      ),
                    plan(
                      title: 'Free',
                      price: '₹0',
                      period: '',
                      note: 'Your everyday ledger and split groups.',
                      benefits: const [
                        'Expense tracking, budgets and bill splitting',
                        'Filter transactions by date or date range',
                        '1 GB of photos per Split group you create',
                      ],
                    ),
                    ExpansionTile(
                      title: const Text('Payment history'),
                      children: [
                        if (orders.isEmpty)
                          const ListTile(title: Text('No payments yet')),
                        for (final order in orders)
                          ListTile(
                            title: Text(
                              '${order['plan_kind'] == 'family' ? 'Family' : 'Personal'} ${order['term']}',
                            ),
                            subtitle: Text('${order['status']}'),
                            trailing: Text(money(order['amount_paise'] as int)),
                          ),
                      ],
                    ),
                    for (final row in subscriptions)
                      ListTile(
                        title: Text(
                          '${row['plan_kind'] == 'family' ? 'Family' : 'Personal'} ${row['term']}',
                        ),
                        subtitle: Text('${row['status']}'),
                        trailing: TextButton(
                          onPressed:
                              busy
                                  ? null
                                  : () => run(
                                    () => checkStatus(row['id'] as String),
                                  ),
                          child: const Text('Check status'),
                        ),
                      ),
                    if (ownsFamilyPlan)
                      ListTile(
                        leading: const Icon(Icons.group_add_outlined),
                        title: const Text('Manage Family invitations'),
                        subtitle: const Text(
                          'Share a link, approve requests, and manage seats',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: openFamilyInvitations,
                      ),
                    ListTile(
                      leading: const Icon(Icons.link),
                      title: const Text('Join with a Family link'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => openFamilyInviteFromLink(context),
                    ),
                    for (final invite in (family['incoming'] as List? ?? []))
                      ListTile(
                        title: const Text('Family invitation'),
                        trailing: TextButton(
                          onPressed:
                              busy
                                  ? null
                                  : () => run(() async {
                                    await client.rpc(
                                      'membership_family',
                                      params: {'accept_order': invite['order']},
                                    );
                                    if (mounted) await refresh();
                                  }),
                          child: const Text('Accept'),
                        ),
                      ),
                    for (final invite in (family['owned'] as List? ?? []))
                      ListTile(
                        title: Text('${invite['email']}'),
                        subtitle: Text(
                          invite['accepted'] == true
                              ? 'Accepted'
                              : 'Invitation pending',
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _MandateReview extends StatefulWidget {
  const _MandateReview({
    required this.requiresPhone,
    required this.test,
    required this.plan,
    required this.additionalSeats,
    required this.firstCharge,
    required this.renewal,
    required this.provider,
    required this.usesAccountPhone,
    required this.allowOneTime,
  });

  final bool requiresPhone;
  final bool test;
  final String plan;
  final int additionalSeats;
  final String firstCharge;
  final String renewal;
  final String provider;
  final bool usesAccountPhone;
  final bool allowOneTime;

  @override
  State<_MandateReview> createState() => _MandateReviewState();
}

class _MandateReviewState extends State<_MandateReview> {
  final form = GlobalKey<FormState>();
  String? phone;
  bool oneTime = false;

  void continueToPayment() {
    if (!form.currentState!.validate()) return;
    form.currentState!.save();
    Navigator.pop(context, {
      if (phone != null) 'phone': phone,
      'oneTime': oneTime,
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return AlertDialog(
      insetPadding: const EdgeInsets.all(16),
      title: Text('Review ${widget.plan} plan'),
      scrollable: true,
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Form(
          key: form,
          autovalidateMode: AutovalidateMode.disabled,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.test)
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text('Test checkout'),
                ),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'First payment',
                      style: TextStyle(color: colors.onPrimaryContainer),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.firstCharge,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: colors.onPrimaryContainer,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      oneTime
                          ? 'One-time payment · No auto-renewal'
                          : 'Renews at ${widget.renewal}',
                      style: TextStyle(color: colors.onPrimaryContainer),
                    ),
                  ],
                ),
              ),
              if (widget.allowOneTime)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Pay once'),
                  value: oneTime,
                  onChanged: (value) => setState(() => oneTime = value),
                ),
              if (widget.additionalSeats > 0) ...[
                const SizedBox(height: 12),
                Text(
                  'Includes ${widget.additionalSeats} extra ${widget.additionalSeats == 1 ? 'seat' : 'seats'}. Share invitations after payment.',
                ),
              ],
              if (widget.requiresPhone) ...[
                const SizedBox(height: 18),
                TextFormField(
                  autovalidateMode: AutovalidateMode.disabled,
                  decoration: const InputDecoration(
                    labelText: 'Billing mobile number',
                    prefixIcon: Icon(Icons.phone_outlined),
                    prefixText: '+91 ',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.phone,
                  autofillHints: const [AutofillHints.telephoneNumberNational],
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(10),
                  ],
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => continueToPayment(),
                  validator:
                      (value) =>
                          RegExp(r'^\d{10}$').hasMatch(value ?? '')
                              ? null
                              : 'Enter your 10-digit billing number',
                  onSaved: (value) => phone = value,
                ),
                const SizedBox(height: 8),
                Text(
                  'Cashfree uses your number for recurring payment authorization.',
                  style: theme.textTheme.bodySmall,
                ),
              ] else if (widget.usesAccountPhone) ...[
                const SizedBox(height: 12),
                Text(
                  'Cashfree will use the verified mobile number on your account.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: continueToPayment,
          child: Text('Continue to ${widget.provider}'),
        ),
      ],
    );
  }
}
