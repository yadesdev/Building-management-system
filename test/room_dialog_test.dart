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
    expect(find.text('Enter an office name or number.'), findsOneWidget);
    expect(savedOffice, isNull);

    final fields = find.byType(TextField);
    final area = fields.at(3);
    final rent = fields.at(4);
    await tester.enterText(fields.at(0), 'B-101');
    await tester.ensureVisible(area);
    await tester.enterText(area, '24abc');
    expect(tester.widget<TextField>(area).controller!.text, isEmpty);
    await tester.enterText(area, '0');
    await tester.pump();
    expect(find.text('Enter an area greater than zero.'), findsOneWidget);
    await tester.enterText(area, '24.5');

    await tester.ensureVisible(rent);
    await tester.enterText(rent, '5000.50');
    final vatSwitch = find.byType(SwitchListTile);
    await tester.ensureVisible(vatSwitch);
    await tester.tap(vatSwitch);
    await tester.pumpAndSettle();

    final vat = fields.at(5);
    await tester.ensureVisible(vat);
    await tester.enterText(vat, 'abc');
    expect(tester.widget<TextField>(vat).controller!.text, '15');
    await tester.enterText(vat, '.');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Enter a VAT rate of zero or more.'), findsOneWidget);
    expect(savedOffice, isNull);

    await tester.ensureVisible(vat);
    await tester.enterText(vat, '15.5');
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(savedOffice, containsPair('code', 'B-101'));
    expect(savedOffice, containsPair('area', 24.5));
    expect(savedOffice, containsPair('rent', 5000.50));
    expect(savedOffice, containsPair('vat_registered', true));
    expect(savedOffice, containsPair('vat_rate', 15.5));
    expect(tester.takeException(), isNull);
  });
}
