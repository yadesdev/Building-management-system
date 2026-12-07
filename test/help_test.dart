import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:building_management_system/localization/app_localizations.dart';
import 'package:building_management_system/screens/help.dart';

void main() {
  testWidgets('help page shows tutorial, maintenance, and support contacts', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      AppLocalizations(
        locale: const Locale('en'),
        onLocaleChanged: (_) {},
        child: const MaterialApp(home: Scaffold(body: HelpScreen())),
      ),
    );

    expect(find.text('Quick start tutorial'), findsOneWidget);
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
