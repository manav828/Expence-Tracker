const bool membershipCheckoutAvailable = false;

Future<void> openMembershipCheckout(Map<String, dynamic> session) async {
  throw UnsupportedError(
    'Subscription checkout is unavailable on this platform.',
  );
}
