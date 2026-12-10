import 'package:building_management_system/bloc/room/room_bloc.dart';
import 'package:building_management_system/bloc/room/room_state.dart';
import 'package:building_management_system/localization/app_localizations.dart';
import 'package:building_management_system/models/room.dart';
import 'package:building_management_system/models/payment.dart';
import 'package:building_management_system/widgets/room_detail_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (size, occupied) in [
    (const Size(320, 640), false),
    (const Size(390, 700), true),
    (const Size(1280, 800), true),
  ]) {
    testWidgets('office details reflow at ${size.width} pixels', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final room = Room(
        id: 1,
        code: 'A-101',
        block: 'Block A',
        floor: 'Floor 1',
        area: 42,
        rent: 12000,
        tenantId: occupied ? 1 : null,
        tenantName: occupied ? 'Test Tenant' : null,
        otherDocumentPaths: occupied
            ? [
                '/documents/passport.pdf',
                '/documents/license.jpg',
                '/documents/permit.pdf',
              ]
            : [],
        vatRegistered: true,
        roomNotes: 'Near the reception desk',
      );

      await tester.pumpWidget(
        AppLocalizations(
          locale: const Locale('en'),
          onLocaleChanged: (_) {},
          child: MaterialApp(
            home: BlocProvider<RoomBloc>(
              create: (_) => _LoadedRoomBloc(room),
              child: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => RoomDetailDialog.show(
                      context,
                      roomId: room.id!,
                      initialRoom: room,
                    ),
                    child: const Text('Open details'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open details'));
      await tester.pumpAndSettle();

      expect(find.text('Near the reception desk'), findsOneWidget);
      expect(find.text('Tenant & Lease'), findsNothing);
      expect(
        find.text(
          occupied ? 'Record Rent Payment' : 'Assign Tenant & Agreement',
        ),
        findsOneWidget,
      );

      Future<void> selectTab(String name) async {
        final tab = find.widgetWithText(Tab, name);
        await tester.ensureVisible(tab);
        await tester.pumpAndSettle();
        await tester.tap(tab);
        await tester.pumpAndSettle();
      }

      await selectTab('Customer');
      expect(find.text('Tenant & Lease'), findsOneWidget);
      expect(
        find.text(occupied ? 'Test Tenant' : 'Assign Tenant'),
        findsOneWidget,
      );

      await selectTab('Payments');
      expect(
        find.text('Payment history (${occupied ? 1 : 0})'),
        findsOneWidget,
      );
      if (occupied) {
        expect(find.text('Test Tenant'), findsOneWidget);
        expect(find.text('Paid · 12000.00 · 1 month'), findsOneWidget);
      }

      await selectTab('Files');
      expect(find.text('Files & Images (Offline)'), findsOneWidget);
      expect(find.text('No office photo attached'), findsOneWidget);

      final addDocument = find.text('Add other document');
      expect(addDocument, occupied ? findsOneWidget : findsNothing);
      if (occupied) {
        expect(find.text('passport.pdf'), findsOneWidget);
        expect(find.text('license.jpg'), findsOneWidget);
        expect(find.text('permit.pdf'), findsOneWidget);
      }

      await selectTab('Overview');
      final menu = find.byTooltip('Show menu');
      await tester.ensureVisible(menu);
      await tester.pumpAndSettle();
      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete office'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(RoomDetailDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

class _LoadedRoomBloc extends RoomBloc {
  _LoadedRoomBloc(Room room) {
    emit(
      RoomLoaded(
        [room],
        payments: [
          if (room.isOccupied)
            Payment(
              roomId: room.id!,
              tenantName: room.tenantName!,
              amount: 12000,
              paidDate: '2026-01-15',
            ),
        ],
      ),
    );
  }
}
