import 'dart:async';
import 'dart:io';

import 'package:building_management_system/database/store.dart';
import 'package:building_management_system/models/room.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  test('paid, unpaid and renewal entries preserve the rent ledger', () async {
    await Store.open(customPath: inMemoryDatabasePath);
    addTearDown(Store.db.close);
    final id = await Store.insertRoom(
      Room(code: 'A-101', block: 'A', floor: '1', area: 40, rent: 2500),
    );
    await Store.upsertTenant(id, {
      'name': 'Tenant',
      'start_date': '2026-10-10',
      'end_date': '2027-01-10',
      'next_payment_date': '2026-11-10',
      'rent': 2500.0,
    });
    final original = (await Store.rooms()).single;

    Future<void> record(
      Room room, {
      required bool paid,
      bool renew = false,
      String date = '2026-12-10',
    }) => Store.recordPayment(
      roomId: id,
      tenantName: 'Tenant',
      amount: renew ? 7500 : 2500,
      paidDate: date,
      periodMonths: renew ? 3 : 1,
      expectedRoom: room,
      isPaid: paid,
      renewAgreement: renew,
      notes: renew ? 'Agreement renewal' : '',
    );

    await record(original, paid: false);
    await record(original, paid: false);
    expect(
      (await Store.allPayments(includeUnpaid: true)).single.isPaid,
      isFalse,
    );
    expect(await Store.allPayments(), isEmpty);
    expect((await Store.rooms()).single.nextPaymentDate, '2026-11-10');

    await record(original, paid: true);
    await expectLater(record(original, paid: true), throwsStateError);
    final paidRoom = (await Store.rooms()).single;
    expect(paidRoom.nextPaymentDate, '2026-12-10');
    expect(paidRoom.lastPaidDate, '2026-12-10');

    await record(paidRoom, paid: false, renew: true);
    final renewed = (await Store.rooms()).single;
    expect(renewed.tenantEndDate, '2027-04-10');
    expect(renewed.nextPaymentDate, '2026-12-10');
    expect(
      (await Store.allPayments(includeUnpaid: true)).first.notes,
      'Agreement renewal',
    );

    await record(renewed, paid: true, renew: true);
    final prepaid = (await Store.rooms()).single;
    expect(prepaid.tenantEndDate, '2027-07-10');
    expect(prepaid.nextPaymentDate, '2027-03-10');
    await expectLater(record(prepaid, paid: true), throwsStateError);
    await expectLater(record(prepaid, paid: false), throwsStateError);
    expect((await Store.allPayments()).map((entry) => entry.amount), [
      7500,
      2500,
    ]);
    await record(prepaid, paid: true, date: '2027-03-10');
    expect((await Store.rooms()).single.nextPaymentDate, '2027-04-10');
  });

  test('first rent payment can be recorded before its due date', () async {
    await Store.open(customPath: inMemoryDatabasePath);
    addTearDown(Store.db.close);
    final roomId = await Store.insertRoom(
      Room(code: 'A-101', block: 'A', floor: '1', area: 40, rent: 2500),
    );
    await Store.upsertTenant(roomId, {
      'name': 'Tenant',
      'next_payment_date': '2026-12-10',
      'rent': 2500.0,
    });
    final room = (await Store.rooms()).single;
    expect(room.lastPaidDate, isNull);

    final warnings = <String>[];
    await runZoned(
      () => Store.recordPayment(
        roomId: roomId,
        tenantName: 'Tenant',
        amount: 2500,
        paidDate: '2026-12-01',
        expectedRoom: room,
      ),
      zoneSpecification: ZoneSpecification(
        print: (_, _, _, line) => warnings.add(line),
      ),
    );

    expect(warnings, isNot(contains(contains('Invalid argument null'))));
    final payment = (await Store.paymentsForRoom(roomId)).single;
    expect(payment.dueDate, '2026-12-10');
    final updated = (await Store.rooms()).single;
    expect(updated.lastPaidDate, '2026-12-01');
    expect(updated.nextPaymentDate, '2027-01-10');
  });

  test('existing payment records migrate as paid', () async {
    sqfliteFfiInit();
    final directory = await Directory.systemTemp.createTemp(
      'bms-rent-migration-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}/legacy.sqlite';
    final legacy = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 3,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE tenants(id INTEGER PRIMARY KEY, identity_path TEXT)',
          );
          await db.execute(
            'CREATE TABLE payments(id INTEGER PRIMARY KEY, room_id INTEGER, '
            'tenant_name TEXT, amount REAL, paid_date TEXT, period_months INTEGER, notes TEXT)',
          );
        },
      ),
    );
    await legacy.insert('payments', {
      'room_id': 1,
      'tenant_name': 'Tenant',
      'amount': 2500,
      'paid_date': '2026-11-10',
      'period_months': 1,
    });
    await legacy.close();

    await Store.open(customPath: path);
    addTearDown(Store.db.close);
    final payment = (await Store.allPayments()).single;
    expect(payment.isPaid, isTrue);
    expect(payment.amount, 2500);
  });
}
