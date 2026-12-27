import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Only constants cross the analytics boundary. No dynamic routes, parameters,
/// user properties, exception text, account identifiers or ledger data.
enum UsageEvent {
  home('home', screen: true),
  analytics('analytics', screen: true),
  overview('overview', screen: true),
  transactions('transactions', screen: true),
  calendar('calendar', screen: true),
  split('split', screen: true),
  plan('plan', screen: true),
  budgets('budgets', screen: true),
  bills('bills', screen: true),
  settings('settings', screen: true),
  membership('membership', screen: true),
  gmail('gmail_settings', screen: true),
  search('search', screen: true),
  expenseCreated('expense_created'),
  budgetSaved('budget_saved'),
  groupCreated('split_group_created'),
  groupJoined('split_group_joined'),
  splitSaved('split_saved'),
  gmailConnected('gmail_connected'),
  gmailConnectionFailed('gmail_connection_failed'),
  membershipActivated('membership_activated');

  const UsageEvent(this.label, {this.screen = false});
  final String label;
  final bool screen;
}

abstract interface class MetricsSink {
  Future<void> consent(bool allow);
  Future<void> send(UsageEvent event);
}

class _FirebaseSink implements MetricsSink {
  FirebaseAnalytics get _sdk => FirebaseAnalytics.instance;

  @override
  Future<void> consent(bool allow) async {
    if (!allow) await _sdk.setAnalyticsCollectionEnabled(false);
    await _sdk.setConsent(
      analyticsStorageConsentGranted: allow,
      adStorageConsentGranted: false,
      adPersonalizationSignalsConsentGranted: false,
      adUserDataConsentGranted: false,
    );
    if (allow) {
      await _sdk.setAnalyticsCollectionEnabled(true);
    } else {
      await _sdk.resetAnalyticsData();
    }
  }

  @override
  Future<void> send(UsageEvent event) =>
      event.screen
          ? _sdk.logScreenView(
            screenName: event.label,
            screenClass: 'ExpenCircle',
          )
          : _sdk.logEvent(name: event.label);
}

class UsageMetrics {
  static const _key = 'usage_analytics_opt_in_v1';
  static final enabled = ValueNotifier(false);
  static MetricsSink? _sink;
  static bool get available => _sink != null;
  static bool _changing = false;

  static Future<void> initialize({MetricsSink? testSink}) async {
    enabled.value = false;
    _sink = null;
    if (testSink == null &&
        (kIsWeb ||
            defaultTargetPlatform != TargetPlatform.android ||
            Firebase.apps.isEmpty ||
            Firebase.app().options.projectId != 'expencircle')) {
      return;
    }
    _sink = testSink ?? _FirebaseSink();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_key) == true) {
        await _sink!.consent(true);
        enabled.value = true;
      } else {
        await _sink!.consent(false);
      }
    } catch (_) {
      try {
        await _sink!.consent(false);
      } catch (_) {}
    }
  }

  static Future<bool> choose(bool allow) async {
    final sink = _sink;
    if (_changing || sink == null) return false;
    _changing = true;
    enabled.value = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!allow) await sink.consent(false);
      if (!await prefs.setBool(_key, allow)) {
        throw StateError('Preference unavailable');
      }
      if (allow) await sink.consent(true);
      enabled.value = allow;
      return true;
    } catch (_) {
      try {
        await sink.consent(false);
      } catch (_) {}
      try {
        await (await SharedPreferences.getInstance()).remove(_key);
      } catch (_) {}
      return false;
    } finally {
      _changing = false;
    }
  }

  static void record(UsageEvent event) {
    if (enabled.value && !_changing) unawaited(_send(event));
  }

  static Future<void> _send(UsageEvent event) async {
    try {
      await _sink?.send(event);
    } catch (_) {
      // Measurement failures must never affect the action being measured.
    }
  }

  static void tab(int index) {
    const tabs = [
      UsageEvent.home,
      UsageEvent.analytics,
      UsageEvent.split,
      UsageEvent.plan,
    ];
    if (index >= 0 && index < tabs.length) record(tabs[index]);
  }

  static void report(String mode) {
    final event =
        const {
          'list': UsageEvent.transactions,
          'calendar': UsageEvent.calendar,
          'chart': UsageEvent.overview,
        }[mode];
    if (event != null) record(event);
  }

  static void plan(int index) =>
      record(index == 0 ? UsageEvent.budgets : UsageEvent.bills);
}
