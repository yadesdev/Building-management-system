import 'package:equatable/equatable.dart';

import '../../models/room.dart';

abstract class RoomEvent extends Equatable {
  const RoomEvent();

  @override
  List<Object?> get props => [];
}

/// Load rooms with optional search query.
class RoomLoad extends RoomEvent {
  final String query;
  const RoomLoad({this.query = ''});

  @override
  List<Object?> get props => [query];
}

/// Add a new room.
class RoomAdd extends RoomEvent {
  final Room room;
  const RoomAdd({required this.room});

  @override
  List<Object?> get props => [room];
}

/// Update an existing room.
class RoomUpdate extends RoomEvent {
  final int id;
  final Room room;
  const RoomUpdate({required this.id, required this.room});

  @override
  List<Object?> get props => [id, room];
}

/// Delete a room and its tenant.
class RoomDelete extends RoomEvent {
  final int id;
  const RoomDelete({required this.id});

  @override
  List<Object?> get props => [id];
}

/// Clear all rooms from the database.
class RoomClearAll extends RoomEvent {
  const RoomClearAll();
}

/// Seed optional sample rooms for quick exploration.
class RoomSeedSamples extends RoomEvent {
  const RoomSeedSamples();
}

/// Upsert a tenant for a room.
class RoomUpsertTenant extends RoomEvent {
  final int roomId;
  final Map<String, Object?> data;
  final bool remove;
  const RoomUpsertTenant({
    required this.roomId,
    required this.data,
    this.remove = false,
  });

  @override
  List<Object?> get props => [roomId, data, remove];
}

/// Record a rent payment for an occupied room.
class RoomRecordPayment extends RoomEvent {
  final int roomId;
  final String tenantName;
  final double amount;
  final String paidDate;
  final int periodMonths;
  final String? nextPaymentDate;
  final String notes;

  const RoomRecordPayment({
    required this.roomId,
    required this.tenantName,
    required this.amount,
    required this.paidDate,
    this.periodMonths = 1,
    this.nextPaymentDate,
    this.notes = '',
  });

  @override
  List<Object?> get props => [
        roomId,
        tenantName,
        amount,
        paidDate,
        periodMonths,
        nextPaymentDate,
        notes,
      ];
}
