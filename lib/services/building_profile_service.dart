import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class BuildingProfile {
  final String name;
  final String address;
  final String phone;
  final String email;
  final String taxId;
  final String managerName;
  final bool vatRegistered;
  final double vatRate;

  const BuildingProfile({
    this.name = '',
    this.address = '',
    this.phone = '',
    this.email = '',
    this.taxId = '',
    this.managerName = '',
    this.vatRegistered = false,
    this.vatRate = 15,
  });

  bool get isConfigured => name.trim().isNotEmpty;

  Map<String, dynamic> toMap() => {
    'name': name,
    'address': address,
    'phone': phone,
    'email': email,
    'taxId': taxId,
    'managerName': managerName,
    'vatRegistered': vatRegistered,
    'vatRate': vatRate,
  };

  factory BuildingProfile.fromMap(Map<Object?, Object?> map) => BuildingProfile(
    name: map['name']?.toString() ?? '',
    address: map['address']?.toString() ?? '',
    phone: map['phone']?.toString() ?? '',
    email: map['email']?.toString() ?? '',
    taxId: map['taxId']?.toString() ?? '',
    managerName: map['managerName']?.toString() ?? '',
    vatRegistered: map['vatRegistered'] == true,
    vatRate: (map['vatRate'] as num?)?.toDouble() ?? 15,
  );
}

class BuildingProfileService {
  static const _profileKey = 'building_profile';

  static Future<BuildingProfile> load() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_profileKey);
    if (raw == null || raw.isEmpty) return const BuildingProfile();
    try {
      final map = jsonDecode(raw) as Map<Object?, Object?>;
      return BuildingProfile.fromMap(map);
    } catch (_) {
      return const BuildingProfile();
    }
  }

  static Future<void> save(BuildingProfile profile) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_profileKey, jsonEncode(profile.toMap()));
  }
}

class DeletedOfficeBackup {
  final String id;
  final DateTime deletedAt;
  final Map<String, dynamic> room;

  const DeletedOfficeBackup({
    required this.id,
    required this.deletedAt,
    required this.room,
  });

  factory DeletedOfficeBackup.fromJson(Map<String, dynamic> json) {
    return DeletedOfficeBackup(
      id: json['id'] as String,
      deletedAt: DateTime.parse(json['deletedAt'] as String),
      room: (json['room'] as Map).cast<String, dynamic>(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'deletedAt': deletedAt.toIso8601String(),
    'room': room,
  };
}

class OfficeBackupService {
  static Future<Directory> _backupDirectory() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory(
      p.join(support.path, 'backups', 'deleted_offices'),
    );
    await directory.create(recursive: true);
    return directory;
  }

  static Future<void> backupRoom(Map<String, dynamic> roomData) async {
    final directory = await _backupDirectory();
    final now = DateTime.now();
    final stamp = now.toIso8601String().replaceAll(':', '-');
    final id =
        '${stamp}_${roomData['code']?.toString().replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_') ?? 'office'}';
    final backup = DeletedOfficeBackup(id: id, deletedAt: now, room: roomData);
    final file = File(p.join(directory.path, '$id.json'));
    await file.writeAsString(jsonEncode(backup.toJson()), flush: true);
  }

  static Future<List<DeletedOfficeBackup>> listBackups() async {
    final directory = await _backupDirectory();
    final backups = <DeletedOfficeBackup>[];

    await for (final entity in directory.list()) {
      if (entity is! File || !entity.path.toLowerCase().endsWith('.json')) {
        continue;
      }
      try {
        final json =
            jsonDecode(await entity.readAsString()) as Map<String, dynamic>;
        backups.add(DeletedOfficeBackup.fromJson(json));
      } catch (_) {}
    }

    backups.sort((a, b) => b.deletedAt.compareTo(a.deletedAt));
    return backups;
  }

  static Future<void> deleteBackup(String id) async {
    final directory = await _backupDirectory();
    final file = File(p.join(directory.path, '$id.json'));
    if (await file.exists()) {
      await file.delete();
    }
  }

  static Future<String> exportBackupFolder() async {
    final directory = await _backupDirectory();
    return directory.path;
  }
}
