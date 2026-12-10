import 'dart:async';

import 'package:bloc/bloc.dart';

import '../../database/store.dart';
import '../../models/payment.dart';
import '../../models/room.dart';
import 'room_event.dart';
import 'room_state.dart';
import '../../services/building_profile_service.dart';
import '../../services/local_file_service.dart';

/// BLoC for managing rooms, tenants, and rent payments.
class RoomBloc extends Bloc<RoomEvent, RoomState> {
  String _lastQuery = '';
  Timer? _dateRefresh;
  List<Room> _lastRooms = const [];
  List<Room> _lastAllRooms = const [];
  List<Payment> _lastPayments = const [];

  RoomBloc() : super(RoomInitial()) {
    on<RoomLoad>(_onLoad);
    on<RoomAdd>(_onAdd);
    on<RoomImport>(_onImport);
    on<RoomUpdate>(_onUpdate);
    on<RoomDelete>(_onDelete);
    on<RoomClearAll>(_onClearAll);
    on<RoomSeedSamples>(_onSeedSamples);
    on<RoomUpsertTenant>(_onUpsertTenant);
    on<RoomRecordPayment>(_onRecordPayment);
    on<RoomAddTenantDocuments>(_onAddTenantDocuments);
    on<RoomDeleteCustomer>(_onDeleteCustomer);
    on<RoomChangeCustomerAssignment>(_onChangeCustomerAssignment);
  }

  @override
  Future<void> close() {
    _dateRefresh?.cancel();
    return super.close();
  }

  Future<void> _reload(Emitter<RoomState> emit) async {
    final query = _lastQuery;
    final rooms = await Store.rooms(query: query);
    final allRooms = query.trim().isEmpty ? rooms : await Store.rooms();
    final payments = await Store.allPayments(includeUnpaid: true);
    if (query != _lastQuery) return;
    _lastRooms = rooms;
    _lastAllRooms = allRooms;
    _lastPayments = payments;
    if (!isClosed) {
      _dateRefresh?.cancel();
      final now = DateTime.now();
      final tomorrow = DateTime(now.year, now.month, now.day + 1);
      _dateRefresh = Timer(tomorrow.difference(now), () {
        add(RoomLoad(query: _lastQuery));
      });
    }
    _emitLoaded(emit);
  }

  void _emitLoaded(Emitter<RoomState> emit) {
    emit(
      RoomLoaded(
        _lastRooms,
        allRooms: _lastAllRooms,
        payments: _lastPayments,
        query: _lastQuery,
      ),
    );
  }

  Future<void> _onLoad(RoomLoad event, Emitter<RoomState> emit) async {
    _lastQuery = event.query;
    if (_lastRooms.isEmpty) {
      emit(RoomLoading());
    }
    try {
      await _reload(emit);
    } catch (e) {
      emit(
        RoomError(
          'Failed to load rooms: $e',
          localizationKey: 'officeLoadError',
        ),
      );
      _emitLoaded(emit);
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
      emit(RoomError(msg, localizationKey: 'officeSaveError'));
      _emitLoaded(emit);
    }
  }

  Future<void> _onImport(RoomImport event, Emitter<RoomState> emit) async {
    final ({int added, int incomplete}) result;
    try {
      result = await Store.importRooms(event.rooms);
    } catch (error) {
      emit(
        RoomError(
          'Could not import offices: $error',
          localizationKey: 'importSpreadsheetError',
        ),
      );
      _emitLoaded(emit);
      return;
    }
    emit(
      RoomsImported(
        added: result.added,
        skipped: event.rooms.length - result.added,
        incomplete: result.incomplete,
      ),
    );
    try {
      await _reload(emit);
    } catch (error) {
      emit(
        RoomError(
          'Offices were saved, but the list could not be refreshed: $error',
          localizationKey: 'officeLoadError',
        ),
      );
      _emitLoaded(emit);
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
      emit(RoomError(msg, localizationKey: 'officeSaveError'));
      _emitLoaded(emit);
    }
  }

  Future<void> _onDelete(RoomDelete event, Emitter<RoomState> emit) async {
    try {
      final room = _lastRooms.where((item) => item.id == event.id).firstOrNull;
      if (room != null) {
        await OfficeBackupService.backupRoom(_roomToBackupMap(room));
      }
      await Store.deleteRoom(event.id);
      emit(RoomDeleted());
      await _reload(emit);
    } catch (e) {
      emit(
        RoomError(
          'Failed to delete room: $e',
          localizationKey: 'officeDeleteError',
        ),
      );
      _emitLoaded(emit);
    }
  }

