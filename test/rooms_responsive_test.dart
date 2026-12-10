import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:building_management_system/bloc/room/room_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:building_management_system/localization/app_localizations.dart';
import 'package:building_management_system/models/room.dart';
import 'package:building_management_system/models/payment.dart';
import 'package:building_management_system/utils/date_helpers.dart';
import 'package:building_management_system/screens/rooms.dart';

void main() {
  for (final size in [
    const Size(320, 844),
    const Size(390, 844),
    const Size(680, 500),
    const Size(1280, 800),
  ]) {
    testWidgets('office list adapts to ${size.width}×${size.height}', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final covered = size.width == 390;
      final today = DateHelpers.today();
      final paidDate = DateHelpers.formatDate(today);
      final nextDue = DateHelpers.formatDate(DateHelpers.addMonths(today, 1));
      final room = Room(
        id: 1,
        code: 'A-101',
        block: 'Block A',
        floor: 'Floor 1',
        area: 42,
        rent: 12000,
        vatRegistered: true,
        tenantName: 'Test Tenant',
        tenantEndDate: '2027-01-15',
        nextPaymentDate: covered ? nextDue : '2026-12-10',
        lastPaidDate: covered ? paidDate : null,
      );

      await tester.pumpWidget(
        AppLocalizations(
          locale: const Locale('en'),
          onLocaleChanged: (_) {},
          child: MaterialApp(
            home: BlocProvider(
              create: (_) => RoomBloc(),
              child: Scaffold(
                body: RoomsScreen(
                  rooms: [room],
                  paymentHistory: [
                    if (covered)
                      Payment(
                        roomId: room.id!,
                        tenantName: room.tenantName!,
                        amount: room.rent,
                        paidDate: paidDate,
                      ),
                  ],
                  searchQuery: '',
                  onSearchChanged: (_) {},
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('A-101'), findsOneWidget);
      expect(find.text('Test Tenant'), findsOneWidget);
      expect(find.textContaining('VAT'), findsWidgets);
      expect(find.textContaining('1800.00'), findsOneWidget);
      expect(find.text('Paid'), covered ? findsNothing : findsOneWidget);
      expect(find.text('Not paid'), covered ? findsNothing : findsOneWidget);
      expect(
        find.text('Rent paid until $nextDue'),
        covered ? findsOneWidget : findsNothing,
      );
      expect(find.byTooltip('Payment history'), findsOneWidget);
      if (covered) {
        final history = find.byTooltip('Payment history');
        await tester.ensureVisible(history);
        await tester.pumpAndSettle();
        await tester.tap(history);
        await tester.pumpAndSettle();
        expect(find.text('Payment history (0)').hitTestable(), findsOneWidget);
      }
      if (size.width == 1280) {
        await tester.tap(find.text('Not paid'));
        await tester.pumpAndSettle();
        expect(find.text('A-101 · Not paid'), findsOneWidget);
        expect(find.text('Rent due · 2026-12-10'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byTooltip(
            MaterialLocalizations.of(tester.element(find.byType(RoomsScreen)))
                .showMenuTooltip,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Import Excel'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
