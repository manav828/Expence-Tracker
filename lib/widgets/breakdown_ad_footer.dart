import 'package:expense_tracker/core/theme/app_palette.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/theme/app_colors.dart';
import '../services/auth_service.dart';
import '../services/mobile_ads_service.dart';

/// Zero-height until a reader has scrolled to the end of a long report.
class BreakdownAdFooter extends StatefulWidget {
  const BreakdownAdFooter({super.key});

  @override
  State<BreakdownAdFooter> createState() => _BreakdownAdFooterState();
}

class _BreakdownAdFooterState extends State<BreakdownAdFooter>
    with WidgetsBindingObserver {
  ScrollPosition? _position;
  StreamSubscription<AuthState>? _auth;
  NativeAd? _ad;
  bool _visible = false;
  bool _attempted = false;
  bool _foreground = true;
  bool _currentRoute = false;
  int _generation = 0;
  String? _userId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final auth = Supabase.instance.client.auth;
    _userId = auth.currentUser?.id;
    _auth = auth.onAuthStateChange.listen((event) {
      final id = event.session?.user.id;
      if (mounted && id != _userId) {
        setState(() {
          _userId = id;
          _clear();
        });
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.of(context).position;
    if (_position != position) {
      _position?.isScrollingNotifier.removeListener(_onScroll);
      _position = position;
      position.isScrollingNotifier.addListener(_onScroll);
    }
    _currentRoute = ModalRoute.isCurrentOf(context) == true;
    if (!_currentRoute) _clear();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      setState(_clear);
    }
  }

  bool get _atFooter {
    final position = _position;
    final box = context.findRenderObject();
    if (position == null ||
        !position.hasContentDimensions ||
        position.pixels <= 0 ||
        box is! RenderBox ||
        !box.attached ||
        !box.hasSize) {
      return false;
    }
    final top = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset;
    return top >= position.viewportDimension &&
        top <= position.pixels + position.viewportDimension + 1;
  }

  bool _eligibleContext(int generation, String uid) =>
      mounted &&
      generation == _generation &&
      _foreground &&
      _currentRoute &&
      AuthService.instance.currentUser?.id == uid &&
      _atFooter;

  void _onScroll() {
    if (_attempted ||
        _position!.isScrollingNotifier.value ||
        !_foreground ||
        !_currentRoute ||
        !_atFooter) {
      return;
    }
    final user = AuthService.instance.currentUser;
    if (user == null || user.isAnonymous) return;
    _attempted = true;
    unawaited(_load(_generation, user.id));
  }

  Future<bool> _slot({required bool reserve}) async =>
      await Supabase.instance.client.rpc(
        'breakdown_ad_slot',
        params: {'reserve': reserve},
      ) ==
      true;

  Future<void> _load(int generation, String uid) async {
    try {
      if (await AuthService.instance.isGuest() ||
          !await _slot(reserve: false) ||
          !_eligibleContext(generation, uid)) {
        return;
      }
      final ads = MobileAdsService.instance;
      if (!await ads.prepare() ||
          !mounted ||
          !_eligibleContext(generation, uid)) {
        return;
      }
      final native = NativeAd(
        adUnitId: ads.breakdownUnitId!,
        request: const AdRequest(),
        nativeTemplateStyle: NativeTemplateStyle(
          templateType: TemplateType.small,
          mainBackgroundColor: AppPalette.adapt(
            context,
            const Color(0xfff5f7f6),
            AppColorRole.subtle,
          ),
          primaryTextStyle: NativeTemplateTextStyle(
            textColor: AppPalette.of(context).textPrimary,
          ),
          secondaryTextStyle: NativeTemplateTextStyle(
            textColor: AppPalette.of(context).textSecondary,
          ),
          tertiaryTextStyle: NativeTemplateTextStyle(
            textColor: AppPalette.of(context).textSecondary,
          ),
          callToActionTextStyle: NativeTemplateTextStyle(
            textColor: Colors.white,
            backgroundColor: AppColors.primary,
          ),
        ),
        listener: NativeAdListener(
          onAdLoaded: (ad) => unawaited(_display(generation, uid, ad)),
          onAdFailedToLoad: (ad, _) => _discard(ad),
        ),
      );
      _ad = native;
      await native.load();
    } catch (_) {
      if (mounted && generation == _generation) _discard(_ad);
    }
  }

  Future<void> _display(int generation, String uid, Ad ad) async {
    try {
      // Reserve immediately before mounting the platform view. The server
      // rechecks membership and serializes competing phones for this account.
      if (_eligibleContext(generation, uid) &&
          await _slot(reserve: true) &&
          _eligibleContext(generation, uid)) {
        setState(() => _visible = true);
        return;
      }
    } catch (_) {
      // Offline, missing migration, or expired session: leave no empty card.
    }
    _discard(ad);
  }

  void _discard(Ad? ad) {
    if (ad != null && identical(_ad, ad)) {
      _ad = null;
      unawaited(ad.dispose());
    }
  }

  void _clear() {
    _generation++;
    _discard(_ad);
    _visible = false;
    _attempted = false;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _position?.isScrollingNotifier.removeListener(_onScroll);
    _auth?.cancel();
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 32),
      child: Align(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppPalette.adapt(
                context,
                const Color(0xfff5f7f6),
                AppColorRole.subtle,
              ),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppPalette.adapt(
                  context,
                  const Color(0xffd9e2dd),
                  AppColorRole.outline,
                ),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sponsored',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 100,
                    width: double.infinity,
                    child: AdWidget(ad: _ad!),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
