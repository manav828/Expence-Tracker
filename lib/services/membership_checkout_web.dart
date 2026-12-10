import 'dart:js_interop';

const bool membershipCheckoutAvailable = true;

bool membershipCheckoutSupports(Object? provider) =>
    provider == 'razorpay' || provider == 'cashfree';

@JS('expenCircleMembershipCheckout')
external JSPromise<JSAny?> _open(JSAny? session);

Future<Map<String, dynamic>?> openMembershipCheckout(
  Map<String, dynamic> session,
) async {
  final result = (await _open(session.jsify()).toDart).dartify();
  return result is Map ? Map<String, dynamic>.from(result) : null;
}
