import '../services/play_membership.dart';
import 'package:url_launcher/url_launcher.dart';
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
  static const ink = Color(0xFF232D16);
  static const mint = Color(0xFFC6D99B);
  final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
  late final client = Supabase.instance.client;
  late Future<void> loading = load();
  Map<String, dynamic> access = {};
  Map<String, dynamic> periods = {};
  Map<String, dynamic> family = {};
  List<Map<String, dynamic>> prices = [];
  List<Map<String, dynamic>> subscriptions = [];
  List<Map<String, dynamic>> orders = [];
  final _billingPhone = TextEditingController();
  final _billingPhoneFocus = FocusNode();
  final _billingPhoneField = GlobalKey();
  bool _needsBillingPhone = false;
  int seats = 1;

  @override
  void dispose() {
    _billingPhone.dispose();
    _billingPhoneFocus.dispose();
    super.dispose();
  }

  Map<String, String> playPrices = {};
  Future<void> playAction([String? product]) async {
    final active = await PlayMembership.sync(product: product);
    if (!mounted) return;
    if (!active && product != null) return;
    await refresh();
    if (!mounted) return;
    if (active && product != null && product.startsWith('family_')) {
      await showFamilyCelebration('play-$product');
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            active
                ? 'Google Play membership verified.'
                : 'No active Google Play purchases found.',
          ),
        ),
      );
    }
  }

  bool busy = false;
  bool hasFamilyAccess = false;
  bool ownsFamilyPlan = false;

  String money(int paise) =>
      paise % 100 == 0 ? '₹${paise ~/ 100}' : currency.format(paise / 100);

  int originalPrice(Map<String, dynamic> offer) {
    final current = offer['amount_paise'] as int;
    final original = offer['original_paise'] as int?;
    return original != null && original > current ? original : current;
  }

  int familyPrice(int seats, {bool original = false}) {
    int priceFor(String component, int fallback) {
      final offer =
          prices.where((price) => price['term'] == component).firstOrNull;
      if (offer == null) return fallback;
      return original ? originalPrice(offer) : offer['amount_paise'] as int;
    }

    return priceFor('family_base', priceFor('yearly', 39900)) +
        seats * priceFor('family_member', 34900);
  }

  Future<dynamic> _loadPrices() async {
    try {
      return await client.rpc('membership_pricing');
    } on PostgrestException catch (error) {
      if (error.code != 'PGRST202') rethrow;
      return client.from('plus_prices').select('term,amount_paise');
    }
  }

  Future<void> load() async {
    final uid = client.auth.currentUser?.id;
    if (uid == null) throw StateError('Sign in to view your membership.');
    playPrices = await PlayMembership.catalog();
    final results = await Future.wait<dynamic>([
      client
          .rpc('membership_launch', params: {'action': 'start'})
          .then((value) => value),
      _loadPrices(),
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
          .select('amount_paise,status,term,plan_kind,access_from,access_until')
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
      final data = await client.rpc('membership_access_period');
      periods = Map<String, dynamic>.from(data as Map? ?? {});
    } on PostgrestException catch (error) {
      if (error.code != 'PGRST202') rethrow;
      periods = {};
    }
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
                  : error is StateError
                  ? error.message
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
    final provider = options['provider'];
    if (!membershipCheckoutSupports(provider)) {
      throw StateError('This payment provider is unavailable on this device.');
    }
    final phone = _billingPhone.text.trim();
    if (options['requiresPhone'] == true &&
        !RegExp(r'^\d{10}$').hasMatch(phone)) {
      setState(() => _needsBillingPhone = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final fieldContext = _billingPhoneField.currentContext;
        if (fieldContext != null) {
          Scrollable.ensureVisible(
            fieldContext,
            duration: const Duration(milliseconds: 250),
          );
          _billingPhoneFocus.requestFocus();
        }
      });
      return;
    }
    if (reward && access['rewardAvailable'] == true) {
      await client.rpc('membership_launch', params: {'action': 'reveal'});
    }
    final result = await billing('checkout', {
      if (options['requiresPhone'] == true) 'phone': phone,
      'term': term,
      'kind': extra == 0 ? 'personal' : 'family',
      if (extra > 0) 'extraSeats': extra,
      'provider': provider,
      'expectedAmount': initial,
      'expectedRecurring': recurring,
      'useReward': reward,
    });
    try {
      final outcome = await openMembershipCheckout(result);
      if (outcome?['status'] == 'dismissed') return;
      if (outcome?['status'] == 'failed') {
        throw StateError(
          'Payment could not complete. You can check its status in Membership.',
        );
      }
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
        (!subscription.startsWith('play-') &&
            status['subscription'] != subscription)) {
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
            : AppPalette.adapt(context, Color(0xFF232D16), AppColorRole.text);
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient:
            featured
                ? const LinearGradient(colors: [ink, Color(0xFF596C32)])
                : null,
        color: AppPalette.adapt(context, Colors.white, AppColorRole.surface),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color:
              featured
                  ? const Color(0xFF596C32)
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
                      Color(0xFFC6D99B),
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
                          Color(0xFF232D16),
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
                            Color(0xFFC6D99B),
                            AppColorRole.accentFill,
                          )
                          : ink,
                  foregroundColor:
                      featured
                          ? AppPalette.adapt(
                            context,
                            Color(0xFF232D16),
                            AppColorRole.text,
                          )
                          : Colors.white,
                ),
                onPressed: subscribe,
                child: Text(
                  PlayMembership.android
                      ? (subscribe == null ? 'Unavailable' : 'Choose $title')
                      : access['enabled'] == true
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
                    color: featured ? mint : const Color(0xFF596C32),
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

  String? membershipDate(Object? value) {
    if (value is! String) return null;
    final date = DateTime.tryParse(value);
    return date == null ? null : DateFormat.yMMMd().format(date.toLocal());
  }

  String membershipTitle(Map period) {
    if (period['source'] == 'trial') return 'Personal · Free month';
    if (period['kind'] == 'family') {
      return period['term'] == 'yearly' ? 'Family yearly' : 'Family';
    }
    return switch (period['term']) {
      'yearly' => 'Personal yearly',
      'monthly' => 'Personal monthly',
      _ => 'Personal',
    };
  }

  Widget membershipOverview() {
    final fallbackTrialEnd = DateTime.tryParse('${access['trialEnds']}');
    final fallbackTrial =
        periods.isEmpty &&
        access['plan'] == 'Plus' &&
        !hasFamilyAccess &&
        (fallbackTrialEnd?.isAfter(DateTime.now()) ?? false);
    final current =
        periods['current'] as Map? ??
        (fallbackTrial
            ? {'source': 'trial', 'endsAt': access['trialEnds']}
            : null);
    final upcoming = periods['upcoming'] as Map?;
    final title =
        current == null
            ? (access['plan'] == 'Plus'
                ? (hasFamilyAccess ? 'Family' : 'Personal')
                : 'Free')
            : membershipTitle(current);
    final starts = membershipDate(current?['startsAt']);
    final ends = membershipDate(current?['endsAt']);
    final nextStart = membershipDate(upcoming?['startsAt']);
    final nextEnd = membershipDate(upcoming?['endsAt']);
    final recurring = current?['source'] == 'subscription';
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Current plan', style: theme.textTheme.labelLarge),
            const SizedBox(height: 4),
            Text(title, style: theme.textTheme.headlineSmall),
            if (starts != null || ends != null) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 32,
                runSpacing: 8,
                children: [
                  if (starts != null) Text('Started $starts'),
                  if (ends != null)
                    Text(
                      '${recurring
                          ? 'Current period ends'
                          : current?['source'] == 'trial'
                          ? 'Trial ends'
                          : 'Access ends'} $ends',
                    ),
                ],
              ),
            ],
            if (upcoming != null && nextStart != null) ...[
              const SizedBox(height: 10),
              Text('Upcoming · ${membershipTitle(upcoming)}'),
              Text(
                nextEnd == null
                    ? 'Starts $nextStart'
                    : 'Starts $nextStart · Ends $nextEnd',
              ),
            ],
            if (hasAutoRenewal)
              TextButton(
                onPressed: busy ? null : () => run(cancelAutoRenewal),
                child: const Text('Manage auto-renewal'),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const smsBenefit = 'Auto-log expenses from bank SMS (Android)';
    const personal = [
      smsBenefit,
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
            final play = PlayMembership.android;
            final canBuy =
                !busy &&
                !hasAutoRenewal &&
                !hasFamilyAccess &&
                periods['upcoming'] == null &&
                (periods['current'] == null ||
                    periods['current']['source'] == 'trial') &&
                !orders.any(
                  (o) =>
                      o['status'] == 'paid' &&
                      (DateTime.tryParse(
                            '${o['access_until']}',
                          )?.isAfter(DateTime.now()) ??
                          false),
                );
            final familyId = 'family_yearly_$seats';
            final cards = <Widget>[
              if (play && canBuy) ...[
                for (final term in ['yearly', 'monthly'])
                  if (playPrices['personal_$term'] case final price?)
                    plan(
                      title: 'Personal $term',
                      price: price,
                      period: term == 'monthly' ? '/ month' : '/ year',
                      note:
                          'Renews $term through Google Play until cancelled. Starts immediately.',
                      benefits: personal,
                      featured: term == 'yearly',
                      paid: true,
                      subscribe: () => run(() => playAction('personal_$term')),
                    ),
                if (playPrices.keys.any(
                  (id) => id.startsWith('family_yearly_'),
                ))
                  plan(
                    title: 'Family yearly',
                    price: playPrices[familyId] ?? 'Unavailable',
                    period: '/ year',
                    note:
                        'Owner plus $seats additional ${seats == 1 ? 'member' : 'members'}. Starts immediately and renews yearly through Google Play until cancelled.',
                    benefits: const [
                      smsBenefit,
                      'Private ledger for each family member',
                      '2 GB per group and 5 annual boosts per member',
                    ],
                    extra: DropdownButton<int>(
                      value: seats,
                      onChanged: (value) => setState(() => seats = value!),
                      items: [
                        for (int n = 1; n <= 4; n++)
                          DropdownMenuItem(
                            value: n,
                            child: Text(
                              '$n extra ${n == 1 ? 'member' : 'members'}',
                            ),
                          ),
                      ],
                    ),
                    paid: true,
                    subscribe:
                        playPrices.containsKey(familyId)
                            ? () => run(() => playAction(familyId))
                            : null,
                  ),
              ],
              if (!play)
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
                          originalPrice(item) > (item['amount_paise'] as int)
                              ? 'Promotion'
                              : term == 'monthly' && reward
                              ? '10% off'
                              : null,
                      regular:
                          originalPrice(item) > (item['amount_paise'] as int)
                              ? money(originalPrice(item))
                              : term == 'yearly' &&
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
              if (!play &&
                  prices.any(
                    (p) => p['term'] == 'family_base' || p['term'] == 'yearly',
                  ))
                plan(
                  title: 'Family yearly',
                  price: money(familyPrice(seats)),
                  period: '/ year',
                  badge:
                      familyPrice(seats, original: true) > familyPrice(seats)
                          ? 'Promotion'
                          : null,
                  regular:
                      familyPrice(seats, original: true) > familyPrice(seats)
                          ? money(familyPrice(seats, original: true))
                          : null,
                  note:
                      'Includes the owner and $seats additional ${seats == 1 ? 'member' : 'members'}. Auto-renews yearly.',
                  benefits: const [
                    smsBenefit,
                    'Private ledger for every member',
                    'Each person gets their own 2 GB per group and 5 annual boosts',
                  ],
                  extra: DropdownButton<int>(
                    value: seats,
                    onChanged:
                        busy ? null : (value) => setState(() => seats = value!),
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
                              familyPrice(seats),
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
                  smsBenefit,
                  'Expense tracking, budgets and bill splitting',
                  'Filter transactions by date or date range',
                  '1 GB of photos per Split group you create',
                ],
              ),
            ];
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1200),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth - 36;
                    const gap = 16.0;
                    final columns =
                        width >= 1080
                            ? 4
                            : width >= 640
                            ? 2
                            : 1;
                    final cardWidth = (width - gap * (columns - 1)) / columns;
                    return ListView(
                      padding: const EdgeInsets.all(18),
                      children: [
                        membershipOverview(),
                        if (play) ...[
                          Wrap(
                            children: [
                              TextButton(
                                onPressed:
                                    busy ? null : () => run(() => playAction()),
                                child: const Text('Restore purchases'),
                              ),
                              TextButton(
                                onPressed:
                                    () => launchUrl(
                                      Uri.parse(
                                        'https://play.google.com/store/account/subscriptions',
                                      ),
                                      mode: LaunchMode.externalApplication,
                                    ),
                                child: const Text(
                                  'Manage Google Play subscriptions',
                                ),
                              ),
                            ],
                          ),
                          if (canBuy && playPrices.isEmpty)
                            const Text(
                              'Google Play plans are unavailable right now.',
                            ),
                        ],
                        if (busy) const LinearProgressIndicator(),
                        const SizedBox(height: 24),
                        Text(
                          play && !canBuy
                              ? 'Plan information'
                              : 'Explore plans',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 12),
                        if (_needsBillingPhone) ...[
                          TextField(
                            key: _billingPhoneField,
                            controller: _billingPhone,
                            focusNode: _billingPhoneFocus,
                            keyboardType: TextInputType.phone,
                            autofillHints: const [
                              AutofillHints.telephoneNumberNational,
                            ],
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(10),
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Billing mobile number',
                              prefixText: '+91 ',
                              helperText:
                                  'Enter 10 digits, then select your plan.',
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        Wrap(
                          spacing: gap,
                          children: [
                            for (final card in cards)
                              SizedBox(width: cardWidth, child: card),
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
                                subtitle: Text(
                                  [
                                    order['status'] == 'paid'
                                        ? 'Paid'
                                        : 'Awaiting confirmation',
                                    if (membershipDate(order['access_from'])
                                        case final starts?)
                                      'Starts $starts',
                                    if (membershipDate(order['access_until'])
                                        case final ends?)
                                      'Ends $ends',
                                  ].join(' · '),
                                ),
                                trailing: Text(
                                  money(order['amount_paise'] as int),
                                ),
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
                        for (final invite
                            in (family['incoming'] as List? ?? []))
                          ListTile(
                            title: const Text('Family invitation'),
                            trailing: TextButton(
                              onPressed:
                                  busy
                                      ? null
                                      : () => run(() async {
                                        await client.rpc(
                                          'membership_family',
                                          params: {
                                            'accept_order': invite['order'],
                                          },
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
                    );
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
