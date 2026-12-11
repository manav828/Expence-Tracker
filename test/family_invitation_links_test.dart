import 'dart:convert';

import 'package:expense_tracker/screens/family_invitations_screen.dart';
import 'package:expense_tracker/services/family_invite_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const token = '00000000-0000-4000-8000-000000000001';

  test(
    'accepts the Android invite and keeps existing web links valid',
    () async {
      SharedPreferences.setMockInitialValues({});
      final uri = FamilyInviteLinks.shareUri(token);
      expect(FamilyInviteLinks.isAndroidAppLink(uri), isTrue);
      expect(
        FamilyInviteLinks.isAndroidAppLink(uri.replace(host: 'example.test')),
        isFalse,
      );
      expect(FamilyInviteLinks.tokenFrom(uri), token);
      expect(
        parseFamilyInviteToken(
          'https://www.expencircle.com/app/?familyInvite=$token',
        ),
        token,
      );
      expect(
        parseFamilyInviteToken(
          'https://www.expencircle.com/family-invite/invalid',
        ),
        isNull,
      );

      await FamilyInviteLinks.remember(uri);
      FamilyInviteLinks.pending.value = null;
      await FamilyInviteLinks.restore();
      expect(FamilyInviteLinks.pending.value, token);
      await FamilyInviteLinks.clear(token);
      await FamilyInviteLinks.restore();
      expect(FamilyInviteLinks.pending.value, isNull);
    },
  );

  testWidgets('loads a new join request while the owner stays on screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(410, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    SharedPreferences.setMockInitialValues({});
    var requests = <Map<String, String>>[];
    var statusReads = 0;
    await tester.runAsync(() async {
      await Supabase.initialize(
        url: 'https://test.invalid',
        publishableKey: 'test',
        debug: false,
        authOptions: const FlutterAuthClientOptions(
          autoRefreshToken: false,
          detectSessionInUri: false,
          localStorage: EmptyLocalStorage(),
        ),
        httpClient: MockClient((request) async {
          expect(jsonDecode(request.body), {'action': 'status'});
          statusReads++;
          return http.Response(
            jsonEncode({
              'active': true,
              'token': token,
              'seats': [{'assigned': false}],
              'requests': requests,
            }),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
    });
    addTearDown(() => Supabase.instance.dispose());

    await tester.pumpWidget(const MaterialApp(home: FamilyInvitationsScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Share link'), findsOneWidget);
    expect(find.text('Copy link'), findsOneWidget);
    expect(find.text(FamilyInviteLinks.shareUri(token).toString()), findsNothing);
    expect(find.text('Available seat'), findsNothing);
    expect(
      find.text('No pending requests'),
      findsOneWidget,
      reason:
          'Status reads: $statusReads. Visible text: ${tester.widgetList<Text>(find.byType(Text)).map((text) => text.data).join(', ')}',
    );
    expect(statusReads, 1);

    requests = [
      {'id': token, 'name': 'New member', 'contact': 'member@example.test'},
    ];
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    await tester.pump();
    await tester.pumpAndSettle();
    expect(
      find.text('New member'),
      findsOneWidget,
      reason:
          'Status reads: $statusReads, app: ${tester.binding.lifecycleState}, route current: ${ModalRoute.isCurrentOf(tester.element(find.byType(FamilyInvitationsScreen)))}',
    );
    expect(statusReads, 2);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 6));
    expect(statusReads, 2);
  });
}
