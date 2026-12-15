import 'package:expense_tracker/services/gmail_alerts.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';

class _Token extends Fake implements GoogleSignInAuthentication {
  @override
  String get accessToken => 'test-access';
}

class _User extends Fake implements GoogleSignInAccount {
  _User(this.email);
  @override
  final String email;
  @override
  Future<GoogleSignInAuthentication> get authentication async => _Token();
}

class _Google extends Fake implements GoogleSignIn {
  GoogleSignInAccount? restored;
  GoogleSignInAccount? chosen;
  bool grant = true;
  int prompts = 0;
  final requested = <String>[];

  @override
  Future<GoogleSignInAccount?> signInSilently({
    bool suppressErrors = true,
    bool reAuthenticate = false,
  }) async => restored;

  @override
  Future<GoogleSignInAccount?> signIn() async {
    prompts++;
    return chosen;
  }

  @override
  Future<bool> requestScopes(List<String> scopes) async {
    requested.addAll(scopes);
    return grant;
  }
}

void main() {
  const email = 'reader@example.com';
  test('Gmail is offered on phones only', () {
    for (final platform in TargetPlatform.values) {
      debugDefaultTargetPlatformOverride = platform;
      try {
        expect(
          GmailAlerts.supported,
          [TargetPlatform.iOS, TargetPlatform.android].contains(platform),
        );
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    }
  });
  test(
    'connect requests only read-only Gmail on the matching account',
    () async {
      final google = _Google()..chosen = _User(email.toUpperCase());
      expect(
        await authorizeIosGmail(google, email, interactive: true),
        'test-access',
      );
      expect(google.requested, [
        'https://www.googleapis.com/auth/gmail.readonly',
      ]);
    },
  );
  test(
    'cancelled or mismatched sign-in never requests mailbox access',
    () async {
      final google = _Google()..restored = _User('other@example.com');
      expect(await authorizeIosGmail(google, email, interactive: true), isNull);
      google.chosen = google.restored;
      expect(await authorizeIosGmail(google, email, interactive: true), isNull);
      expect(google.requested, isEmpty);
    },
  );
  test('declining the Gmail scope returns no token', () async {
    final google =
        _Google()
          ..restored = _User(email)
          ..grant = false;
    expect(await authorizeIosGmail(google, email, interactive: true), isNull);
  });
  test('resume never launches sign-in or requests permissions', () async {
    final google = _Google();
    expect(await authorizeIosGmail(google, email, interactive: false), isNull);
    google.restored = _User('other@example.com');
    expect(await authorizeIosGmail(google, email, interactive: false), isNull);
    google.restored = _User(email);
    expect(
      await authorizeIosGmail(google, email, interactive: false),
      'test-access',
    );
    expect(google.prompts, 0);
    expect(google.requested, isEmpty);
  });
}
