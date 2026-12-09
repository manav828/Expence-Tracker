const bool membershipCheckoutAvailable = false;

Future<Map<String, dynamic>?> openMembershipCheckout(
  Map<String, dynamic> session,
) async {
  throw UnsupportedError(
    'Subscription checkout is unavailable on this platform.',
  );
}
