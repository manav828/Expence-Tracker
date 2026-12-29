import 'dart:convert';
import 'dart:io';

import 'package:expense_tracker/providers/split_provider.dart';
import 'package:expense_tracker/screens/split/join_group_screen.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:expense_tracker/services/split_invites.dart';
import 'package:flutter_test/flutter_test.dart';

class _Members extends SplitProvider {
  _Members() : super(autoFetch: false);
  @override
  String? get currentMemberName => 'Guest';
}

void main() {
  testWidgets('show group and inviter and clear both when code changes', (
    t,
  ) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ChangeNotifierProvider<SplitProvider>(
        create: (_) => _Members(),
        child: const MaterialApp(
          home: JoinGroupScreen(
            prefilledCode: 'Z123ABCD',
            preview: SplitInvite('Goa Trip', 'Z123ABCD', 'Dev', 'Ria'),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Goa Trip'), findsOneWidget);
    expect(find.text('Invited by Ria'), findsOneWidget);
    expect(
      t.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
      isNotNull,
    );
    await t.enterText(find.byType(TextField).first, '123');
    await t.pump();
    expect(find.text('Goa Trip'), findsNothing);
    expect(find.text('Invited by Ria'), findsNothing);
    expect(
      t.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
      isNull,
    );
  });

  test('only accept exact Split invite links on the app domain', () {
    String? parse(String link) => SplitInvite.nativeCode(Uri.parse(link));
    expect(parse('https://www.expencircle.com/join/z123abcd'), 'Z123ABCD');
    expect(parse('https://www.expencircle.com/join/z123abcd/'), 'Z123ABCD');
    for (final link in [
      'https://other.example/join/12345678',
      'http://www.expencircle.com/join/12345678',
      'https://www.expencircle.com/join/1234',
      'https://www.expencircle.com/join/12345678/more',
      'https://www.expencircle.com/family-invite/12345678',
      'https://www.expencircle.com/app/?code=12345678',
    ]) {
      expect(parse(link), isNull);
    }
  });
  test('never attribute a generic code to the creator as sender', () {
    expect(
      const SplitInvite('Goa', '12345678', 'Dev', 'Ria').byline,
      'Invited by Ria',
    );
    expect(
      const SplitInvite('Goa', '12345678', 'Dev', null).byline,
      contains('Sender unavailable'),
    );
  });

  test('assetlinks.json includes Play signing, upload, and debug SHA-256 fingerprints', () {
    final jsonList = jsonDecode(
      File('web/.well-known/assetlinks.json').readAsStringSync(),
    ) as List<dynamic>;
    final target = (jsonList.first as Map<String, dynamic>)['target'] as Map<String, dynamic>;
    final fingerprints = List<String>.from(target['sha256_cert_fingerprints'] as List);
    expect(target['package_name'], 'com.manav.expense.expense_tracker');
    expect(
      fingerprints,
      containsAll([
        '68:38:C1:C4:99:85:94:B6:5B:FC:63:6E:7C:0D:E0:39:38:E8:B3:CD:46:E7:AA:E3:35:1F:49:4D:DD:2B:50:53',
        '8E:4C:82:EE:C0:90:8F:5A:21:74:E0:34:45:D2:6C:2F:DF:89:54:FE:94:D0:A8:CB:1B:2A:93:34:F6:B3:0F:FF',
        '68:B6:39:DC:D9:E0:91:9D:6E:8D:FD:F7:16:1D:A5:B4:E9:27:8F:F8:2F:09:0D:E8:7B:33:62:15:F0:A5:E9:BC',
        '94:0E:87:FE:DD:92:31:12:08:A9:2F:10:6F:6F:97:AD:62:FC:F7:BC:BB:25:A1:EB:3D:65:90:30:87:2C:32:80',
        'C1:24:15:5D:A6:37:12:B2:47:F0:F6:D5:6B:DF:41:24:3A:18:20:7F:EF:ED:42:FE:F5:66:7B:23:96:50:D6:C2',
      ]),
    );
  });
}
