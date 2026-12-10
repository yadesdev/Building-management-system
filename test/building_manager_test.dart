import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:building_management_system/bloc/room/room_bloc.dart';
import 'package:building_management_system/bloc/room/room_event.dart';
import 'package:building_management_system/bloc/room/room_state.dart';
import 'package:building_management_system/database/store.dart';
import 'package:building_management_system/models/payment.dart';
import 'package:building_management_system/models/room.dart';
import 'package:building_management_system/screens/dashboard.dart';
import 'package:building_management_system/screens/rooms.dart';
import 'package:building_management_system/services/local_file_service.dart';
import 'package:building_management_system/services/report_pdf_service.dart';
import 'package:building_management_system/services/spreadsheet_service.dart';
import 'package:building_management_system/utils/date_helpers.dart';
import 'package:building_management_system/widgets/document_viewer_dialog.dart';
import 'package:building_management_system/widgets/room_detail_dialog.dart';
import 'package:building_management_system/widgets/room_dialog.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  SharedPreferences.setMockInitialValues({});

  group('DateHelpers', () {
    test('addMonths handles 3-month, 6-month, and month-end clamping', () {
      expect(
        DateHelpers.formatDate(DateHelpers.addMonths(DateTime(2026, 12, 7), 3)),
        '2027-03-07',
      );
      expect(
        DateHelpers.formatDate(DateHelpers.addMonths(DateTime(2026, 12, 7), 6)),
        '2027-06-07',
      );
      expect(
        DateHelpers.formatDate(DateHelpers.addMonths(DateTime(2026, 1, 31), 1)),
        '2026-02-28',
      );
    });
  });

  group('Room expiry and overdue logic', () {
    final now = DateTime(2026, 12, 7);

    test('detects expired agreement, expiring soon, and overdue payments', () {
      final expiredRoom = Room(
        id: 1,
        code: '101',
        block: 'Block A',
        floor: 'Floor 1',
        area: 45,
        rent: 500,
        tenantName: 'Alice',
        tenantStartDate: '2026-09-01',
        tenantEndDate: '2026-12-01',
        durationMonths: 3,
        nextPaymentDate: '2026-12-10',
      );
      expect(expiredRoom.isAgreementExpired(now), isTrue);
      expect(expiredRoom.isPaymentOverdue(now), isFalse);
      expect(expiredRoom.totalContractValue, 1500);

      final expiringAndOverdue = Room(
        id: 2,
        code: '102',
        block: 'Block A',
        floor: 'Floor 1',
        area: 50,
        rent: 600,
        tenantName: 'Bob',
        tenantStartDate: '2026-06-20',
        tenantEndDate: '2026-12-20',
        durationMonths: 6,
        nextPaymentDate: '2026-12-02',
      );
      expect(expiringAndOverdue.isAgreementExpired(now), isFalse);
      expect(expiringAndOverdue.isAgreementExpiringSoon(now: now), isTrue);
      expect(expiringAndOverdue.isPaymentOverdue(now), isTrue);
      expect(expiringAndOverdue.daysOverduePayment(now), 5);
      expect(expiringAndOverdue.totalContractValue, 3600);

      final alerts = buildRoomAlerts([
        expiredRoom,
        expiringAndOverdue,
      ], now: now);
      expect(alerts.length, 3);
      expect(
        alerts.any((a) => a.type == 'expired' && a.message.contains('101')),
        isTrue,
      );
      expect(
        alerts.any((a) => a.type == 'expiring' && a.message.contains('102')),
        isTrue,
      );
      expect(
        alerts.any((a) => a.type == 'overdue' && a.message.contains('102')),
        isTrue,
      );
      expect(alerts.every((alert) => !alert.message.contains('(')), isTrue);
      expect(alerts.every((alert) => !alert.message.contains(')')), isTrue);
    });
  });

  group('ReportPdfService PDF & CSV export', () {
    test(
      'generates valid room 3-month PDF, general building PDF, and CSV',
      () async {
        final now = DateTime(2026, 12, 7);
        final room = Room(
          id: 1,
          code: '101',
          block: 'Block A',
          floor: 'Floor 1',
          area: 45,
          rent: 500,
          tenantName: 'Alice',
          tenantPhone: '0911000111',
          tenantStartDate: '2026-09-07',
          tenantEndDate: '2026-12-07',
          durationMonths: 3,
          nextPaymentDate: '2026-12-07',
        );
        final payments = [
          Payment(
            id: 1,
            roomId: 1,
            tenantName: 'Alice',
            amount: 500,
            paidDate: '2026-10-07',
            periodMonths: 1,
            notes: 'October rent',
          ),
          Payment(
            id: 2,
            roomId: 1,
            tenantName: 'Alice',
            amount: 500,
            paidDate: '2026-05-07',
            periodMonths: 1,
            notes: 'Older payment',
          ),
        ];

        final filtered3m = ReportPdfService.filterPaymentsByMonths(
          payments,
          3,
          now,
        );
        expect(filtered3m.length, 1);
        expect(filtered3m.first.notes, 'October rent');

        final roomPdf = await ReportPdfService.buildRoomReportPdf(
          room,
          payments,
          filterMonths: 3,
          now: now,
        );
        expect(roomPdf.length, greaterThan(500));
        expect(String.fromCharCodes(roomPdf.take(4)), '%PDF');

        final buildingPdf = await ReportPdfService.buildBuildingReportPdf(
          [room],
          payments,
          now: now,
        );
        expect(buildingPdf.length, greaterThan(500));
        expect(String.fromCharCodes(buildingPdf.take(4)), '%PDF');

        final csv = ReportPdfService.buildBuildingCsv([room], now);
        expect(csv, contains('"101"'));
        expect(csv, contains('"Alice"'));
      },
    );

    test(
      'general report paginates long office and payment lists on A4',
      () async {
        final rooms = List.generate(
          70,
          (i) => Room(
            id: i + 1,
            code: 'A-${100 + i}',
            block: 'Block Alpha',
            floor: 'Floor 2',
            area: 65,
            rent: 2800,
            tenantName: 'Tenant ${i + 1}',
            tenantEndDate: '2026-12-31',
            nextPaymentDate: '2026-12-10',
            durationMonths: 3,
          ),
        );
        final payments = [
          for (final room in rooms)
            Payment(
              roomId: room.id!,
              tenantName: room.tenantName!,
              amount: 2800,
              paidDate: '2026-12-10',
              notes: 'Monthly rent payment',
            ),
          Payment(
            roomId: 1,
            tenantName: 'Tenant 1',
            amount: 2800,
            paidDate: '2026-12-10',
            isPaid: false,
          ),
        ];

        final date = DateTime(2026, 12, 10);
        final report = await ReportPdfService.buildBuildingReportPdf(
          rooms,
          payments,
          filterMonths: 3,
          now: date,
        );
        final structure = latin1.decode(report);
        expect(structure, startsWith('%PDF'));
        expect(
          RegExp(r'/Type\s*/Page\b').allMatches(structure).length,
          greaterThan(2),
        );
        expect(
          structure,
          matches(RegExp(r'/MediaBox\s*\[0 0 595\.[0-9]+ 841\.[0-9]+\]')),
        );
        expect(
          ReportPdfService.filterPaymentsByMonths(payments, 3, date).length,
          rooms.length,
        );
      },
    );

    test(
      'embeds attached office and tenant ID images in the room PDF',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'room_report_images',
        );
        addTearDown(() => tempDir.delete(recursive: true));
        final imageBytes = base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADUlEQVR4nGP4z8DwHwAFAAH/iZk9HQAAAABJRU5ErkJggg==',
        );
        final officeImage = File('${tempDir.path}/office.png');
        final tenantIdImage = File('${tempDir.path}/tenant-id.png');
        await officeImage.writeAsBytes(imageBytes);
        await tenantIdImage.writeAsBytes(imageBytes);

        final pdf = await ReportPdfService.buildRoomReportPdf(
          Room(
            code: '101',
            block: 'Block A',
            floor: 'Floor 1',
            area: 45,
            rent: 500,
            status: 'Occupied',
            tenantName: 'Alice',
            imagePath: officeImage.path,
            identityPath: tenantIdImage.path,
          ),
          const [],
        );

        final pdfContent = latin1.decode(pdf);
        expect(pdfContent, contains('/Subtype/Image'));
        expect(
          pdfContent.split('/Subtype/Image').length - 1,
          greaterThanOrEqualTo(2),
        );
      },
    );
  });

  group('Store SQLite operations', () {
    setUp(() async {
      await Store.open(customPath: inMemoryDatabasePath);
      await Store.clearAllRooms();
    });

    test('starts with clear empty room list and supports add, tenant, payment, clear', () async {
      expect(await Store.rooms(), isEmpty);

      final roomId = await Store.insertRoom(
        Room(
          code: '301',
          block: 'Block C',
          floor: 'Floor 3',
          area: 55,
          rent: 800,
        ),
      );

      var list = await Store.rooms();
      expect(list.length, 1);
      expect(list.first.isOccupied, isFalse);

      await Store.upsertTenant(roomId, {
        'name': 'Charlie',
        'phone': '0911223344',
        'email': 'charlie@example.com',
        'id_number': 'ID-99',
        'start_date': '2026-12-01',
        'end_date': '2027-03-01',
        'duration_months': 3,
        'next_payment_date': '2026-12-05',
        'last_paid_date': '2026-12-01',
        'agreement_path': '/tmp/agreement.pdf',
        'identity_path': '/tmp/id.png',
        'notes': '3 month agreement',
        'rent': 800.0,
      });

      list = await Store.rooms();
      expect(list.first.isOccupied, isTrue);
      expect(list.first.durationMonths, 3);
      expect(list.first.agreementPath, '/tmp/agreement.pdf');

      await Store.recordPayment(
        roomId: roomId,
        tenantName: 'Charlie',
        amount: 800,
        paidDate: '2026-12-07',
        periodMonths: 1,
        nextPaymentDate: '2027-01-05',
      );

      list = await Store.rooms();
      expect(list.first.nextPaymentDate, '2027-01-05');
      expect((await Store.paymentsForRoom(roomId)).length, 1);

      await Store.clearAllRooms();
      expect(await Store.rooms(), isEmpty);
    });
  });

  test(
    'Excel imports offices once and preserves customer names and edits',
    () async {
      await Store.open(customPath: inMemoryDatabasePath);
      addTearDown(Store.db.close);
      final bloc = RoomBloc();
      addTearDown(bloc.close);
      expect(await Store.rooms(), isEmpty);

      final bytes = SpreadsheetService.exportXlsx([
        Room(
          code: 'A-101',
          block: 'A',
          floor: '1',
          area: 24.5,
          rent: 5000.25,
          tenantName: 'ሀና',
          tenantPhone: '0911000000',
          tenantAlternatePhone: '+251911000001',
          tenantEmail: 'hana@example.com',
          tenantStartDate: '2026-01-01',
          tenantEndDate: '2026-04-01',
          nextPaymentDate: '2026-02-01',
        ),
        Room(code: 'a-101', block: 'A', floor: '1', area: 24, rent: 8000),
        Room(code: 'A-102', block: 'A', floor: '1', area: 28, rent: 6000),
      ]);
      final worksheet = ZipDecoder()
          .decodeBytes(bytes)
          .files
          .firstWhere((entry) => entry.name == 'xl/worksheets/sheet1.xml');
      final xml = utf8.decode(worksheet.content);
      expect(xml, contains('Lease Start'));
      expect(xml, contains('Lease End'));
      expect(xml, contains('Next Payment Due'));
      expect(xml, contains('2026-02-01'));
      final rows = await SpreadsheetService.readFile('offices.xlsx', bytes);
      final rooms = [
        for (final row in rows)
          Room(
            code: row.name,
            block: row.block,
            floor: row.floor,
            area: row.area,
            rent: row.rent,
            tenantName: row.tenantName,
            tenantPhone: row.tenantPhone,
            tenantAlternatePhone: row.tenantAlternatePhone,
            tenantEmail: row.tenantEmail,
          ),
      ];

      Future<RoomsImported> import() async {
        final result = bloc.stream.firstWhere(
          (state) => state is RoomsImported,
        );
        final loaded = bloc.stream.firstWhere((state) => state is RoomLoaded);
        bloc.add(RoomImport(rooms));
        final imported = await result as RoomsImported;
        await loaded;
        return imported;
      }

      expect(await import(), const RoomsImported(added: 2, skipped: 1));
      final [occupied, vacant] = await Store.rooms();
      expect(occupied.tenantName, 'ሀና');
      expect(occupied.tenantPhone, '0911000000');
      expect(occupied.tenantAlternatePhone, '+251911000001');
      expect(occupied.tenantEmail, 'hana@example.com');
      expect(occupied.area, 24.5);
      expect(occupied.rent, 5000.25);
      expect(vacant.isOccupied, isFalse);

      await Store.upsertTenant(occupied.id!, {
        'name': 'Updated name',
        'rent': 7000.0,
      });
      expect(await import(), const RoomsImported(added: 0, skipped: 3));
      final saved = await Store.rooms();
      expect(saved, hasLength(2));
      expect(saved.first.id, occupied.id);
      expect(saved.first.tenantName, 'Updated name');
      expect(saved.first.rent, 7000);
      final reexport = await SpreadsheetService.readFile(
        'offices.xlsx',
        SpreadsheetService.exportXlsx(saved),
      );
      expect(reexport.first.tenantName, 'Updated name');
      expect(reexport.first.tenantPhone, '0911000000');
      expect(reexport.first.tenantAlternatePhone, '+251911000001');
      expect(reexport.first.tenantEmail, 'hana@example.com');
      expect(reexport.last.tenantName, isNull);
    },
  );

  test('incomplete office spreadsheet keeps missing fields through edits and export', () async {
    await Store.open(customPath: inMemoryDatabasePath);
    addTearDown(Store.db.close);

    final bytes = SpreadsheetService.exportXlsx([
      Room(
        code: 'A-103',
        block: '',
        floor: '',
        area: null,
        rent: null,
        tenantName: 'Hana',
      ),
    ]);
    final row = (await SpreadsheetService.readFile(
      'offices.xlsx',
      bytes,
    )).single;
    expect(row.block, isEmpty);
    expect(row.floor, isEmpty);
    expect(row.area, isNull);
    expect(row.rent, isNull);
    expect(row.tenantName, 'Hana');

    final imported = Room(
      code: row.name,
      block: row.block,
      floor: row.floor,
      area: row.area,
      rent: row.rent,
      tenantName: row.tenantName,
    );
    expect(await Store.importRooms([imported]), (added: 1, incomplete: 1));
    final office = (await Store.rooms()).single;
    expect(office.rentValue, isNull);
    expect(office.areaValue, isNull);
    await Store.updateRoom(
      office.id!,
      Room(code: office.code, block: 'A', floor: '', area: 28.5, rent: null),
    );
    expect(await Store.importRooms([imported]), (added: 0, incomplete: 0));
    final updated = (await Store.rooms()).single;
    expect(updated.block, 'A');
    expect(updated.areaValue, 28.5);
    expect(updated.rentValue, isNull);
    expect(updated.tenantName, 'Hana');
    final exported = await SpreadsheetService.readFile(
      'offices.xlsx',
      SpreadsheetService.exportXlsx([updated]),
    );
    expect(exported.single.rent, isNull);
    expect(
      (await SpreadsheetService.readFile(
        'minimal.csv',
        utf8.encode('Office No.\nA-104\n'),
      )).single.area,
      isNull,
    );
  });

  group('UI Widget tests', () {
    testWidgets(
      'Dashboard renders KPIs, analytics, print button, and notifier alerts',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final today = DateHelpers.today();
        final expiredRoom = Room(
          id: 1,
          code: 'R-101',
          block: 'Block A',
          floor: 'Floor 1',
          area: 40,
          rent: 500,
          tenantName: 'Test Tenant',
          tenantStartDate: DateHelpers.formatDate(
            DateHelpers.addMonths(today, -3),
          ),
          tenantEndDate: DateHelpers.formatDate(
            today.subtract(const Duration(days: 2)),
          ),
          durationMonths: 3,
          nextPaymentDate: DateHelpers.formatDate(
            today.subtract(const Duration(days: 1)),
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider(
              create: (_) => RoomBloc(),
              child: Scaffold(body: DashboardScreen(rooms: [expiredRoom])),
            ),
          ),
        );

        expect(find.text('Building overview & analytics'), findsOneWidget);
        expect(find.text('Print / Export Report'), findsOneWidget);
        expect(find.text('Rooms rented'), findsOneWidget);
        expect(find.text('Total monthly price'), findsOneWidget);
        expect(find.textContaining('Notifier Alerts'), findsOneWidget);
        expect(find.text('AGREEMENT EXPIRED'), findsOneWidget);
        expect(find.text('PAYMENT OVERDUE'), findsOneWidget);
      },
    );

    testWidgets(
      'RoomsScreen opens right-side form on Add space and right-side detail on click',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final room = Room(
          id: 10,
          code: '205',
          block: 'Block B',
          floor: 'Floor 2',
          area: 60,
          rent: 900,
          tenantName: 'Dana',
          tenantStartDate: '2026-10-01',
          tenantEndDate: '2027-04-01',
          durationMonths: 6,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider(
              create: (_) => RoomBloc(),
              child: Scaffold(
                body: RoomsScreen(
                  rooms: [room],
                  searchQuery: '',
                  onSearchChanged: (_) {},
                ),
              ),
            ),
          ),
        );

        // Tap Add space -> right-side slide form
        await tester.tap(find.text('Add office'));
        await tester.pumpAndSettle();
        expect(find.byType(RoomDialog), findsOneWidget);
        expect(find.text('Add Rental Office'), findsOneWidget);

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        // Tap Room 205 -> right-side detail panel
        await tester.tap(find.text('205'));
        await tester.pumpAndSettle();

        expect(find.byType(RoomDetailDialog), findsOneWidget);
        expect(find.text('Office 205'), findsOneWidget);
        expect(find.text('Report / PDF'), findsWidgets);
        await tester.tap(find.widgetWithText(Tab, 'Payments'));
        await tester.pumpAndSettle();
        expect(find.text('3-Mo Report / PDF'), findsOneWidget);
        await tester.tap(find.widgetWithText(Tab, 'Files'));
        await tester.pumpAndSettle();
        expect(find.text('Files & Images (Offline)'), findsOneWidget);
      },
    );

    testWidgets(
      'LocalFileService detects offline PDF/text and DocumentViewerDialog renders local text file',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final tmpDir = Directory.systemTemp.createTempSync('bms_doc_test_');
        addTearDown(() => tmpDir.deleteSync(recursive: true));

        final pdfNoExt = File('${tmpDir.path}/contract_file');
        pdfNoExt.writeAsStringSync('%PDF-1.4\n1 0 obj\n<<>>\nendobj\n');
        expect(LocalFileService.isPdfPath(pdfNoExt.path), isTrue);

        final txtFile = File('${tmpDir.path}/lease_notes.txt');
        txtFile.writeAsStringSync(
          'Signed offline lease agreement for Room 101',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DocumentViewerDialog(
                title: 'Rental Agreement',
                filePath: txtFile.path,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Rental Agreement'), findsOneWidget);
        expect(
          find.text('Signed offline lease agreement for Room 101'),
          findsOneWidget,
        );
      },
    );
  });
}
