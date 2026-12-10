import 'dart:convert';

import '../utils/date_helpers.dart';

/// Model representing a rental space/room in the building.
class Room {
  final int? id;
  final String code;
  final String block;
  final String floor;
  final double? areaValue;
  final double? rentValue;

  double get area => areaValue ?? 0;
  double get rent => rentValue ?? 0;

  bool get needsOfficeDetails => missingOfficeDetailKeys.isNotEmpty;

  Iterable<String> get missingOfficeDetailKeys =>
      officeDetailChecks.where((check) => !check.$2).map((check) => check.$1);

  List<(String, bool)> get officeDetailChecks => [
    ('block', block.trim().isNotEmpty),
    ('floor', floor.trim().isNotEmpty),
    ('area', area > 0),
    ('monthlyRent', rentValue != null),
  ];

  String get location =>
      [if (block.isNotEmpty) block, if (floor.isNotEmpty) floor].join(' · ');
  final bool vatRegistered;
  final double vatRate;
  final String status;
  final String? imagePath;
  final String? roomNotes;
  final int? tenantId;
  final String? tenantName;
  final String? tenantPhone;
  final String? tenantAlternatePhone;
  final String? tenantEmail;
  final String? tenantIdNumber;
  final String? tenantStartDate;
  final String? tenantEndDate;
  final int? durationMonths;
  final String? nextPaymentDate;
  final String? lastPaidDate;
  final String? agreementPath;
  final String? identityPath;
  final List<String> otherDocumentPaths;
  final String? notes;

  Room({
    this.id,
    required this.code,
    required this.block,
    required this.floor,
    required double? area,
    required double? rent,
    this.vatRegistered = false,
    this.vatRate = 15,
    this.status = 'Vacant',
    this.imagePath,
    this.roomNotes,
    this.tenantId,
    this.tenantName,
    this.tenantPhone,
    this.tenantAlternatePhone,
    this.tenantEmail,
    this.tenantIdNumber,
    this.tenantStartDate,
    this.tenantEndDate,
    this.durationMonths,
    this.nextPaymentDate,
    this.lastPaidDate,
    this.agreementPath,
    this.identityPath,
    this.otherDocumentPaths = const [],
    this.notes,
  }) : areaValue = area,
       rentValue = rent;

  /// Create a [Room] from a database row map.
  factory Room.fromMap(Map<String, Object?> map) {
    return Room(
      id: map['id'] as int?,
      code: map['code'] as String? ?? '',
      block: map['block'] as String? ?? '',
      floor: map['floor'] as String? ?? '',
      area: (map['area'] as num?)?.toDouble(),
      rent: (map['rent'] as num?)?.toDouble(),
      vatRegistered: (map['vat_registered'] as int?) == 1,
      vatRate: (map['vat_rate'] as num?)?.toDouble() ?? 15,
      status: map['status'] as String? ?? 'Vacant',
      imagePath: map['image_path'] as String?,
      roomNotes: map['room_notes'] as String?,
      tenantId: map['tenant_id'] as int?,
      tenantName: map['tenant'] as String?,
      tenantPhone: map['phone'] as String?,
      tenantAlternatePhone: map['alternate_phone'] as String?,
      tenantEmail: map['email'] as String?,
      tenantIdNumber: map['id_number'] as String?,
      tenantStartDate: map['start_date'] as String?,
      tenantEndDate: map['end_date'] as String?,
      durationMonths: (map['duration_months'] as num?)?.toInt(),
      nextPaymentDate: map['next_payment_date'] as String?,
      lastPaidDate: map['last_paid_date'] as String?,
      agreementPath: map['agreement_path'] as String?,
      identityPath: map['identity_path'] as String?,
      otherDocumentPaths: decodeDocumentPaths(map['other_document_paths']),
      notes: map['notes'] as String?,
    );
  }

  static List<String> decodeDocumentPaths(Object? value) {
    final paths = value is String ? jsonDecode(value) : value;
    return paths is List
        ? paths.whereType<String>().toList(growable: false)
        : const [];
  }

  /// Convert this [Room] to a map suitable for database insertion/update.
  Map<String, Object?> toMap() {
    return {
      'code': code,
      'block': block,
      'floor': floor,
      'area': areaValue,
      'rent': rentValue,
      'vat_registered': vatRegistered ? 1 : 0,
      'vat_rate': vatRate,
      'status': status,
      'image_path': imagePath,
      'notes': roomNotes,
    };
  }

  bool get isOccupied => tenantName != null && tenantName!.trim().isNotEmpty;

  DateTime? get startDateParsed => DateHelpers.parseDate(tenantStartDate);
  DateTime? get endDateParsed => DateHelpers.parseDate(tenantEndDate);
  DateTime? get nextPaymentDateParsed => DateHelpers.parseDate(nextPaymentDate);
  DateTime? get lastPaidDateParsed => DateHelpers.parseDate(lastPaidDate);

  /// Days remaining until the rental agreement expires. Negative when already expired.
  int? daysUntilAgreementExpiry([DateTime? now]) {
    if (!isOccupied) return null;
    final end = endDateParsed;
    if (end == null) return null;
    return end.difference(DateHelpers.today(now)).inDays;
  }

  /// Whether the rental agreement end date has passed.
  bool isAgreementExpired([DateTime? now]) {
    final days = daysUntilAgreementExpiry(now);
    return days != null && days < 0;
  }

  /// Whether the rental agreement is active but expires within [withinDays].
  bool isAgreementExpiringSoon({int withinDays = 30, DateTime? now}) {
    final days = daysUntilAgreementExpiry(now);
    return days != null && days >= 0 && days <= withinDays;
  }

  bool isRentCovered({required bool hasRecordedPayment, DateTime? now}) {
    return isOccupied &&
        hasRecordedPayment &&
        (nextPaymentDateParsed?.isAfter(DateHelpers.today(now)) ?? false);
  }

  /// Number of days past the next rent payment due date (0 if not overdue).
  int daysOverduePayment([DateTime? now]) {
    if (!isOccupied) return 0;
    final due = nextPaymentDateParsed;
    if (due == null) return 0;
    final diff = DateHelpers.today(now).difference(due).inDays;
    return diff > 0 ? diff : 0;
  }

  bool isPaymentOverdue([DateTime? now]) => daysOverduePayment(now) > 0;

  /// Total value of the current rental agreement (monthly rent * agreement duration).
  double get vatAmount => vatRegistered ? rent * vatRate / 100 : 0;
  double get rentIncludingVat => rent + vatAmount;

  double get totalContractValue {
    if (!isOccupied) return 0.0;
    final months = durationMonths ?? 1;
    return rent * (months > 0 ? months : 1);
  }

  /// Human-readable status taking occupancy, agreement expiry, and overdue payment into account.
  String effectiveStatus([DateTime? now]) {
    if (!isOccupied) return 'Vacant';
    if (isAgreementExpired(now)) return 'Agreement Expired';
    if (isPaymentOverdue(now)) return 'Payment Overdue';
    if (isAgreementExpiringSoon(now: now)) return 'Expiring Soon';
    return 'Occupied';
  }
}
