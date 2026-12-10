import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:building_management_system/localization/app_localizations.dart';
import 'package:building_management_system/screens/help.dart';

void main() {
  for (final size in [const Size(320, 720), const Size(1280, 800)]) {
    testWidgets('help content and FAQ work at ${size.width} pixels', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        AppLocalizations(
          locale: const Locale('en'),
          onLocaleChanged: (_) {},
          child: const MaterialApp(home: Scaffold(body: HelpScreen())),
        ),
      );

      expect(find.text('Quick start tutorial'), findsOneWidget);
      final question = find.text('How do I add a room?');
      final answer = find.textContaining('Fill in the room details and save.');
      await tester.scrollUntilVisible(
        question,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(answer, findsNothing);
      await tester.tap(question);
      await tester.pumpAndSettle();
      expect(answer, findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('System maintenance guide'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('System maintenance guide'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('yades.dev@gmail.com'),
        300,
        scrollable: find.byType(Scrollable).first,
      );

      expect(find.text('+251 988 107 722'), findsOneWidget);
      expect(find.text('+251 956 309 313'), findsOneWidget);
      expect(find.text('yades.dev@gmail.com'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
