import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

class MobileAdsService {
  MobileAdsService._();

  static final instance = MobileAdsService._();
  static const _enabled = bool.fromEnvironment(
    'ENABLE_MOBILE_ADS',
    defaultValue: true,
  );

  final _privacyOptionsRequired = ValueNotifier(false);
  Future<void>? _consent;
  Future<InitializationStatus>? _initialization;

  bool get isEnabled =>
      _enabled &&
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  ValueListenable<bool> get privacyOptionsRequired => _privacyOptionsRequired;

  String? get breakdownUnitId {
    if (!isEnabled) return null;
    final android = defaultTargetPlatform == TargetPlatform.android;
    if (kDebugMode) {
      return android
          ? 'ca-app-pub-3940256099942544/2247696110'
          : 'ca-app-pub-3940256099942544/3986624511';
    }
    final id =
        android
            ? const String.fromEnvironment(
              'ADMOB_BREAKDOWN_ANDROID_UNIT_ID',
              defaultValue: 'ca-app-pub-5684243906724388/1705493473',
            )
            : const String.fromEnvironment('ADMOB_BREAKDOWN_IOS_UNIT_ID');
    return RegExp(r'^ca-app-pub-\d{16}/\d{10}$').hasMatch(id) &&
            !id.startsWith('ca-app-pub-3940256099942544/')
        ? id
        : null;
  }

  Future<bool> prepare() async {
    if (!isEnabled) return false;
    try {
      await (_consent ??= _updateConsent());
      if (await ConsentInformation.instance.canRequestAds()) {
        await (_initialization ??= MobileAds.instance.initialize());
        return true;
      }
    } catch (_) {
      // Ads setup must not interrupt access to the app.
      _consent = null;
      _initialization = null;
    }
    return false;
  }

  Future<void> _updateConsent() async {
    final updated = Completer<bool>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () => updated.complete(true),
      (_) => updated.complete(false),
    );
    if (await updated.future) {
      final closed = Completer<void>();
      await ConsentForm.loadAndShowConsentFormIfRequired(
        (_) => closed.complete(),
      );
      await closed.future;
    }
    await refreshPrivacyOptions();
  }

  Future<void> refreshPrivacyOptions() async {
    if (breakdownUnitId == null) return;
    try {
      _privacyOptionsRequired.value =
          await ConsentInformation.instance
              .getPrivacyOptionsRequirementStatus() ==
          PrivacyOptionsRequirementStatus.required;
    } catch (_) {
      // A platform without a consent status has no choices form to open.
    }
  }

  Future<bool> showPrivacyOptions() async {
    if (!isEnabled || !_privacyOptionsRequired.value) return false;
    try {
      final closed = Completer<FormError?>();
      await ConsentForm.showPrivacyOptionsForm(closed.complete);
      if (await closed.future != null) return false;
      await refreshPrivacyOptions();
      return true;
    } catch (_) {
      return false;
    }
  }
}
