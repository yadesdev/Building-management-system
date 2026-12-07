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
  static const int _dbVersion = 3;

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
      'CREATE TABLE tenants(id INTEGER PRIMARY KEY AUTOINCREMENT, room_id INTEGER UNIQUE, name TEXT, phone TEXT, email TEXT, id_number TEXT, start_date TEXT, end_date TEXT, duration_months INTEGER DEFAULT 3, next_payment_date TEXT, last_paid_date TEXT, agreement_path TEXT, identity_path TEXT, notes TEXT)',
    );
    await d.execute(
      'CREATE TABLE payments(id INTEGER PRIMARY KEY AUTOINCREMENT, room_id INTEGER, tenant_name TEXT, amount REAL, paid_date TEXT, period_months INTEGER DEFAULT 1, notes TEXT)',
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
        'CREATE TABLE IF NOT EXISTS payments(id INTEGER PRIMARY KEY AUTOINCREMENT, room_id INTEGER, tenant_name TEXT, amount REAL, paid_date TEXT, period_months INTEGER DEFAULT 1, notes TEXT)',
      );
    }
    if (oldVersion < 3) {
      await _addColumnIfMissing(d, 'rooms', 'vat_registered INTEGER DEFAULT 0');
      await _addColumnIfMissing(d, 'rooms', 'vat_rate REAL DEFAULT 15');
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
                t.name tenant, t.phone, t.email, t.id_number,
                t.start_date, t.end_date, t.duration_months,
                t.next_payment_date, t.last_paid_date,
                t.agreement_path, t.identity_path, t.notes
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

  /// Insert a new room.
  static Future<int> insertRoom(Room room) async {
    return await db.insert('rooms', room.toMap());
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
    final rent = (data['rent'] as num?)?.toDouble() ?? 0.0;
    await db.transaction((txn) async {
      if (remove) {
        await txn.delete('tenants', where: 'room_id = ?', whereArgs: [roomId]);
        await txn.update(
          'rooms',
          {'rent': rent, 'status': 'Vacant'},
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
          {'rent': rent, 'status': 'Occupied'},
          where: 'id = ?',
          whereArgs: [roomId],
        );
      }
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
  }) async {
    await db.transaction((txn) async {
      await txn.insert('payments', {
        'room_id': roomId,
        'tenant_name': tenantName,
        'amount': amount,
        'paid_date': paidDate,
        'period_months': periodMonths,
        'notes': notes,
      });

      final updates = <String, Object?>{'last_paid_date': paidDate};
      if (nextPaymentDate != null && nextPaymentDate.isNotEmpty) {
        updates['next_payment_date'] = nextPaymentDate;
      }
      await txn.update(
        'tenants',
        updates,
        where: 'room_id = ?',
        whereArgs: [roomId],
      );
    });
  }

  /// Fetch all recorded payments ordered from newest to oldest.
  static Future<List<Payment>> allPayments() async {
    final rows = await db.query('payments', orderBy: 'paid_date DESC, id DESC');
    return rows.map((m) => Payment.fromMap(m)).toList();
  }

  /// Fetch payment history for a specific room.
  static Future<List<Payment>> paymentsForRoom(int roomId) async {
    final rows = await db.query(
      'payments',
      where: 'room_id = ?',
      whereArgs: [roomId],
      orderBy: 'paid_date DESC, id DESC',
    );
    return rows.map((m) => Payment.fromMap(m)).toList();
  }
}