  Future<void> _onClearAll(RoomClearAll event, Emitter<RoomState> emit) async {
    try {
      for (final room in _lastRooms) {
        await OfficeBackupService.backupRoom(_roomToBackupMap(room));
      }
      await Store.clearAllRooms();
      _lastQuery = '';
      emit(RoomCleared());
      await _reload(emit);
    } catch (e) {
      emit(
        RoomError(
          'Failed to clear rooms: $e',
          localizationKey: 'officeClearError',
        ),
      );
      _emitLoaded(emit);
    }
  }

  Map<String, dynamic> _roomToBackupMap(Room room) => {
    'code': room.code,
    'block': room.block,
    'floor': room.floor,
    'area': room.areaValue,
    'rent': room.rentValue,
    'vat_registered': room.vatRegistered,
    'vat_rate': room.vatRate,
    'status': room.status,
    'image_path': room.imagePath,
    'room_notes': room.roomNotes,
    'tenant_name': room.tenantName,
    'tenant_phone': room.tenantPhone,
    'tenant_alternate_phone': room.tenantAlternatePhone,
    'tenant_email': room.tenantEmail,
    'tenant_id_number': room.tenantIdNumber,
    'tenant_start_date': room.tenantStartDate,
    'tenant_end_date': room.tenantEndDate,
    'duration_months': room.durationMonths,
    'next_payment_date': room.nextPaymentDate,
    'last_paid_date': room.lastPaidDate,
    'agreement_path': room.agreementPath,
    'identity_path': room.identityPath,
    'other_document_paths': room.otherDocumentPaths,
    'notes': room.notes,
  };

  Future<void> _onSeedSamples(
    RoomSeedSamples event,
    Emitter<RoomState> emit,
  ) async {
    try {
      await Store.seedSampleRooms();
      await _reload(emit);
    } catch (e) {
      emit(RoomError('Failed to load sample rooms: $e'));
      _emitLoaded(emit);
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
      emit(
        RoomError(
          'Failed to save tenant: $e',
          localizationKey: 'customerSaveError',
        ),
      );
      _emitLoaded(emit);
    }
  }

  Future<void> _onDeleteCustomer(
    RoomDeleteCustomer event,
    Emitter<RoomState> emit,
  ) async {
    try {
      await Store.deleteCustomer(event.customer);
      await _reload(emit);
    } catch (error) {
      emit(
        RoomError(
          'Could not delete the customer: $error',
          localizationKey: 'customerDeleteError',
        ),
      );
      await _onLoad(RoomLoad(query: _lastQuery), emit);
    }
  }

  Future<void> _onChangeCustomerAssignment(
    RoomChangeCustomerAssignment event,
    Emitter<RoomState> emit,
  ) async {
    try {
      await Store.changeCustomerAssignment(
        customer: event.customer,
        targetRoomId: event.targetRoomId,
        agreement: event.agreement,
      );
      emit(RoomTenantUpserted());
      await _reload(emit);
    } catch (error) {
      emit(
        RoomError(
          'Could not update the assignment: $error',
          localizationKey: 'customerAssignmentError',
        ),
      );
      await _onLoad(RoomLoad(query: _lastQuery), emit);
    }
  }

  Future<void> _onAddTenantDocuments(
    RoomAddTenantDocuments event,
    Emitter<RoomState> emit,
  ) async {
    try {
      await Store.addTenantDocuments(
        tenantId: event.tenantId,
        paths: event.paths,
      );
    } catch (error) {
      await LocalFileService.discardOtherDocuments(event.paths);
      emit(
        RoomError(
          'Failed to attach customer documents: $error',
          localizationKey: 'customerFileUploadError',
        ),
      );
      _emitLoaded(emit);
      return;
    }
    await _onLoad(RoomLoad(query: _lastQuery), emit);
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
        expectedRoom: event.expectedRoom,
        isPaid: event.isPaid,
        renewAgreement: event.renewAgreement,
      );
      emit(RoomPaymentRecorded());
      await _reload(emit);
    } catch (e) {
      emit(
        RoomError(
          'Failed to record payment: $e',
          localizationKey: 'paymentSaveError',
        ),
      );
      _emitLoaded(emit);
    }
  }
}
