import 'package:equatable/equatable.dart';

import '../../models/payment.dart';
import '../../models/room.dart';

abstract class RoomState extends Equatable {
  const RoomState();

  @override
  List<Object?> get props => [];
}

/// Initial state before loading rooms.
class RoomInitial extends RoomState {}

/// Rooms are being loaded.
class RoomLoading extends RoomState {}

/// Rooms and payments loaded successfully.
class RoomLoaded extends RoomState {
  final List<Room> rooms;
  final List<Payment> payments;
  final String query;

  const RoomLoaded(
    this.rooms, {
    this.payments = const [],
    this.query = '',
  });

  int get occupied => rooms.where((r) => r.isOccupied).length;
  int get vacant => rooms.length - occupied;
  double get monthlyRent =>
      rooms.fold<double>(0, (s, r) => s + (r.isOccupied ? r.rent : 0));
  double get totalCollected =>
      payments.fold<double>(0, (s, p) => s + p.amount);

  @override
  List<Object?> get props => [rooms, payments, query];
}

/// Room operation failed with error.
class RoomError extends RoomState {
  final String message;
  const RoomError(this.message);

  @override
  List<Object?> get props => [message];
}

/// Room added successfully.
class RoomAdded extends RoomState {}

/// Room updated successfully.
class RoomUpdated extends RoomState {}

/// Room deleted successfully.
class RoomDeleted extends RoomState {}

/// Tenant upserted successfully.
class RoomTenantUpserted extends RoomState {}

/// Payment recorded successfully.
class RoomPaymentRecorded extends RoomState {}

/// All rooms cleared successfully.
class RoomCleared extends RoomState {}
