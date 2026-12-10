import 'package:building_management_system/bloc/room/room_bloc.dart';
import 'package:building_management_system/bloc/room/room_event.dart';
import 'package:building_management_system/localization/app_localizations.dart';
import 'package:building_management_system/screens/customers.dart';
import 'package:building_management_system/utils/date_helpers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:building_management_system/database/store.dart';
import 'package:building_management_system/models/room.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  test(
    'deleting assigned and unassigned customers keeps offices and payments',
    () async {
      await Store.open(customPath: inMemoryDatabasePath);
      addTearDown(Store.db.close);

      final officeId = await Store.insertRoom(
        Room(code: '101', block: 'A', floor: '1', area: 40, rent: 2500),
      );
      await Store.upsertTenant(officeId, {'name': 'Ada', 'rent': 2500.0});
      await Store.recordPayment(
        roomId: officeId,
        tenantName: 'Ada',
        amount: 2500,
        paidDate: '2026-01-01',
      );
      await Store.deleteCustomer((await Store.rooms()).single);

      final office = (await Store.rooms()).single;
      expect(office.isOccupied, isFalse);
      expect(office.rent, 2500);
      expect(await Store.allPayments(), hasLength(1));

      await Store.upsertTenant(officeId, {'name': 'Ben', 'rent': 2500.0});
      final assigned = (await Store.rooms()).single;
      await Store.changeCustomerAssignment(customer: assigned);
      await expectLater(Store.deleteCustomer(assigned), throwsStateError);
      await Store.deleteCustomer((await Store.unassignedCustomers()).single);
      expect(await Store.unassignedCustomers(), isEmpty);
    },
  );

  test(
    'reassignment and disconnection retain the customer and prior payments',
    () async {
      await Store.open(customPath: inMemoryDatabasePath);
      addTearDown(Store.db.close);

      Future<int> addOffice(String code) => Store.insertRoom(
        Room(code: code, block: 'A', floor: '1', area: 40, rent: 2500),
      );

      final first = await addOffice('101');
      final second = await addOffice('102');
      final occupied = await addOffice('103');
      const original = {
        'name': 'Ada',
        'phone': '555-0100',
        'alternate_phone': '555-0101',
        'start_date': '2026-01-01',
        'end_date': '2026-04-01',
        'identity_path': 'customer-id.pdf',
        'agreement_path': 'original-agreement.pdf',
        'rent': 2500.0,
      };
      await Store.upsertTenant(first, original);
      await Store.upsertTenant(occupied, {
        ...original,
        'name': 'Another customer',
      });
      final customer = (await Store.rooms()).first;
      expect(customer.tenantAlternatePhone, '555-0101');
      await Store.addTenantDocuments(
        tenantId: customer.tenantId!,
        paths: ['license.pdf'],
      );
      await Store.recordPayment(
        roomId: first,
        tenantName: 'Ada',
        amount: 2500,
        paidDate: '2026-01-01',
      );

      const agreement = {
        'name': 'Ada',
        'phone': '555-0100',
        'start_date': '2026-04-01',
        'end_date': '2026-07-01',
        'duration_months': 3,
        'identity_path': 'customer-id.pdf',
        'agreement_path': 'new-agreement.pdf',
        'rent': 2600.0,
      };

      await expectLater(
        Store.changeCustomerAssignment(
          customer: customer,
          targetRoomId: occupied,
          agreement: agreement,
        ),
        throwsStateError,
      );
      expect((await Store.rooms()).first.isOccupied, isTrue);

      await Store.changeCustomerAssignment(
        customer: customer,
        targetRoomId: second,
        agreement: agreement,
      );
      final offices = await Store.rooms();
      expect(offices.first.isOccupied, isFalse);
      final moved = offices[1];
      expect(moved.tenantId, customer.tenantId);
      expect(moved.tenantEndDate, '2026-07-01');
      expect(moved.rent, 2600);
      expect(moved.lastPaidDate, isNull);
      expect(moved.otherDocumentPaths, [
        'license.pdf',
        'original-agreement.pdf',
      ]);
      expect((await Store.paymentsForRoom(first)).single.amount, 2500);
      expect(await Store.paymentsForRoom(second), isEmpty);

      await Store.changeCustomerAssignment(customer: moved);
      final unassigned = (await Store.unassignedCustomers()).single;
      expect(unassigned.tenantAlternatePhone, '555-0101');
      expect(unassigned.tenantId, customer.tenantId);
      expect(unassigned.tenantPhone, '555-0100');
      expect(unassigned.id, isNull);
      expect(unassigned.otherDocumentPaths, contains('new-agreement.pdf'));
      expect((await Store.rooms())[1].isOccupied, isFalse);
      await Store.changeCustomerAssignment(
        customer: unassigned,
        targetRoomId: first,
        agreement: agreement,
      );
      expect(await Store.unassignedCustomers(), isEmpty);
      expect((await Store.rooms()).first.tenantId, customer.tenantId);
    },
  );

  for (final language in AppLocalizations.supportedLanguages) {
    testWidgets(
      'customer reassignment is localized in ${language.locale.languageCode}',
      (tester) async {
        final strings = AppLocalizations(
          locale: language.locale,
          onLocaleChanged: (_) {},
          child: const SizedBox.shrink(),
        );
        await tester.binding.setSurfaceSize(const Size(320, 700));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.runAsync(() async {
          await Store.open(customPath: inMemoryDatabasePath);
          addTearDown(Store.db.close);
          for (final code in ['101', '102']) {
            final roomId = await Store.insertRoom(
              Room(code: code, block: 'A', floor: '1', area: 40, rent: 2500),
            );
            if (code == '101') {
              await Store.upsertTenant(roomId, {
                'name': 'Ada Lovelace',
                'alternate_phone': '555-0198',
                'email': 'ada@example.com',
                'next_payment_date': DateHelpers.formatDate(
                  DateHelpers.today().subtract(const Duration(days: 1)),
                ),
                'start_date': '2026-01-01',
                'end_date': '2026-04-01',
                'rent': 2500.0,
              });
            }
          }

          await tester.pumpWidget(
            AppLocalizations(
              locale: language.locale,
              onLocaleChanged: (_) {},
              child: MaterialApp(
                home: BlocProvider(
                  create: (_) => RoomBloc(),
                  child: const Scaffold(body: CustomersScreen()),
                ),
              ),
            ),
          );
          final deadline = DateTime.now().add(const Duration(seconds: 3));
          while (find.text('Ada Lovelace').evaluate().isEmpty &&
              DateTime.now().isBefore(deadline)) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
            await tester.pump();
          }
          expect(find.text('Ada Lovelace'), findsOneWidget);

          if (language.locale.languageCode == 'en') {
            expect(find.text('In progress'), findsOneWidget);
            expect(find.text('86%'), findsOneWidget);
            expect(find.byTooltip('Phone'), findsOneWidget);
            expect(find.text('ada@example.com'), findsOneWidget);
            expect(find.text('Alternate phone · 555-0198'), findsOneWidget);
            final room = (await Store.rooms()).first;
            final context = tester.element(find.byType(CustomersScreen));
            context.read<RoomBloc>().add(
              RoomUpsertTenant(
                roomId: room.id!,
                data: {
                  'name': 'Ada Lovelace',
                  'phone': '555-0199',
                  'alternate_phone': '555-0198',
                  'rent': room.rent,
                },
              ),
            );

            final updateDeadline = DateTime.now().add(
              const Duration(seconds: 3),
            );
            while (find.text('555-0199').evaluate().isEmpty &&
                DateTime.now().isBefore(updateDeadline)) {
              await Future<void>.delayed(const Duration(milliseconds: 10));
              await tester.pump();
            }
            expect(tester.takeException(), isNull);
            expect(find.text('555-0199'), findsOneWidget);
            expect(find.text('Complete'), findsOneWidget);
            expect(find.text('In progress'), findsNothing);
            expect(find.text('100%'), findsOneWidget);
            expect(find.text('Alternate phone · 555-0198'), findsOneWidget);
            await tester.enterText(find.byType(TextField), '555-0198');
            await tester.pump();
            expect(find.text('Ada Lovelace'), findsOneWidget);
            await tester.enterText(find.byType(TextField), '');
            await tester.pump();

            await tester.binding.setSurfaceSize(const Size(320, 140));
            await tester.pump();
            final searchField = find.byType(TextField);
            final searchPosition = tester.getTopLeft(searchField);
            final list = find.byType(ListView);
            final scrollable = find.descendant(
              of: list,
              matching: find.byType(Scrollable),
            );
            await tester.drag(list, const Offset(0, -100));
            await tester.pump();
            expect(
              tester.state<ScrollableState>(scrollable).position.pixels,
              greaterThan(0),
            );
            expect(tester.getTopLeft(searchField), searchPosition);
            await tester.binding.setSurfaceSize(const Size(320, 700));
            await tester.pump();
          }
        });

        if (language.locale.languageCode != 'en') {
          expect(find.text('Reassign'), findsNothing);
          expect(strings.text('reassignCustomer'), isNot('reassignCustomer'));
          expect(strings.text('saveCustomerDetails'), isNot('Save details'));
        }
        if (language.locale.languageCode == 'en') {
          await tester.binding.setSurfaceSize(const Size(1040, 700));
          await tester.pumpAndSettle();
          expect(find.text('Details'), findsOneWidget);
          await tester.tap(find.byIcon(Icons.more_horiz_rounded));
          await tester.pumpAndSettle();
          await tester.tap(find.text('View customer details'));
          await tester.pumpAndSettle();
          expect(find.text('Tenant & Lease'), findsOneWidget);
          expect(find.text('Edit').hitTestable(), findsOneWidget);
          await tester.tap(find.byTooltip('Close'));
          await tester.pumpAndSettle();
          await tester.binding.setSurfaceSize(const Size(320, 700));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byIcon(Icons.more_horiz_rounded));
        await tester.pumpAndSettle();
        if (language.locale.languageCode == 'en') {
          expect(find.text('Overdue'), findsOneWidget);
          await tester.tap(find.text('Paid · 3 months'));
          await tester.pumpAndSettle();
          expect(
            find.text('Ada Lovelace · 3 months · 7500.00'),
            findsOneWidget,
          );
          await tester.runAsync(() async {
            await tester.tap(find.widgetWithText(FilledButton, 'Paid'));
            final deadline = DateTime.now().add(const Duration(seconds: 3));
            while (find.text('Paid · 3 months').evaluate().isEmpty &&
                DateTime.now().isBefore(deadline)) {
              await Future<void>.delayed(const Duration(milliseconds: 10));
              await tester.pump();
            }
            expect(find.text('Paid · 3 months'), findsOneWidget);
            final payment = (await Store.allPayments()).single;
            expect(payment.periodMonths, 3);
            expect(payment.amount, 7500);
          });
          await tester.tap(find.byIcon(Icons.more_horiz_rounded));
          await tester.pumpAndSettle();
        }
        if (language.locale.languageCode == 'am') {
          expect(find.text('ደንበኛ ይሰርዙ'), findsOneWidget);
          expect(find.text('ተከፍሏል · 3 ወራት'), findsOneWidget);
          expect(find.text('አልተከፈለም'), findsOneWidget);
          expect(find.text('Delete customer'), findsNothing);
          expect(find.text('Paid · 3 months'), findsNothing);
        }
        await tester.tap(find.text(strings.text('endCustomerAgreement')));
        await tester.pumpAndSettle();
        expect(find.textContaining('Ada Lovelace').last, findsOneWidget);
        expect(find.textContaining('{customer}'), findsNothing);
        expect(find.textContaining('{office}'), findsNothing);
        await tester.tap(find.text(strings.text('cancel')));
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.more_horiz_rounded));
        await tester.pumpAndSettle();
        await tester.tap(find.text(strings.text('reassignCustomer')));
        await tester.pumpAndSettle();
        expect(find.text(strings.text('chooseVacantOffice')), findsOneWidget);
        await tester.tap(find.byType(DropdownButton<Room>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('102 · A · 1').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text(strings.text('continueAssignment')));
        await tester.pumpAndSettle();
        expect(find.text('Ada Lovelace'), findsWidgets);
        expect(
          find.text(strings.text('saveCustomerDetails')).hitTestable(),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
