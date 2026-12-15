// Non-web subscriptions use PlayMembership. Never redirect Play users to an external checkout.
bool get membershipCheckoutAvailable => false;
bool membershipCheckoutSupports(Object? provider) => false;
Future<Map<String, dynamic>?> openMembershipCheckout(
  Map<String, dynamic> session,
) async => null;
