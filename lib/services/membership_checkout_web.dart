import 'dart:js_interop';

const bool membershipCheckoutAvailable = true;

@JS('expenCircleMembershipCheckout')
external JSPromise<JSAny?> _open(JSAny? session);

Future<void> openMembershipCheckout(Map<String, dynamic> session) async {
  await _open(session.jsify()).toDart;
}
