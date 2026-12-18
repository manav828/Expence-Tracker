import 'package:expense_tracker/services/gmail_alerts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  for (final status in [401, 403]) {
    test('reconnect after $status and reuse fresh access', () async {
      final calls = <String>[];
      final session = GmailSession(
        'old',
        (s) async {
          calls.add('clear $s');
        },
        () async {
          calls.add('authorize');
          return 'new';
        },
        () => true,
      );
      Future<http.Response> send(String s) async {
        calls.add(s);
        return s == 'old'
            ? http.Response('{"reason": "insufficientPermissions"}', status)
            : http.Response('{}', 200);
      }

      expect((await session.request(send)).statusCode, 200);
      await session.request(send);
      expect(calls, ['old', 'clear old', 'authorize', 'new', 'new']);
    });
  }
  test('no prompt for quota or server errors', () async {
    final session = GmailSession(
      'old',
      (s) async => fail('cleared'),
      () async => fail('prompted'),
      () => true,
    );
    for (final code in [403, 429, 500]) {
      expect(
        (await session.request(
          (_) async => http.Response('{"reason":"rateLimitExceeded"}', code),
        )).statusCode,
        code,
      );
    }
  });
  for (final result in [null, 'still-invalid']) {
    test('cancelled or denied access stops after one retry: $result', () async {
      var attempts = 0;
      final session = GmailSession('old', (_) async {}, () async {
        attempts++;
        return result;
      }, () => true);
      await expectLater(
        session.request((_) async => http.Response('', 401)),
        throwsA(isA<GmailAccessRequired>()),
      );
      expect(attempts, 1);
    });
  }
  test('stop or account switch cancels reauthorization', () async {
    var active = true;
    final session = GmailSession(
      'old',
      (_) async {
        active = false;
      },
      () async => fail('prompted'),
      () => active,
    );
    await expectLater(
      session.request((_) async => http.Response('', 401)),
      throwsA(isA<GmailAccessRequired>()),
    );
  });
}
