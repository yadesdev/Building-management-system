import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../models/payment.dart';
import '../models/room.dart';
import '../utils/date_helpers.dart';

/// Centralized database store for the building management system.
/// Uses SQLite via FFI for desktop (Windows / Linux / macOS) support.
class Store {
  static late Database db;
  static const int _dbVersion = 6;

  /// Open (or create) the local SQLite database and initialize schema.
  /// Provide [customPath] (e.g. `inMemoryDatabasePath`) for isolated tests.
  static Future<void> open({String? customPath}) async {
    if (kIsWeb) {
      db = await openDatabase(
        customPath ?? 'building_manager.sqlite',
        version: _dbVersion,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      );
      return;
    }

    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    String path;
    if (customPath != null) {
      path = customPath;
    } else {
      final dir = await getApplicationSupportDirectory();
      await Directory(dir.path).create(recursive: true);
      path = p.join(dir.path, 'building_manager.sqlite');
    }

    db = await openDatabase(
      path,
      version: _dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  static Future<void> _onCreate(Database d, int _) async {
    await d.execute(
      'CREATE TABLE users(id INTEGER PRIMARY KEY, username TEXT UNIQUE, salt TEXT, password_hash TEXT)',
    );
    await d.execute(
      'CREATE TABLE rooms(id INTEGER PRIMARY KEY AUTOINCREMENT, code TEXT UNIQUE, block TEXT, floor TEXT, area REAL, rent REAL, vat_registered INTEGER DEFAULT 0, vat_rate REAL DEFAULT 15, status TEXT DEFAULT "Vacant", image_path TEXT, notes TEXT)',
    );
    await d.execute(
      'CREATE TABLE tenants(id INTEGER PRIMARY KEY AUTOINCREMENT, room_id INTEGER UNIQUE, name TEXT, phone TEXT, alternate_phone TEXT, email TEXT, id_number TEXT, start_date TEXT, end_date TEXT, duration_months INTEGER DEFAULT 3, next_payment_date TEXT, last_paid_date TEXT, agreement_path TEXT, identity_path TEXT, notes TEXT, other_document_paths TEXT)',
    );
    await d.execute(
      'CREATE TABLE payments(id INTEGER PRIMARY KEY AUTOINCREMENT, room_id INTEGER, tenant_name TEXT, amount REAL, paid_date TEXT, period_months INTEGER DEFAULT 1, notes TEXT, is_paid INTEGER NOT NULL DEFAULT 1, due_date TEXT, tenant_id INTEGER)',
    );
  }

  static Future<void> _onUpgrade(
    Database d,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      await _addColumnIfMissing(d, 'rooms', 'image_path TEXT');
      await _addColumnIfMissing(d, 'rooms', 'notes TEXT');
      await _addColumnIfMissing(
        d,
        'tenants',
        'duration_months INTEGER DEFAULT 3',
      );
      await _addColumnIfMissing(d, 'tenants', 'next_payment_date TEXT');
      await _addColumnIfMissing(d, 'tenants', 'last_paid_date TEXT');
      await d.execute(
        'CREATE TABLE IF NOT EXISTS payments(id INTEGER PRIMARY KEY AUTOINCREMENT, room_id INTEGER, tenant_name TEXT, amount REAL, paid_date TEXT, period_months INTEGER DEFAULT 1, notes TEXT, is_paid INTEGER NOT NULL DEFAULT 1, due_date TEXT, tenant_id INTEGER)',
      );
    }
    if (oldVersion < 3) {
      await _addColumnIfMissing(d, 'rooms', 'vat_registered INTEGER DEFAULT 0');
      await _addColumnIfMissing(d, 'rooms', 'vat_rate REAL DEFAULT 15');
    }
    if (oldVersion < 4) {
      await _addColumnIfMissing(
        d,
        'payments',
        'is_paid INTEGER NOT NULL DEFAULT 1',
      );
      await _addColumnIfMissing(d, 'payments', 'due_date TEXT');
      await _addColumnIfMissing(d, 'payments', 'tenant_id INTEGER');
    }
    if (oldVersion < 5) {
      await _addColumnIfMissing(d, 'tenants', 'other_document_paths TEXT');
    }
    if (oldVersion < 6) {
      await _addColumnIfMissing(d, 'tenants', 'alternate_phone TEXT');
    }
  }

  static Future<void> _addColumnIfMissing(
    Database d,
    String table,
    String columnDef,
  ) async {
    final columnName = columnDef.split(' ').first;
    final info = await d.rawQuery('PRAGMA table_info($table)');
    final exists = info.any((col) => col['name'] == columnName);
    if (!exists) {
      await d.execute('ALTER TABLE $table ADD COLUMN $columnDef');
    }
  }

  /// Hash a password with a salt using SHA-256.
  static String hash(String salt, String value) =>
      sha256.convert(utf8.encode('$salt:$value')).toString();

  /// Check whether any user has been created yet.
  static Future<bool> hasUser() async {
    final rows = await db.rawQuery('SELECT COUNT(*) n FROM users');
    final count = rows.first.values.first as int;
    return count > 0;
  }

  /// Create a new user account (first-run setup).
  static Future<void> createUser(String username, String password) async {
    final salt = List.generate(
      16,
      (_) => (DateTime.now().millisecondsSinceEpoch % 256)
          .toRadixString(16)
          .padLeft(2, '0'),
    ).join();
    await db.insert('users', {
      'username': username.trim(),
      'salt': salt,
      'password_hash': hash(salt, password),
    });
  }

  /// Verify login credentials.
  static Future<bool> login(String username, String password) async {
    final rows = await db.query(
      'users',
      where: 'username = ?',
      whereArgs: [username.trim()],
    );
    if (rows.isEmpty) return false;
    final storedHash = rows.first['password_hash'] as String;
    final storedSalt = rows.first['salt'] as String;
    return storedHash == hash(storedSalt, password);
  }

  /// Fetch rooms, optionally filtered by a search query (code, block, floor, tenant name).
  static Future<List<Room>> rooms({String query = ''}) async {
    final q = '%${query.trim().toLowerCase()}%';
    final maps = await db.rawQuery(
      '''SELECT r.id, r.code, r.block, r.floor, r.area, r.rent,
                r.vat_registered, r.vat_rate, r.status,
                r.image_path, r.notes AS room_notes,
                t.id AS tenant_id, t.name tenant, t.phone, t.alternate_phone, t.email, t.id_number,
                t.start_date, t.end_date, t.duration_months,
                t.next_payment_date, t.last_paid_date,
                t.agreement_path, t.identity_path, t.other_document_paths, t.notes
         FROM rooms r
         LEFT JOIN tenants t ON r.id = t.room_id
         WHERE lower(r.code) LIKE ?
            OR lower(r.block) LIKE ?
            OR lower(r.floor) LIKE ?
            OR lower(COALESCE(t.name, '')) LIKE ?
         ORDER BY r.floor, r.code''',
      [q, q, q, q],
    );
    return maps.map((m) => Room.fromMap(m)).toList();
  }

  static Future<List<Room>> unassignedCustomers() async {
    final rows = await db.rawQuery(
      'SELECT id AS tenant_id, name AS tenant, phone, alternate_phone, email, id_number, '
      'identity_path, other_document_paths, notes FROM tenants '
      "WHERE room_id IS NULL AND trim(COALESCE(name, '')) != '' ORDER BY name",
    );
    return rows.map(Room.fromMap).toList();
  }

  static Future<void> deleteCustomer(Room customer) async {
    await db.transaction((txn) async {
      final tenantId = customer.tenantId;
      if (tenantId == null) {
        throw StateError('The customer record is missing an ID.');
      }
      final tenant = (await txn.query(
        'tenants',
        where: 'id = ?',
        whereArgs: [tenantId],
      )).firstOrNull;
      if (tenant == null ||
          tenant['room_id'] != customer.id ||
          tenant['start_date'] != customer.tenantStartDate ||
          tenant['end_date'] != customer.tenantEndDate) {
        throw StateError('The customer record changed. Refresh and try again.');
      }
      await txn.delete('tenants', where: 'id = ?', whereArgs: [tenantId]);
      if (customer.id != null) {
        await txn.update(
          'rooms',
          {'status': 'Vacant'},
          where: 'id = ?',
          whereArgs: [customer.id],
        );
      }
    });
  }

  static Future<void> changeCustomerAssignment({
    required Room customer,
    int? targetRoomId,
    Map<String, Object?>? agreement,
  }) async {
    final tenantId = customer.tenantId;
    if (tenantId == null) {
      throw StateError('The customer record is missing an ID.');
    }
    if (targetRoomId != null) {
      final start = DateHelpers.parseDate(agreement?['start_date'] as String?);
      final end = DateHelpers.parseDate(agreement?['end_date'] as String?);
      final rent = agreement?['rent'] as num?;
      final name = agreement?['name'] as String?;
      if (start == null ||
          end == null ||
          !end.isAfter(start) ||
          rent == null ||
          !rent.isFinite ||
          rent < 0 ||
          name == null ||
          name.trim().isEmpty) {
        throw ArgumentError(
          'Enter a customer, valid agreement dates, and a valid rent amount.',
        );
      }
    }
    await db.transaction((txn) async {
      final tenant = (await txn.query(
        'tenants',
        where: 'id = ?',
        whereArgs: [tenantId],
      )).firstOrNull;
      if (tenant == null ||
          tenant['room_id'] != customer.id ||
          tenant['start_date'] != customer.tenantStartDate ||
          tenant['end_date'] != customer.tenantEndDate) {
        throw StateError(
          'The customer assignment changed. Refresh and try again.',
        );
      }

      if (targetRoomId != null) {
        final rooms = await txn.query(
          'rooms',
          where: 'id = ?',
          whereArgs: [targetRoomId],
        );
        final assigned = await txn.query(
          'tenants',
          where: 'room_id = ?',
          whereArgs: [targetRoomId],
        );
        if (rooms.isEmpty || assigned.isNotEmpty) {
          throw StateError('The selected office is no longer vacant.');
        }
      }

      final data = agreement ?? const <String, Object?>{};
      final formerAgreement = tenant['agreement_path'] as String?;
      final documents = {
        ...Room.decodeDocumentPaths(tenant['other_document_paths']),
        if (formerAgreement != null && formerAgreement.isNotEmpty)
          formerAgreement,
      };
      await txn.update(
        'tenants',
        {
          'room_id': targetRoomId,
          'start_date': data['start_date'],
          'end_date': data['end_date'],
          'duration_months': data['duration_months'],
          'next_payment_date': data['next_payment_date'],
          'last_paid_date': null,
          'agreement_path': data['agreement_path'],
          'other_document_paths': jsonEncode(documents.toList()),
          if (targetRoomId != null) ...{
            'name': data['name'],
            'phone': data['phone'],
            if (data.containsKey('alternate_phone'))
              'alternate_phone': data['alternate_phone'],
            'email': data['email'],
            'id_number': data['id_number'],
            'identity_path': data['identity_path'],
            'notes': data['notes'],
          },
        },
        where: 'id = ?',
        whereArgs: [tenantId],
      );
      if (customer.id != null) {
        await txn.update(
          'rooms',
          {'status': 'Vacant'},
          where: 'id = ?',
          whereArgs: [customer.id],
        );
      }
      if (targetRoomId != null) {
        await txn.update(
          'rooms',
          {'status': 'Occupied', 'rent': data['rent']},
          where: 'id = ?',
          whereArgs: [targetRoomId],
        );
      }
    });
  }

  /// Remove all rooms, tenants, and payment records so the user starts with a clear list.
  static Future<void> clearAllRooms() async {
    await db.transaction((txn) async {
      await txn.delete('payments');
      await txn.delete('tenants');
      await txn.delete('rooms');
    });
  }

  /// Optional demo helper to populate a small set of sample rooms if requested from Settings.
  static Future<void> seedSampleRooms() async {
    final maps = await db.rawQuery('SELECT COUNT(*) FROM rooms');
    final count = maps.first.values.first as int;
    if (count > 0) return;

    final today = DateHelpers.today();
    final batch = db.batch();
    final samples = [
      {
        'code': '101',
        'block': 'Block A',
        'floor': 'Floor 1',
        'area': 45.0,
        'rent': 550.0,
        'status': 'Occupied',
      },
      {
        'code': '102',
        'block': 'Block A',
        'floor': 'Floor 1',
        'area': 52.0,
        'rent': 620.0,
        'status': 'Occupied',
      },
      {
        'code': '201',
        'block': 'Block B',
        'floor': 'Floor 2',
        'area': 65.0,
        'rent': 750.0,
        'status': 'Occupied',
      },
      {
        'code': '202',
        'block': 'Block B',
        'floor': 'Floor 2',
        'area': 60.0,
        'rent': 700.0,
        'status': 'Vacant',
      },
    ];
    for (final s in samples) {
      batch.insert('rooms', s);
    }
    await batch.commit(noResult: true);

    final inserted = await rooms();
    if (inserted.length >= 3) {
      // Room 101: 3-month agreement expiring in 10 days, payment up to date
      final start1 = DateHelpers.addMonths(
        today,
        -3,
      ).add(const Duration(days: 10));
      final end1 = DateHelpers.addMonths(start1, 3);
      await upsertTenant(inserted[0].id!, {
        'name': 'Sample Tenant A',
        'phone': '+251 911 000 101',
        'email': 'tenant.a@example.com',
        'id_number': 'ID-1001',
        'start_date': DateHelpers.formatDate(start1),
        'end_date': DateHelpers.formatDate(end1),
        'duration_months': 3,
        'next_payment_date': DateHelpers.formatDate(end1),
        'last_paid_date': DateHelpers.formatDate(start1),
        'notes': '3-month lease agreement expiring soon.',
        'rent': 550.0,
      });

      // Room 102: 6-month agreement with overdue payment
      final start2 = DateHelpers.addMonths(today, -2);
      final end2 = DateHelpers.addMonths(start2, 6);
      final due2 = today.subtract(const Duration(days: 5));
      await upsertTenant(inserted[1].id!, {
        'name': 'Sample Tenant B',
        'phone': '+251 911 000 102',
        'email': 'tenant.b@example.com',
        'id_number': 'ID-1002',
        'start_date': DateHelpers.formatDate(start2),
        'end_date': DateHelpers.formatDate(end2),
        'duration_months': 6,
        'next_payment_date': DateHelpers.formatDate(due2),
        'last_paid_date': DateHelpers.formatDate(start2),
        'notes': '6-month agreement with overdue monthly rent.',
        'rent': 620.0,
      });

      // Room 201: 3-month agreement already expired
      final start3 = DateHelpers.addMonths(
        today,
        -3,
      ).subtract(const Duration(days: 4));
      final end3 = DateHelpers.addMonths(start3, 3);
      await upsertTenant(inserted[2].id!, {
        'name': 'Sample Tenant C',
        'phone': '+251 911 000 201',
        'email': 'tenant.c@example.com',
        'id_number': 'ID-2001',
        'start_date': DateHelpers.formatDate(start3),
        'end_date': DateHelpers.formatDate(end3),
        'duration_months': 3,
        'next_payment_date': DateHelpers.formatDate(end3),
        'last_paid_date': DateHelpers.formatDate(start3),
        'notes': '3-month agreement expired.',
        'rent': 750.0,
      });
    }
  }

  /// Imports new offices and their optional tenant names in one transaction.
  static Future<({int added, int incomplete})> importRooms(
    List<Room> rooms,
  ) async {
    return db.transaction((txn) async {
      final existing = await txn.query('rooms', columns: ['code']);
      final codes = {
        for (final row in existing)
          (row['code'] as String?)?.trim().toLowerCase(),
      };
      var added = 0;
      var incomplete = 0;
      for (final room in rooms) {
        if (!codes.add(room.code.trim().toLowerCase())) continue;
        await _insertRoom(txn, room);
        added++;
        if (room.needsOfficeDetails) incomplete++;
      }
      return (added: added, incomplete: incomplete);
    });
  }

  /// Insert a new room.
  static Future<int> insertRoom(Room room) {
    if (!room.isOccupied) return _insertRoom(db, room);
    return db.transaction((txn) => _insertRoom(txn, room));
  }

  static Future<int> _insertRoom(DatabaseExecutor executor, Room room) async {
    if (!room.isOccupied) return executor.insert('rooms', room.toMap());
    final id = await executor.insert('rooms', {
      ...room.toMap(),
      'status': 'Occupied',
    });
    await executor.insert('tenants', {
      'room_id': id,
      'name': room.tenantName,
      'phone': room.tenantPhone,
      'alternate_phone': room.tenantAlternatePhone,
      'email': room.tenantEmail,
      'id_number': room.tenantIdNumber,
      'start_date': room.tenantStartDate,
      'end_date': room.tenantEndDate,
      'duration_months': room.durationMonths ?? 3,
      'next_payment_date': room.nextPaymentDate,
      'last_paid_date': room.lastPaidDate,
      'agreement_path': room.agreementPath,
      'identity_path': room.identityPath,
      'notes': room.notes,
      'other_document_paths': jsonEncode(room.otherDocumentPaths),
    });
    return id;
  }

  /// Update a room's details.
  static Future<int> updateRoom(int id, Room room) async {
    return await db.update(
      'rooms',
      room.toMap(),
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Delete a room, its associated tenant, and payment records.
  static Future<int> deleteRoom(int id) async {
    return await db.transaction((txn) async {
      await txn.delete('payments', where: 'room_id = ?', whereArgs: [id]);
      await txn.delete('tenants', where: 'room_id = ?', whereArgs: [id]);
      return await txn.delete('rooms', where: 'id = ?', whereArgs: [id]);
    });
  }

  /// Upsert a tenant for a room and update the room's rent and occupancy status.
  static Future<void> upsertTenant(
    int roomId,
    Map<String, Object?> data, {
    bool remove = false,
  }) async {
    final rent = (data['rent'] as num?)?.toDouble();
    await db.transaction((txn) async {
      if (remove) {
        await txn.delete('tenants', where: 'room_id = ?', whereArgs: [roomId]);
        await txn.update(
          'rooms',
          {if (data.containsKey('rent')) 'rent': rent, 'status': 'Vacant'},
          where: 'id = ?',
          whereArgs: [roomId],
        );
      } else {
        final dataCopy = Map<String, Object?>.from(data)..remove('rent');
        final existing = await txn.query(
          'tenants',
          where: 'room_id = ?',
          whereArgs: [roomId],
        );
        if (existing.isEmpty) {
          await txn.insert('tenants', {'room_id': roomId, ...dataCopy});
        } else {
          await txn.update(
            'tenants',
            dataCopy,
            where: 'room_id = ?',
            whereArgs: [roomId],
          );
        }
        await txn.update(
          'rooms',
          {if (data.containsKey('rent')) 'rent': rent, 'status': 'Occupied'},
          where: 'id = ?',
          whereArgs: [roomId],
        );
      }
    });
  }

  static Future<void> addTenantDocuments({
    required int tenantId,
    required List<String> paths,
  }) async {
    if (paths.isEmpty) return;
    await db.transaction((txn) async {
      final tenant = (await txn.query(
        'tenants',
        columns: ['other_document_paths'],
        where: 'id = ?',
        whereArgs: [tenantId],
      )).firstOrNull;
      if (tenant == null) {
        throw StateError('The customer is no longer assigned.');
      }
      final documents = {
        ...Room.decodeDocumentPaths(tenant['other_document_paths']),
        ...paths,
      };
      await txn.update(
        'tenants',
        {'other_document_paths': jsonEncode(documents.toList())},
        where: 'id = ?',
        whereArgs: [tenantId],
      );
    });
  }

  /// Record a rent payment for a room and advance the tenant's next payment due date.
  static Future<void> recordPayment({
    required int roomId,
    required String tenantName,
    required double amount,
    required String paidDate,
    int periodMonths = 1,
    String? nextPaymentDate,
    String notes = '',
    Room? expectedRoom,
    bool isPaid = true,
    bool renewAgreement = false,
  }) async {
    if (periodMonths < 1 || !amount.isFinite || amount < 0) {
      throw ArgumentError('Invalid payment amount or period.');
    }

    await db.transaction((txn) async {
      final updates = <String, Object?>{};
      int? tenantId;
      String? dueDate;
      if (expectedRoom != null) {
        final tenant = (await txn.query(
          'tenants',
          where: 'room_id = ?',
          whereArgs: [roomId],
        )).firstOrNull;
        if (tenant == null ||
            tenant['name'] != expectedRoom.tenantName ||
            tenant['start_date'] != expectedRoom.tenantStartDate ||
            tenant['end_date'] != expectedRoom.tenantEndDate ||
            tenant['next_payment_date'] != expectedRoom.nextPaymentDate) {
          throw StateError(
            'The tenancy or due date changed. Check the office and try again.',
          );
        }

        final date = DateHelpers.parseDate(paidDate)!;
        tenantId = tenant['id'] as int;
        final due = expectedRoom.nextPaymentDateParsed;
        dueDate = DateHelpers.formatDate(due ?? date);
        final lastPaidDate = tenant['last_paid_date'] as String?;
        if (!renewAgreement &&
            due != null &&
            due.isAfter(date) &&
            lastPaidDate != null &&
            lastPaidDate.isNotEmpty) {
          final recorded = await txn.query(
            'payments',
            columns: ['id'],
            where:
                'room_id = ? AND tenant_name = ? AND paid_date = ? AND is_paid = 1 '
                'AND (tenant_id = ? OR tenant_id IS NULL)',
            whereArgs: [roomId, tenantName, lastPaidDate, tenantId],
            limit: 1,
          );
          if (expectedRoom.isRentCovered(
            hasRecordedPayment: recorded.isNotEmpty,
            now: date,
          )) {
            throw StateError('Rent is already paid until $dueDate.');
          }
        }
        if (renewAgreement) {
          final end = expectedRoom.endDateParsed;
          final start = end != null && end.isAfter(date) ? end : date;
          updates.addAll({
            'start_date': DateHelpers.formatDate(start),
            'end_date': DateHelpers.formatDate(
              DateHelpers.addMonths(start, periodMonths),
            ),
            'duration_months': periodMonths,
          });
          final paymentBase = due ?? start;
          dueDate = DateHelpers.formatDate(paymentBase);
          updates['next_payment_date'] = isPaid
              ? DateHelpers.formatDate(
                  DateHelpers.addMonths(paymentBase, periodMonths),
                )
              : dueDate;
        } else if (isPaid) {
          updates['next_payment_date'] = DateHelpers.formatDate(
            DateHelpers.addMonths(due ?? date, periodMonths),
          );
        } else {
          final unpaid = await txn.query(
            'payments',
            columns: ['id'],
            where: 'tenant_id = ? AND room_id = ? AND due_date = ? AND is_paid = 0',
            whereArgs: [tenantId, roomId, dueDate],
            limit: 1,
          );
          if (unpaid.isNotEmpty) return;
          if (due == null) updates['next_payment_date'] = dueDate;
        }
      } else if (nextPaymentDate != null && nextPaymentDate.isNotEmpty) {
        updates['next_payment_date'] = nextPaymentDate;
      }

      if (isPaid) updates['last_paid_date'] = paidDate;
      await txn.insert('payments', {
        'room_id': roomId,
        'tenant_name': tenantName,
        'amount': isPaid ? amount : 0,
        'paid_date': paidDate,
        'period_months': periodMonths,
        'notes': notes,
        'is_paid': isPaid ? 1 : 0,
        'due_date': dueDate,
        'tenant_id': tenantId,
      });
      if (updates.isNotEmpty) {
        await txn.update(
          'tenants',
          updates,
          where: 'room_id = ?',
          whereArgs: [roomId],
        );
      }
    });
  }

  /// Fetch all recorded payments ordered from newest to oldest.
  static Future<List<Payment>> allPayments({bool includeUnpaid = false}) async {
    final rows = await db.query(
      'payments',
      where: includeUnpaid ? null : 'is_paid = 1',
      orderBy: 'paid_date DESC, id DESC',
    );
    return rows.map((m) => Payment.fromMap(m)).toList();
  }

  /// Fetch payment history for a specific room.
  static Future<List<Payment>> paymentsForRoom(int roomId) async {
    final rows = await db.query(
      'payments',
      where: 'room_id = ? AND is_paid = 1',
      whereArgs: [roomId],
      orderBy: 'paid_date DESC, id DESC',
    );
    return rows.map((m) => Payment.fromMap(m)).toList();
  }
}
