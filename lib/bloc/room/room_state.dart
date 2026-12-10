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
  final List<Room> allRooms;
  final List<Payment> paymentHistory;
  List<Payment> get payments =>
      paymentHistory.where((item) => item.isPaid).toList();
  final String query;

  const RoomLoaded(
    this.rooms, {
    List<Payment> payments = const [],
    List<Room>? allRooms,
    this.query = '',
  }) : paymentHistory = payments,
       allRooms = allRooms ?? rooms;

  int get occupied => rooms.where((r) => r.isOccupied).length;
  int get vacant => rooms.length - occupied;
  double get monthlyRent =>
      rooms.fold<double>(0, (s, r) => s + (r.isOccupied ? r.rent : 0));
  double get totalCollected => payments.fold<double>(0, (s, p) => s + p.amount);

  @override
  List<Object?> get props => [rooms, allRooms, paymentHistory, query];
}

/// Room operation failed with error.
class RoomError extends RoomState {
  final String message;
  final String? localizationKey;
  const RoomError(this.message, {this.localizationKey});

  @override
  List<Object?> get props => [message, localizationKey];
}

/// Room added successfully.
class RoomAdded extends RoomState {}

class RoomsImported extends RoomState {
  final int added;
  final int skipped;
  final int incomplete;
  const RoomsImported({
    required this.added,
    required this.skipped,
    this.incomplete = 0,
  });

  @override
  List<Object?> get props => [added, skipped, incomplete];
}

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
