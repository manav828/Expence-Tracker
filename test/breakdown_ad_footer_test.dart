import 'dart:convert';

import 'package:expense_tracker/widgets/breakdown_ad_footer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final requests = <String>[];

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    final supabase = await Supabase.initialize(
      url: 'https://test.invalid',
      publishableKey: 'test',
      debug: false,
      authOptions: FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
        localStorage: EmptyLocalStorage(),
      ),
      httpClient: MockClient((request) async {
        if (request.url.path.endsWith('/token')) {
          return http.Response(
            jsonEncode({
              'access_token': 'test-session',
              'token_type': 'bearer',
              'user': {'id': 'sample-reader', 'aud': 'authenticated'},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        expect(request.url.path, '/rest/v1/rpc/breakdown_ad_slot');
        requests.add(request.body);
        return http.Response(
          'false',
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await supabase.client.auth.signInWithPassword(
      email: 'reader@example.test',
      password: 'fixture',
    );
  });
  tearDownAll(() => Supabase.instance.dispose());
  setUp(requests.clear);

  Future<void> render(WidgetTester tester, double height) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.only(bottom: 80),
            children: [
              Column(
                children: [SizedBox(height: height), const BreakdownAdFooter()],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'a short report cannot trigger a check even when its padding scrolls',
    (tester) async {
      await render(tester, 580);
      await tester.drag(find.byType(ListView), const Offset(0, -250));
      await tester.pumpAndSettle();
      expect(requests, isEmpty);
      expect(find.text('Sponsored'), findsNothing);
    },
  );

  testWidgets(
    'checks once at the end of a long report and leaves zero space when denied',
    (tester) async {
      await render(tester, 1600);
      expect(requests, isEmpty);
      await tester.drag(find.byType(ListView), const Offset(0, -180));
      await tester.pumpAndSettle();
      expect(requests, isEmpty);
      await tester.drag(find.byType(ListView), const Offset(0, -1700));
      await tester.pumpAndSettle();
      expect(requests.map(jsonDecode), [
        {'reserve': false},
      ]);
      expect(tester.getSize(find.byType(BreakdownAdFooter)).height, 0);
      await tester.drag(find.byType(ListView), const Offset(0, 200));
      await tester.drag(find.byType(ListView), const Offset(0, -220));
      await tester.pumpAndSettle();
      expect(requests, hasLength(1));
    },
  );
}
