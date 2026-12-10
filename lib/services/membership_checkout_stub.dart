import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';

bool get membershipCheckoutAvailable =>
    defaultTargetPlatform == TargetPlatform.android &&
    const bool.fromEnvironment('ENABLE_ANDROID_RAZORPAY_CHECKOUT');

bool membershipCheckoutSupports(Object? provider) =>
    membershipCheckoutAvailable && provider == 'razorpay';

Future<Map<String, dynamic>?> openMembershipCheckout(
  Map<String, dynamic> session,
) async {
  if (!membershipCheckoutSupports(session['provider']) ||
      session['key'] is! String ||
      session['subscriptionId'] is! String) {
    throw StateError('Payment is unavailable on this device.');
  }
  final sdk = Razorpay();
  final result = Completer<Map<String, dynamic>>();
  sdk.on(Razorpay.EVENT_PAYMENT_SUCCESS, (PaymentSuccessResponse _) {
    if (!result.isCompleted) result.complete({'status': 'submitted'});
  });
  sdk.on(Razorpay.EVENT_PAYMENT_ERROR, (PaymentFailureResponse response) {
    if (!result.isCompleted) {
      result.complete({
        'status':
            response.code == Razorpay.PAYMENT_CANCELLED
                ? 'dismissed'
                : 'failed',
      });
    }
  });
  try {
    sdk.open({
      'key': session['key'],
      'subscription_id': session['subscriptionId'],
      'name': 'ExpenCircle',
      'config': {
        'display': {
          'blocks': {
            'upi_apps': {
              'name': 'UPI apps',
              'instruments': [
                {
                  'method': 'upi',
                  'flows': ['intent'],
                },
              ],
            },
          },
          'sequence': ['block.upi_apps'],
          'preferences': {'show_default_blocks': false},
          'hide': [
            {
              'method': 'upi',
              'flows': ['qr', 'collect'],
            },
          ],
        },
      },
    });
    return await result.future;
  } finally {
    sdk.clear();
  }
}
