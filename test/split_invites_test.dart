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
}
