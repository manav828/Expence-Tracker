import 'dart:convert';
import 'package:expense_tracker/services/gmail_alerts.dart';
import 'package:expense_tracker/services/gmail_mailbox.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Sync extends GmailAlerts {
  @override
  String? user = 'ledger-owner';
  @override
  String get loginEmail => 'personal@gmail.com';
  final pages = <String?>[];
  bool paginate = false;
  final queries = <String>[];
  final reads = <String>[];
  String? fail;
  bool wrong = false;
  @override
  http.Client openClient() => MockClient((request) async {
    if (request.url.host == 'oauth2.googleapis.com') {
      final email =
          request.bodyFields['code'] ?? request.bodyFields['refresh_token'];
      return http.Response(
        jsonEncode({'access_token': email, 'refresh_token': email}),
        200,
      );
    }
    expect(request.url.host, 'gmail.googleapis.com');
    final address = request.headers['Authorization']!.substring(7);
    if (request.url.path.endsWith('/profile')) {
      return http.Response(
        jsonEncode({'emailAddress': wrong ? 'wrong@gmail.com' : address}),
        200,
      );
    }
    queries.add(request.url.queryParameters['q']!);
    reads.add(address);
    pages.add(request.url.queryParameters['pageToken']);
    if (paginate && pages.last == null) {
      return http.Response('{"nextPageToken":"page-two"}', 200);
    }
    return http.Response('{}', fail == address ? 500 : 200);
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('legacy mailbox and independent cursors survive migration', () async {
    SharedPreferences.setMockInitialValues({
      'gmail.enabled.a': true,
      'gmail.seen.a': <String>['old'],
      'gmail.import_since.a': 123,
    });
    final prefs = await SharedPreferences.getInstance();
    final list = GmailMailbox.read(prefs, 'a', 'A@gmail.com');
    expect(list.single.scope, 'a');
    list.add(
      GmailMailbox(
        'b@gmail.com',
        GmailMailbox.key('a', 'b@gmail.com'),
        paused: true,
      ),
    );
    await GmailMailbox.write(prefs, 'a', list);
    final restored = GmailMailbox.read(prefs, 'a', 'a@gmail.com');
    expect(restored.last.paused, isTrue);
    expect(restored.last.scope, isNot('a'));
    expect(prefs.getStringList('gmail.seen.a'), ['old']);
    expect(prefs.getInt('gmail.import_since.a'), 123);
    expect(GmailMailbox.read(prefs, 'other', 'a@gmail.com'), isEmpty);
  });

  test(
    'independent OAuth grants, failed mailbox, resume, disconnect and account switch',
    () async {
      SharedPreferences.setMockInitialValues({});
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final secure = <String, String>{};
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(MailboxOAuth.channel, (call) async {
        final args = call.arguments as Map;
        switch (call.method) {
          case 'authorize':
            final query = Uri.parse(args['url']).queryParameters;
            expect(
              query['scope'],
              'https://www.googleapis.com/auth/gmail.readonly',
            );
            return Uri.parse(MailboxOAuth.redirect)
                .replace(
                  queryParameters: {
                    'state': query['state'],
                    'code': query['login_hint'],
                  },
                )
                .toString();
          case 'read':
            return secure[args['key']];
          case 'write':
            secure[args['key']] = args['value'];
            return null;
          case 'delete':
            secure.remove(args['key']);
            return null;
          default:
            throw MissingPluginException();
        }
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(MailboxOAuth.channel, null);
        debugDefaultTargetPlatformOverride = null;
      });
      final sync = _Sync();
      await sync.check(connect: true);
      await sync.check(
        connect: true,
        address: ' Work@Gmail.Com ',
        initialDays: 2,
      );
      final start = sync.accounts.last.historyStart!;
      expect(DateTime.now().difference(start).inDays, 2);
      expect(
        sync.queries.last,
        contains('after:${start.millisecondsSinceEpoch ~/ 1000}'),
      );
      final reopened = _Sync();
      await reopened.check(force: true);
      expect(reopened.queries.last, sync.queries.last);
      expect(sync.user, 'ledger-owner');
      expect(sync.loginEmail, 'personal@gmail.com');
      expect(sync.accounts.map((box) => box.email), [
        'personal@gmail.com',
        'work@gmail.com',
      ]);
      expect(secure, hasLength(2));
      reopened.paginate = true;
      reopened.pages.clear();
      await reopened.check(force: true, address: 'work@gmail.com');
      expect(reopened.pages, [null, 'page-two']);
      sync.wrong = true;
      await sync.check(connect: true, address: 'third@gmail.com');
      expect(sync.accounts, hasLength(2));
      expect(secure, hasLength(2));
      sync.wrong = false;
      sync.reads.clear();
      sync.fail = sync.loginEmail;
      await sync.check(force: true);
      expect(sync.reads, [sync.loginEmail, 'work@gmail.com']);
      expect(sync.accounts.first.issue, isNotNull);
      expect(sync.accounts.last.issue, isNull);
      await sync.manage(sync.accounts.first);
      sync.reads.clear();
      await sync.check(force: true);
      expect(sync.reads, ['work@gmail.com']);
      await sync.manage(sync.accounts.last, remove: true);
      expect(secure, hasLength(1));
      expect(sync.accounts.single.email, sync.loginEmail);
      sync.user = 'other';
      expect(sync.accounts, isEmpty);
      await sync.check(force: true);
      expect(sync.accounts, isEmpty);
      expect(sync.reads, ['work@gmail.com']);
    },
  );
}
