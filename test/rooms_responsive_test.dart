import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:building_management_system/bloc/room/room_state.dart';
import 'package:building_management_system/database/store.dart';
import 'package:building_management_system/services/spreadsheet_service.dart';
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
  testWidgets(
    'importing an Excel selection adds a partial office to the database',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final directory = Directory.systemTemp.createTempSync('bms-import-test-');
      addTearDown(() => directory.deleteSync(recursive: true));
      final file = File('${directory.path}/Office list.XLSX');
      file.writeAsBytesSync(
        SpreadsheetService.exportXlsx([
          Room(code: 'B-102', block: '', floor: '', area: null, rent: null),
        ]),
      );
      await tester.runAsync(() async {
        await Store.open(customPath: inMemoryDatabasePath);
        addTearDown(Store.db.close);
      });
      final bloc = RoomBloc();

      final pickedFile = Completer<String>();
      const channel = MethodChannel('bms_et/export_file');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'selectSpreadsheet');
        return pickedFile.future;
      });

      final previousPlatform = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      try {
        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider.value(
              value: bloc,
              child: Scaffold(
                body: BlocBuilder<RoomBloc, RoomState>(
                  buildWhen: (_, state) => state is RoomLoaded,
                  builder: (context, state) => RoomsScreen(
                    rooms: state is RoomLoaded ? state.rooms : const [],
                    searchQuery: '',
                    onSearchChanged: (_) {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.byTooltip('Show menu'));
        await tester.pumpAndSettle();

        await tester.runAsync(() async {
          await tester.tap(find.text('Import Excel'));
          final progress = find.text('Choose a spreadsheet to import');
          final selectionDeadline = DateTime.now().add(
            const Duration(seconds: 3),
          );
          while (progress.evaluate().isEmpty &&
              DateTime.now().isBefore(selectionDeadline)) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
            await tester.pump();
          }
          expect(progress, findsOneWidget);
          expect(find.byType(LinearProgressIndicator), findsOneWidget);
          pickedFile.complete(file.path);
          final deadline = DateTime.now().add(const Duration(seconds: 3));
          while (find.text('B-102').evaluate().isEmpty &&
              DateTime.now().isBefore(deadline)) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
            await tester.pump();
          }
          final office = (await Store.rooms()).single;
          expect(office.code, 'B-102');
          expect(office.areaValue, isNull);
          expect(office.rentValue, isNull);
        });
        expect(find.text('B-102'), findsOneWidget);
        expect(
          find.text('Imported 1 offices. Skipped 0 duplicates.'),
          findsOneWidget,
        );
        expect(find.text('Offices needing details: 1'), findsOneWidget);
        expect(find.text('Needs details'), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsNothing);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(bloc.close);
        debugDefaultTargetPlatformOverride = previousPlatform;
        messenger.setMockMethodCallHandler(channel, null);
      }
    },
  );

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
      final overdueDate = DateHelpers.formatDate(
        today.subtract(const Duration(days: 1)),
      );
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
        nextPaymentDate: covered ? nextDue : overdueDate,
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
      expect(
        find.text('Paid · 1 month'),
        covered ? findsOneWidget : findsNothing,
      );
      expect(find.text('Overdue'), covered ? findsNothing : findsOneWidget);
      expect(
        find.text('Rent paid until $nextDue'),
        covered ? findsOneWidget : findsNothing,
      );
      final paymentMenu = find.byTooltip('Payment');
      expect(paymentMenu, findsOneWidget);
      if (size.width == 680) {
        final search = find.byType(TextField);
        final searchPosition = tester.getTopLeft(search);
        final scrollView = find.byType(SingleChildScrollView);
        final officePosition = tester.getTopLeft(find.text('A-101'));
        await tester.drag(scrollView, const Offset(0, -180));
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.text('A-101')).dy,
          lessThan(officePosition.dy),
        );
        expect(tester.getTopLeft(search), searchPosition);
      }
      if (covered) {
        await tester.ensureVisible(paymentMenu);
        await tester.pumpAndSettle();
        await tester.tap(paymentMenu);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Payment history'));
        await tester.pumpAndSettle();
        expect(find.text('Payment history (0)').hitTestable(), findsOneWidget);
      }
      if (size.width == 1280) {
        await tester.tap(paymentMenu);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Paid · 3 months'));
        await tester.pumpAndSettle();
        expect(find.text('3 months · 36000.00'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        await tester.tap(paymentMenu);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Not paid'));
        await tester.pumpAndSettle();
        expect(find.text('A-101 · Not paid'), findsOneWidget);
        expect(
          find.text('Rent due · $overdueDate').hitTestable(),
          findsOneWidget,
        );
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
