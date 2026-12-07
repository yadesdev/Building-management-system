import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:building_management_system/localization/app_localizations.dart';
import 'package:building_management_system/models/room.dart';
import 'package:building_management_system/screens/rooms.dart';

void main() {
  testWidgets('office list adapts to a narrow screen without overflow', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final room = Room(
      code: 'A-101',
      block: 'Block A',
      floor: 'Floor 1',
      area: 42,
      rent: 12000,
      vatRegistered: true,
      tenantName: 'Test Tenant',
      tenantEndDate: '2027-01-15',
    );

    await tester.pumpWidget(
      AppLocalizations(
        locale: const Locale('en'),
        onLocaleChanged: (_) {},
        child: MaterialApp(
          home: Scaffold(
            body: RoomsScreen(
              rooms: [room],
              searchQuery: '',
              onSearchChanged: (_) {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('A-101'), findsOneWidget);
    expect(find.text('Test Tenant'), findsOneWidget);
    expect(find.text('VAT'), findsOneWidget);
    expect(find.text('1800.00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
