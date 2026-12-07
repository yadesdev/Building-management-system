import 'package:bloc/bloc.dart';

import '../../database/store.dart';
import '../../models/payment.dart';
import '../../models/room.dart';
import 'room_event.dart';
import 'room_state.dart';

/// BLoC for managing rooms, tenants, and rent payments.
class RoomBloc extends Bloc<RoomEvent, RoomState> {
  String _lastQuery = '';
  List<Room> _lastRooms = const [];
  List<Payment> _lastPayments = const [];

  RoomBloc() : super(RoomInitial()) {
    on<RoomLoad>(_onLoad);
    on<RoomAdd>(_onAdd);
    on<RoomUpdate>(_onUpdate);
    on<RoomDelete>(_onDelete);
    on<RoomClearAll>(_onClearAll);
    on<RoomSeedSamples>(_onSeedSamples);
    on<RoomUpsertTenant>(_onUpsertTenant);
    on<RoomRecordPayment>(_onRecordPayment);
  }

  Future<void> _reload(Emitter<RoomState> emit) async {
    _lastRooms = await Store.rooms(query: _lastQuery);
    _lastPayments = await Store.allPayments();
    emit(RoomLoaded(_lastRooms, payments: _lastPayments, query: _lastQuery));
  }

  Future<void> _onLoad(RoomLoad event, Emitter<RoomState> emit) async {
    _lastQuery = event.query;
    if (_lastRooms.isEmpty) {
      emit(RoomLoading());
    }
    try {
      await _reload(emit);
    } catch (e) {
      emit(RoomError('Failed to load rooms: $e'));
      emit(RoomLoaded(_lastRooms, payments: _lastPayments, query: _lastQuery));
    }
  }

  Future<void> _onAdd(RoomAdd event, Emitter<RoomState> emit) async {
    try {
      await Store.insertRoom(event.room);
      emit(RoomAdded());
      await _reload(emit);
    } catch (e) {
      final msg = e.toString().contains('UNIQUE')
          ? 'Room "${event.room.code}" already exists.'
          : 'Failed to add room: $e';
      emit(RoomError(msg));
      emit(RoomLoaded(_lastRooms, payments: _lastPayments, query: _lastQuery));
    }
  }

  Future<void> _onUpdate(RoomUpdate event, Emitter<RoomState> emit) async {
    try {
      await Store.updateRoom(event.id, event.room);
      emit(RoomUpdated());
      await _reload(emit);
    } catch (e) {
      final msg = e.toString().contains('UNIQUE')
          ? 'Room "${event.room.code}" already exists.'
          : 'Failed to update room: $e';
      emit(RoomError(msg));
      emit(RoomLoaded(_lastRooms, payments: _lastPayments, query: _lastQuery));
    }
  }

  Future<void> _onDelete(RoomDelete event, Emitter<RoomState> emit) async {
    try {
      await Store.deleteRoom(event.id);
      emit(RoomDeleted());
      await _reload(emit);
    } catch (e) {
      emit(RoomError('Failed to delete room: $e'));
      emit(RoomLoaded(_lastRooms, payments: _lastPayments, query: _lastQuery));
    }
  }

  Future<void> _onClearAll(RoomClearAll event, Emitter<RoomState> emit) async {
    try {
      await Store.clearAllRooms();
      _lastQuery = '';
      emit(RoomCleared());
      await _reload(emit);
    } catch (e) {
      emit(RoomError('Failed to clear rooms: $e'));
      emit(RoomLoaded(_lastRooms, payments: _lastPayments, query: _lastQuery));
    }
  }

  Future<void> _onSeedSamples(
    RoomSeedSamples event,
    Emitter<RoomState> emit,
  ) async {
    try {
      await Store.seedSampleRooms();
      await _reload(emit);
    } catch (e) {
      emit(RoomError('Failed to load sample rooms: $e'));
      emit(RoomLoaded(_lastRooms, payments: _lastPayments, query: _lastQuery));
    }
  }

  Future<void> _onUpsertTenant(
    RoomUpsertTenant event,
    Emitter<RoomState> emit,
  ) async {
    try {
      await Store.upsertTenant(event.roomId, event.data, remove: event.remove);
      emit(RoomTenantUpserted());
      await _reload(emit);
    } catch (e) {
      emit(RoomError('Failed to save tenant: $e'));
      emit(RoomLoaded(_lastRooms, payments: _lastPayments, query: _lastQuery));
    }
  }

  Future<void> _onRecordPayment(
    RoomRecordPayment event,
    Emitter<RoomState> emit,
  ) async {
    try {
      await Store.recordPayment(
        roomId: event.roomId,
        tenantName: event.tenantName,
        amount: event.amount,
        paidDate: event.paidDate,
        periodMonths: event.periodMonths,
        nextPaymentDate: event.nextPaymentDate,
        notes: event.notes,
      );
      emit(RoomPaymentRecorded());
      await _reload(emit);
    } catch (e) {
      emit(RoomError('Failed to record payment: $e'));
      emit(RoomLoaded(_lastRooms, payments: _lastPayments, query: _lastQuery));
    }
  }
}
