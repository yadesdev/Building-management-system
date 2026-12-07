/// Model representing a tenant assigned to a room.
class Tenant {
  final int? id;
  final int roomId;
  final String name;
  final String phone;
  final String email;
  final String idNumber;
  final String startDate;
  final String endDate;
  final int durationMonths;
  final String nextPaymentDate;
  final String lastPaidDate;
  final String agreementPath;
  final String identityPath;
  final String notes;

  Tenant({
    this.id,
    required this.roomId,
    required this.name,
    required this.phone,
    required this.email,
    required this.idNumber,
    required this.startDate,
    required this.endDate,
    this.durationMonths = 3,
    this.nextPaymentDate = '',
    this.lastPaidDate = '',
    required this.agreementPath,
    required this.identityPath,
    required this.notes,
  });

  factory Tenant.fromMap(Map<String, Object?> map) {
    return Tenant(
      id: map['id'] as int?,
      roomId: (map['room_id'] as num?)?.toInt() ?? 0,
      name: map['name'] as String? ?? '',
      phone: map['phone'] as String? ?? '',
      email: map['email'] as String? ?? '',
      idNumber: map['id_number'] as String? ?? '',
      startDate: map['start_date'] as String? ?? '',
      endDate: map['end_date'] as String? ?? '',
      durationMonths: (map['duration_months'] as num?)?.toInt() ?? 3,
      nextPaymentDate: map['next_payment_date'] as String? ?? '',
      lastPaidDate: map['last_paid_date'] as String? ?? '',
      agreementPath: map['agreement_path'] as String? ?? '',
      identityPath: map['identity_path'] as String? ?? '',
      notes: map['notes'] as String? ?? '',
    );
  }

  Map<String, Object?> toMap() {
    return {
      'room_id': roomId,
      'name': name,
      'phone': phone,
      'email': email,
      'id_number': idNumber,
      'start_date': startDate,
      'end_date': endDate,
      'duration_months': durationMonths,
      'next_payment_date': nextPaymentDate,
      'last_paid_date': lastPaidDate,
      'agreement_path': agreementPath,
      'identity_path': identityPath,
      'notes': notes,
    };
  }
}
