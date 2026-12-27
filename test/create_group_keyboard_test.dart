import 'package:expense_tracker/providers/split_provider.dart';
import 'package:expense_tracker/screens/split/create_group_screen.dart';
import 'package:expense_tracker/screens/split/widgets/split_group_cover.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final (width, scale) in [(307.0, 1.0), (360.0, 2.0)]) {
    testWidgets(
      'first letter keeps create group usable at $width, scale $scale',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 686);
        addTearDown(tester.view.reset);
        final provider = SplitProvider(autoFetch: false);
        await provider.setCurrentMemberName('Test');
        await tester.pumpWidget(
          ChangeNotifierProvider(
            create: (_) => provider,
            child: MaterialApp(
              builder:
                  (context, child) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(textScaler: TextScaler.linear(scale)),
                    child: child!,
                  ),
              home: const CreateGroupScreen(),
            ),
          ),
        );
        await tester.pump();
        final field = find.byType(TextFormField).first;
        await tester.tap(field);
        tester.view.viewInsets = const FakeViewPadding(bottom: 288);
        await tester.pumpAndSettle();
        for (final name in ['G', 'Goa', '', 'T']) {
          await tester.enterText(field, name);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(field.hitTestable(), findsOneWidget);
          expect(
            find.byType(SplitGroupCover),
            name.isEmpty ? findsNothing : findsOneWidget,
          );
          expect(
            tester
                .widget<EditableText>(find.byType(EditableText).first)
                .focusNode
                .hasFocus,
            isTrue,
          );
        }
        final member = find.byType(TextFormField).last;
        await tester.ensureVisible(member);
        await tester.enterText(member, 'Priya');
        await tester.pumpAndSettle();
        expect(find.text('T'), findsOneWidget);
        expect(find.text('Priya'), findsOneWidget);
      },
    );
  }
}
