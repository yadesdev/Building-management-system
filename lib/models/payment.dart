import 'room.dart';

/// Model representing a rent payment transaction for a room.
class Payment {
  final int? id;
  final int roomId;
  final String tenantName;
  final double amount;
  final String paidDate;
  final int periodMonths;
  final String notes;
  final bool isPaid;
  final String? dueDate;

  Payment({
    this.id,
    required this.roomId,
    required this.tenantName,
    required this.amount,
    required this.paidDate,
    this.periodMonths = 1,
    this.notes = '',
    this.isPaid = true,
    this.dueDate,
  });

  bool confirmsLastPaymentFor(Room room) =>
      isPaid &&
      roomId == room.id &&
      tenantName == room.tenantName &&
      paidDate == room.lastPaidDate;

  factory Payment.fromMap(Map<String, Object?> map) {
    return Payment(
      id: map['id'] as int?,
      roomId: (map['room_id'] as num?)?.toInt() ?? 0,
      tenantName: map['tenant_name'] as String? ?? '',
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      paidDate: map['paid_date'] as String? ?? '',
      periodMonths: (map['period_months'] as num?)?.toInt() ?? 1,
      notes: map['notes'] as String? ?? '',
      isPaid: map['is_paid'] != 0,
      dueDate: map['due_date'] as String?,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'room_id': roomId,
      'tenant_name': tenantName,
      'amount': amount,
      'paid_date': paidDate,
      'period_months': periodMonths,
      'notes': notes,
      'is_paid': isPaid ? 1 : 0,
      'due_date': dueDate,
    };
  }
}
