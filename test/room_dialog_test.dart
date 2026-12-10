import 'package:building_management_system/localization/app_localizations.dart';
import 'package:building_management_system/widgets/room_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('narrow office sheet validates and saves through its footer', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    Map<String, Object?>? savedOffice;
    await tester.pumpWidget(
      AppLocalizations(
        locale: const Locale('en'),
        onLocaleChanged: (_) {},
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  savedOffice = await RoomDialog.show(context);
                },
                child: const Text('Open office form'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open office form'));
    await tester.pumpAndSettle();

    final save = find.widgetWithText(FilledButton, 'Save office');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(
      find.text('Enter a valid office name, positive area, and monthly rent.'),
      findsOneWidget,
    );
    expect(savedOffice, isNull);

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'B-101');
    await tester.enterText(fields.at(3), '24.5');
    await tester.ensureVisible(fields.at(4));
    await tester.enterText(fields.at(4), '5000');
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(savedOffice, containsPair('code', 'B-101'));
    expect(savedOffice, containsPair('area', 24.5));
    expect(savedOffice, containsPair('rent', 5000.0));
    expect(tester.takeException(), isNull);
  });
}
