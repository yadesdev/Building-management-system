import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path/path.dart' as p;

import '../bloc/room/room_bloc.dart';
import '../bloc/room/room_event.dart';
import '../bloc/room/room_state.dart';
import '../models/payment.dart';
import '../models/room.dart';
import '../localization/app_localizations.dart';
import '../services/local_file_service.dart';
import '../utils/constants.dart';
import '../utils/date_helpers.dart';
import 'document_viewer_dialog.dart';
import 'report_preview_sheet.dart';
import 'right_side_sheet.dart';
import 'rent_payment_status.dart';
import 'room_dialog.dart';
import 'tenant_dialog.dart';

/// Right-side detail panel for inspecting a room, its tenant agreement, payments, and documents/images.
class RoomDetailDialog extends StatefulWidget {
  final int roomId;
  final Room initialRoom;
  final BuildContext hostContext;
  final bool showPaymentHistory;
  final bool showCustomerDetails;

  const RoomDetailDialog({
    super.key,
    required this.roomId,
    required this.initialRoom,
    required this.hostContext,
    this.showPaymentHistory = false,
    this.showCustomerDetails = false,
  });

  static Future<void> show(
    BuildContext context, {
    required int roomId,
    required Room initialRoom,
    bool showPaymentHistory = false,
    bool showCustomerDetails = false,
  }) {
    final roomBloc = context.read<RoomBloc>();
    final width = MediaQuery.sizeOf(context).width;
    return showRightSideSheet<void>(
      context: context,
      width: width >= 1200 ? 860 : 740,
      builder: (_) => BlocProvider.value(
        value: roomBloc,
        child: RoomDetailDialog(
          roomId: roomId,
          initialRoom: initialRoom,
          hostContext: context,
          showPaymentHistory: showPaymentHistory,
          showCustomerDetails: showCustomerDetails,
        ),
      ),
    );
  }

  @override
  State<RoomDetailDialog> createState() => _RoomDetailDialogState();
}

class _RoomDetailDialogState extends State<RoomDetailDialog> {
  bool _pickingOtherDocuments = false;

  Future<void> _addOtherDocuments(int tenantId) async {
    final bloc = context.read<RoomBloc>();
    setState(() => _pickingOtherDocuments = true);
    try {
      final paths = await LocalFileService.pickOtherDocuments();
      if (paths.isEmpty) return;
      if (!mounted || bloc.isClosed) {
        await LocalFileService.discardOtherDocuments(paths);
        return;
      }
      bloc.add(RoomAddTenantDocuments(tenantId: tenantId, paths: paths));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('customerFileUploadError'))),
        );
      }
    } finally {
      if (mounted) setState(() => _pickingOtherDocuments = false);
    }
  }

  Room _resolveRoom(RoomState state) {
    if (state is RoomLoaded) {
      for (final r in state.allRooms) {
        if (r.id == widget.roomId) return r;
      }
    }
    return widget.initialRoom;
  }

  List<Payment> _resolvePayments(RoomState state) {
    if (state is RoomLoaded) {
      return state.paymentHistory
          .where((p) => p.roomId == widget.roomId)
          .toList();
    }
    return const [];
  }

  Future<void> _editRoom(Room room) async {
    final result = await RoomDialog.show(
      context,
      existingRoom: room,
      replaceCurrent: true,
    );
    if (result != null && widget.hostContext.mounted) {
      final updated = Room(
        id: room.id,
        code: result['code'] as String,
        block: result['block'] as String,
        floor: result['floor'] as String,
        area: (result['area'] as num?)?.toDouble(),
        rent: (result['rent'] as num?)?.toDouble(),
        vatRegistered: result['vat_registered'] as bool? ?? false,
        vatRate: (result['vat_rate'] as num?)?.toDouble() ?? 15,
        status: room.isOccupied ? 'Occupied' : 'Vacant',
        imagePath: result['image_path'] as String?,
        roomNotes: result['room_notes'] as String?,
      );
      widget.hostContext.read<RoomBloc>().add(
        RoomUpdate(id: room.id!, room: updated),
      );
    }
  }

  Future<void> _deleteRoom(Room room) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${context.tr('deleteOffice')} ${room.code}?'),
        content: Text(context.tr('deleteOfficeDescription')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.tr('cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.errorColor,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.tr('delete')),
          ),
        ],
      ),
    );
    if (confirm == true && mounted) {
      context.read<RoomBloc>().add(RoomDelete(id: room.id!));
      Navigator.pop(context);
    }
  }

  Future<void> _editTenant(Room room) async {
    final result = await TenantDialog.show(
      context,
      room: room,
      replaceCurrent: true,
    );
    if (result != null && widget.hostContext.mounted) {
      final remove = result['remove'] == true;
      if (remove && room.tenantId != null) {
        widget.hostContext.read<RoomBloc>().add(
          RoomChangeCustomerAssignment(customer: room),
        );
        return;
      }
      widget.hostContext.read<RoomBloc>().add(
        RoomUpsertTenant(
          roomId: room.id!,
          data: {
            'name': result['name'],
            'phone': result['phone'],
            'alternate_phone': result['alternate_phone'],
            'email': result['email'],
            'id_number': result['id_number'],
            'start_date': result['start_date'],
            'end_date': result['end_date'],
            'duration_months': result['duration_months'],
            'next_payment_date': result['next_payment_date'],
            'last_paid_date': result['last_paid_date'],
            'agreement_path': result['agreement_path'],
            'identity_path': result['identity_path'],
            'notes': result['notes'],
            'rent': result['rent'],
          },
          remove: remove,
        ),
      );
    }
  }

  Future<void> _renewAgreement(Room room, int months) async {
    final amount = room.rent * months;
    final paid = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_renewLabel(months)),
        content: Text(
          context
              .tr('confirmRenewalPayment')
              .replaceAll('{amount}', amount.toStringAsFixed(2)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.tr('cancel')),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.tr('notPaid')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.tr('paid')),
          ),
        ],
      ),
    );
    if (paid == null || !mounted) return;
    _savePayment(
      room,
      amount: amount,
      months: months,
      notes: 'Agreement renewal',
      isPaid: paid,
      renewAgreement: true,
    );
  }

  void _savePayment(
    Room room, {
    required double amount,
    required int months,
    required String notes,
    bool isPaid = true,
    bool renewAgreement = false,
  }) {
    context.read<RoomBloc>().add(
      RoomRecordPayment(
        roomId: room.id!,
        tenantName: room.tenantName ?? '',
        amount: amount,
        paidDate: DateHelpers.formatDate(DateHelpers.today()),
        periodMonths: months,
        notes: notes,
        expectedRoom: room,
        isPaid: isPaid,
        renewAgreement: renewAgreement,
      ),
    );
  }

  Future<void> _recordPayment(Room room) async {
    int periodMonths = 1;
    var amountText = room.rent.toStringAsFixed(2);
    var notes = '';
    final formKey = GlobalKey<FormState>();

    final confirmed = await showRightSideSheet<bool>(
      context: context,
      width: 450,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => RightSideSheetLayout(
          title: context.tr('recordRentPayment'),
          subtitle:
              '${context.tr('office')} ${room.code} · ${room.tenantName ?? ''}',
          icon: Icons.payments_outlined,
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: formKey,
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('paymentPeriod'),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final m in const [1, 3, 6])
                          ChoiceChip(
                            label: Text(rentMonthsLabel(context, m)),
                            selected: periodMonths == m,
                            onSelected: (_) {
                              setLocal(() {
                                periodMonths = m;
                                amountText = (room.rent * m).toStringAsFixed(2);
                              });
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      key: ValueKey(periodMonths),
                      initialValue: amountText,
                      onChanged: (value) => amountText = value,
                      validator: (value) {
                        final amount = double.tryParse(value?.trim() ?? '');
                        return amount == null || !amount.isFinite || amount < 0
                            ? context.tr('validAmountRequired')
                            : null;
                      },
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: context.tr('amountReceived'),
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      onChanged: (value) => notes = value,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: context.tr('paymentReference'),
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          footer: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(context.tr('cancel')),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: () {
                  if (formKey.currentState!.validate()) {
                    Navigator.pop(ctx, true);
                  }
                },
                icon: const Icon(Icons.check_rounded, size: 18),
                label: Text(context.tr('savePayment')),
              ),
            ],
          ),
        ),
      ),
    );

    if (confirmed == true && mounted) {
      _savePayment(
        room,
        amount: double.parse(amountText.trim()),
        months: periodMonths,
        notes: notes.trim(),
      );
    }
  }

  void _openDocViewer(String title, String path) {
    DocumentViewerDialog.show(context, title: title, filePath: path);
  }

  Future<void> _quickAttach(Room room, String slot) async {
    try {
      final path = await LocalFileService.pickAndStoreFile(
        type: slot == 'room_photo' ? FileType.image : FileType.any,
        prefix: slot,
      );
      if (path == null || !mounted) return;

      if (slot == 'room_photo') {
        final updated = Room(
          id: room.id,
          code: room.code,
          block: room.block,
          floor: room.floor,
          area: room.areaValue,
          rent: room.rentValue,
          vatRegistered: room.vatRegistered,
          vatRate: room.vatRate,
          status: room.isOccupied ? 'Occupied' : 'Vacant',
          imagePath: path,
          roomNotes: room.roomNotes,
        );
        context.read<RoomBloc>().add(RoomUpdate(id: room.id!, room: updated));
      } else if (room.isOccupied) {
        context.read<RoomBloc>().add(
          RoomUpsertTenant(
            roomId: room.id!,
            data: {
              'name': room.tenantName ?? '',
              'phone': room.tenantPhone ?? '',
              'email': room.tenantEmail ?? '',
              'id_number': room.tenantIdNumber ?? '',
              'start_date': room.tenantStartDate ?? '',
              'end_date': room.tenantEndDate ?? '',
              'duration_months': room.durationMonths ?? 3,
              'next_payment_date': room.nextPaymentDate ?? '',
              'last_paid_date': room.lastPaidDate ?? '',
              'agreement_path': slot == 'agreement' ? path : room.agreementPath,
              'identity_path': slot == 'identity' ? path : room.identityPath,
              'notes': room.notes ?? '',
              'rent': room.rentValue,
            },
          ),
        );
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context
                  .tr('fileSavedLocally')
                  .replaceAll('{file}', p.basename(path)),
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('customerFileUploadError'))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<RoomBloc, RoomState>(
      buildWhen: (_, current) => current is RoomLoaded,
      builder: (context, state) {
        final room = _resolveRoom(state);
        final historyEntries = _resolvePayments(state);
        final payments = historyEntries.where((entry) => entry.isPaid).toList();
        final isOccupied = room.isOccupied;
        final covered = room.isRentCovered(
          hasRecordedPayment: payments.any(
            (payment) => payment.confirmsLastPaymentFor(room),
          ),
        );
        final daysLeft = room.daysUntilAgreementExpiry();
        final overdueDays = room.daysOverduePayment();
        final status = room.effectiveStatus();
        final (bg, fg) = _statusColors(status);
        final hasDetails =
            room.vatRegistered ||
            LocalFileService.isImagePath(room.imagePath) ||
            (room.roomNotes?.isNotEmpty ?? false);
        return RightSideSheetLayout(
          title: '${context.tr('room')} ${room.code}',
          subtitle: room.location,
          icon: Icons.meeting_room_rounded,
          badge: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              localizedOfficeStatus(context, status),
              style: TextStyle(
                color: fg,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          body: DefaultTabController(
            length: 4,
            initialIndex: widget.showPaymentHistory
                ? 2
                : widget.showCustomerDetails
                ? 1
                : 0,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final scrollTabs = constraints.maxWidth < 520;
                final padding = constraints.maxWidth >= 720 ? 20.0 : 12.0;
                return Column(
                  children: [
                    Material(
                      color: Colors.white,
                      child: TabBar(
                        isScrollable: scrollTabs,
                        tabAlignment: scrollTabs
                            ? TabAlignment.start
                            : TabAlignment.fill,
                        labelPadding: EdgeInsets.symmetric(
                          horizontal: scrollTabs ? 9 : 12,
                        ),
                        labelColor: AppColors.primary,
                        unselectedLabelColor: Colors.black54,
                        indicatorColor: AppColors.primary,
                        tabs: [
                          _detailTab(Icons.dashboard_outlined, 'overview'),
                          _detailTab(
                            Icons.person_outline_rounded,
                            'customerTab',
                          ),
                          _detailTab(Icons.payments_outlined, 'paymentsTab'),
                          _detailTab(Icons.folder_outlined, 'filesTab'),
                        ],
                      ),
                    ),
                    Expanded(
                      child: TabBarView(
                        children: [
                          ListView(
                            key: const PageStorageKey('room-overview'),
                            padding: EdgeInsets.all(padding),
                            children: [
                              if (isOccupied &&
                                  (room.isAgreementExpired() ||
                                      room.isAgreementExpiringSoon() ||
                                      room.isPaymentOverdue())) ...[
                                _buildAlertBanner(room, daysLeft, overdueDays),
                                const SizedBox(height: 12),
                              ],
                              _buildOverviewStrip(room),
                              if (room.needsOfficeDetails) ...[
                                const SizedBox(height: 12),
                                _card(
                                  title: context.tr('officeNeedsDetails'),
                                  icon: Icons.info_outline_rounded,
                                  child: Text(
                                    room.missingOfficeDetailKeys
                                        .map(context.tr)
                                        .join(' · '),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 12),
                              _buildOfficeActions(room, payments, covered),
                              if (hasDetails) ...[
                                const SizedBox(height: 12),
                                _buildRoomInfoCard(room),
                              ],
                            ],
                          ),
                          ListView(
                            key: const PageStorageKey('room-customer'),
                            padding: EdgeInsets.all(padding),
                            children: [_buildTenantCard(room, daysLeft)],
                          ),
                          ListView(
                            key: const PageStorageKey('room-payments'),
                            padding: EdgeInsets.all(padding),
                            children: [
                              if (isOccupied) ...[
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    _buildRentAction(room, covered),
                                    OutlinedButton.icon(
                                      onPressed: () =>
                                          ReportPreviewSheet.openForRoom(
                                            context,
                                            room: room,
                                            payments: payments,
                                            initialMonths: 3,
                                            replaceCurrent: true,
                                          ),
                                      icon: const Icon(
                                        Icons.picture_as_pdf_outlined,
                                        size: 18,
                                      ),
                                      label: Text(
                                        context.tr('threeMonthReport'),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                              ],
                              _buildPaymentHistoryCard(historyEntries),
                            ],
                          ),
                          ListView(
                            key: const PageStorageKey('room-files'),
                            padding: EdgeInsets.all(padding),
                            children: [
                              _buildDocumentsCard(room),
                              if (room.isOccupied && room.tenantId != null) ...[
                                const SizedBox(height: 12),
                                _buildOtherDocumentsCard(room),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  Tab _detailTab(IconData icon, String label) => Tab(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 17),
        const SizedBox(width: 6),
        Flexible(child: Text(context.tr(label))),
      ],
    ),
  );

  Widget _buildRentAction(Room room, bool covered) {
    return covered
        ? Chip(
            avatar: const Icon(
              Icons.check_circle_outline,
              color: AppColors.successColor,
              size: 18,
            ),
            label: Text(
              context
                  .tr('rentPaidUntil')
                  .replaceAll('{date}', room.nextPaymentDate!),
            ),
            backgroundColor: const Color(0xffe8f4ef),
            side: BorderSide.none,
          )
        : FilledButton.icon(
            onPressed: room.isOccupied
                ? () => _recordPayment(room)
                : () => _editTenant(room),
            icon: Icon(
              room.isOccupied
                  ? Icons.payments_outlined
                  : Icons.person_add_outlined,
              size: 18,
            ),
            label: Text(
              room.isOccupied
                  ? context.tr('recordRentPayment')
                  : context.tr('assignTenantAgreement'),
            ),
          );
  }

  Widget _buildOfficeActions(Room room, List<Payment> payments, bool covered) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderColor),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _buildRentAction(room, covered),
          OutlinedButton.icon(
            onPressed: () => _editRoom(room),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: Text(context.tr('editRoomTitle')),
          ),
          OutlinedButton.icon(
            onPressed: () => ReportPreviewSheet.openForRoom(
              context,
              room: room,
              payments: payments,
              replaceCurrent: true,
            ),
            icon: const Icon(Icons.print_outlined, size: 18),
            label: Text(context.tr('reportPdf')),
          ),
          MenuAnchor(
            builder: (context, controller, _) => IconButton.outlined(
              tooltip: MaterialLocalizations.of(context).showMenuTooltip,
              onPressed: () =>
                  controller.isOpen ? controller.close() : controller.open(),
              icon: const Icon(Icons.more_horiz_rounded),
            ),
            menuChildren: [
              MenuItemButton(
                onPressed: () => _deleteRoom(room),
                leadingIcon: const Icon(
                  Icons.delete_outline,
                  color: AppColors.errorColor,
                ),
                child: Text(context.tr('deleteRoom')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAlertBanner(Room room, int? daysLeft, int overdueDays) {
    final messages = <String>[];
    final amharic = context.appLocale.languageCode == 'am';
    if (room.isAgreementExpired() && daysLeft != null) {
      messages.add(
        amharic
            ? 'ክፍል ${room.code} የኪራይ ስምምነቱ በ ${room.tenantEndDate} አብቅቷል (${daysLeft.abs()} ቀናት በፊት).'
            : 'Office ${room.code} rental agreement expired on ${room.tenantEndDate} (${daysLeft.abs()} days ago).',
      );
    } else if (room.isAgreementExpiringSoon() && daysLeft != null) {
      messages.add(
        amharic
            ? 'ክፍል ${room.code} የኪራይ ስምምነቱ በ ${room.tenantEndDate} ያበቃል ($daysLeft ቀናት ቀርተዋል).'
            : 'Office ${room.code} has a rental agreement expiring after ${room.tenantEndDate} ($daysLeft days left).',
      );
    }
    if (room.isPaymentOverdue()) {
      messages.add(
        amharic
            ? 'የኪራይ ክፍያው በ ${room.nextPaymentDate} ዘግይቷል ($overdueDays ቀናት).'
            : 'Rent payment passed due date (${room.nextPaymentDate}) by $overdueDays days.',
      );
    }

    final isUrgent = room.isAgreementExpired() || room.isPaymentOverdue();
    final bg = isUrgent ? const Color(0xfffef2f2) : const Color(0xfffffbeb);
    final border = isUrgent ? const Color(0xfffecaca) : const Color(0xfffde68a);
    final fg = isUrgent ? const Color(0xffb91c1c) : const Color(0xffb45309);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.notifications_active_rounded, color: fg),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: messages
                  .map(
                    (m) => Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text(
                        m,
                        style: TextStyle(
                          color: fg,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRoomInfoCard(Room room) {
    final hasPhoto = LocalFileService.isImagePath(room.imagePath);

    return _card(
      title: context.tr('officeDetails'),
      icon: Icons.apartment_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasPhoto) ...[
            GestureDetector(
              onTap: () => _openDocViewer(
                '${context.tr('roomPhoto')} · ${room.code}',
                room.imagePath!,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    Image.file(
                      File(room.imagePath!),
                      height: 150,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox(
                        height: 150,
                        child: Center(child: Icon(Icons.broken_image_outlined)),
                      ),
                    ),
                    Container(
                      margin: const EdgeInsets.all(8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.zoom_in,
                            color: Colors.white,
                            size: 15,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            context.tr('clickToView'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (room.vatRegistered) ...[
            _infoRow(
              '${context.tr('vat')} (${room.vatRate.toStringAsFixed(0)}%)',
              room.vatAmount.toStringAsFixed(2),
            ),
            _infoRow(
              context.tr('includingVat'),
              room.rentIncludingVat.toStringAsFixed(2),
            ),
          ],
          if (room.roomNotes != null && room.roomNotes!.isNotEmpty)
            _infoRow(context.tr('leaseNotes'), room.roomNotes!),
        ],
      ),
    );
  }

  Widget _buildDocumentsCard(Room room) {
    return _card(
      title: context.tr('offlineFiles'),
      icon: Icons.folder_outlined,
      child: Column(
        children: [
          _docTile(
            title: context.tr('roomPhoto'),
            path: room.imagePath,
            emptyLabel: context.tr('noOfficePhoto'),
            icon: Icons.photo_library_outlined,
            onUpload: () => _quickAttach(room, 'room_photo'),
          ),
          const Divider(height: 18),
          _docTile(
            title: context.tr('leaseAgreementDocument'),
            path: room.agreementPath,
            emptyLabel: room.isOccupied
                ? context.tr('noRentalAgreement')
                : context.tr('attachLeaseNeedsTenant'),
            icon: Icons.description_outlined,
            onUpload: room.isOccupied
                ? () => _quickAttach(room, 'agreement')
                : null,
          ),
          const Divider(height: 18),
          _docTile(
            title: context.tr('customerIdNumber'),
            path: room.identityPath,
            emptyLabel: room.isOccupied
                ? context.tr('noCustomerId')
                : context.tr('attachIdNeedsTenant'),
            icon: Icons.badge_outlined,
            onUpload: room.isOccupied
                ? () => _quickAttach(room, 'identity')
                : null,
          ),
        ],
      ),
    );
  }

  Widget _buildOtherDocumentsCard(Room room) {
    return _card(
      title: context.tr('otherCustomerDocuments'),
      icon: Icons.folder_shared_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final path in room.otherDocumentPaths) ...[
            _docTile(
              title: p.basename(path),
              path: path,
              emptyLabel: '',
              icon: Icons.description_outlined,
              showFilename: false,
            ),
            const Divider(height: 16),
          ],
          OutlinedButton.icon(
            onPressed: _pickingOtherDocuments
                ? null
                : () => _addOtherDocuments(room.tenantId!),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(context.tr('addOtherDocument')),
          ),
        ],
      ),
    );
  }

  Widget _docTile({
    required String title,
    required String? path,
    required String emptyLabel,
    required IconData icon,
    VoidCallback? onUpload,
    bool showFilename = true,
  }) {
    final hasFile = path != null && path.isNotEmpty;
    final exists = hasFile && File(path).existsSync();
    final isImg = exists && LocalFileService.isImagePath(path);
    final isPdf = exists && LocalFileService.isPdfPath(path);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (isImg)
          GestureDetector(
            onTap: () => _openDocViewer(title, path),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.file(
                File(path),
                width: 48,
                height: 48,
                fit: BoxFit.cover,
              ),
            ),
          )
        else
          GestureDetector(
            onTap: exists ? () => _openDocViewer(title, path) : onUpload,
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AppColors.lightSurface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.borderColor),
              ),
              child: Icon(
                isPdf ? Icons.picture_as_pdf_rounded : icon,
                color: exists
                    ? (isPdf ? const Color(0xffb91c1c) : AppColors.primary)
                    : Colors.black38,
              ),
            ),
          ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              if (showFilename)
                Text(
                  hasFile ? p.basename(path) : emptyLabel,
                  style: TextStyle(
                    fontSize: 12,
                    color: hasFile ? Colors.black87 : Colors.black38,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              if (hasFile)
                Text(
                  exists
                      ? '${context.tr('storedOffline')} · ${LocalFileService.formatFileSize(path)}'
                      : context.tr('customerFileMissing'),
                  style: TextStyle(
                    fontSize: 11,
                    color: exists
                        ? AppColors.successColor
                        : AppColors.errorColor,
                  ),
                ),
            ],
          ),
        ),
        if (exists)
          IconButton(
            tooltip: context
                .tr('customerViewDocument')
                .replaceAll('{document}', title),
            onPressed: () => _openDocViewer(title, path),
            icon: const Icon(Icons.visibility_outlined, size: 20),
          ),
        if (onUpload != null)
          Tooltip(
            message: context
                .tr(
                  hasFile
                      ? 'customerReplaceDocument'
                      : 'customerAttachDocument',
                )
                .replaceAll('{document}', title),
            child: IconButton.filledTonal(
              onPressed: onUpload,
              icon: const Icon(Icons.upload_file_outlined, size: 20),
            ),
          ),
      ],
    );
  }

  String _renewLabel(int months) => context
      .tr('renewForMonths')
      .replaceAll('{period}', rentMonthsLabel(context, months));

  Widget _buildTenantCard(Room room, int? daysLeft) {
    if (!room.isOccupied) {
      return _card(
        title: context.tr('tenantAndLease'),
        icon: Icons.assignment_ind_outlined,
        child: Text(
          context.tr('officeCurrentlyVacant'),
          style: TextStyle(color: Colors.black54),
        ),
        trailing: TextButton(
          onPressed: () => _editTenant(room),
          child: Text(context.tr('assignTenant')),
        ),
      );
    }

    final durationLabel = room.durationMonths != null
        ? rentMonthsLabel(context, room.durationMonths!)
        : context.tr('leaseCustomDuration');
    return _card(
      title: context.tr('tenantAndLease'),
      icon: Icons.assignment_ind_outlined,
      trailing: TextButton.icon(
        onPressed: () => _editTenant(room),
        icon: const Icon(Icons.edit_outlined, size: 16),
        label: Text(context.tr('edit')),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const CircleAvatar(
                radius: 21,
                backgroundColor: Color(0xffe8f4ef),
                foregroundColor: AppColors.primary,
                child: Icon(Icons.person_outline_rounded),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  room.tenantName!,
                  style: const TextStyle(
                    color: AppColors.textDark,
                    fontWeight: FontWeight.w700,
                    fontSize: 17,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _infoRow(
            context.tr('phone'),
            (room.tenantPhone?.isNotEmpty == true) ? room.tenantPhone! : '—',
          ),
          if (room.tenantAlternatePhone?.isNotEmpty == true)
            _infoRow(context.tr('alternatePhone'), room.tenantAlternatePhone!),
          _infoRow(
            context.tr('customerEmail'),
            (room.tenantEmail?.isNotEmpty == true) ? room.tenantEmail! : '—',
          ),
          _infoRow(
            context.tr('customerIdNumber'),
            (room.tenantIdNumber?.isNotEmpty == true)
                ? room.tenantIdNumber!
                : '—',
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            decoration: BoxDecoration(
              color: AppColors.lightSurface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _infoRow(context.tr('agreementDuration'), durationLabel),
                _infoRow(context.tr('startDate'), room.tenantStartDate ?? '—'),
                _infoRow(context.tr('endDate'), room.tenantEndDate ?? '—'),
                _infoRow(
                  context.tr('contractValue'),
                  room.totalContractValue.toStringAsFixed(0),
                ),
                if (daysLeft != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _renewalStatus(daysLeft),
                  ),
              ],
            ),
          ),
          if (room.lastPaidDate?.isNotEmpty == true ||
              room.notes?.isNotEmpty == true)
            const SizedBox(height: 12),
          if (room.lastPaidDate != null && room.lastPaidDate!.isNotEmpty)
            _infoRow(context.tr('lastPaymentDate'), room.lastPaidDate!),
          if (room.notes != null && room.notes!.isNotEmpty)
            _infoRow(context.tr('leaseNotes'), room.notes!),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _renewAgreement(room, 3),
                icon: const Icon(Icons.autorenew_rounded, size: 18),
                label: Text(_renewLabel(3)),
              ),
              OutlinedButton.icon(
                onPressed: () => _renewAgreement(room, 6),
                icon: const Icon(Icons.autorenew_rounded, size: 18),
                label: Text(_renewLabel(6)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _renewalStatus(int daysLeft) {
    final isExpired = daysLeft < 0;
    final isUrgent = daysLeft <= 5;
    final color = isExpired
        ? const Color(0xffb91c1c)
        : isUrgent
        ? const Color(0xffb45309)
        : const Color(0xff287354);
    final background = isExpired
        ? const Color(0xfffee2e2)
        : isUrgent
        ? const Color(0xfffef3c7)
        : const Color(0xffe8f4ef);
    final label = isExpired
        ? context
              .tr(daysLeft.abs() == 1 ? 'expiredOneDayAgo' : 'expiredDaysAgo')
              .replaceAll('{days}', '${daysLeft.abs()}')
        : daysLeft == 0
        ? context.tr('renewalDueToday')
        : context
              .tr(daysLeft == 1 ? 'renewalInOneDay' : 'renewalInDays')
              .replaceAll('{days}', '$daysLeft');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildPaymentHistoryCard(List<Payment> payments) {
    return _card(
      title: '${context.tr('paymentHistory')} (${payments.length})',
      icon: Icons.receipt_long_outlined,
      child: payments.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                context.tr('noPaymentActivity'),
                style: TextStyle(color: Colors.black54, fontSize: 13),
              ),
            )
          : Column(
              spacing: 8,
              children: payments.map((pay) {
                final notes = switch (pay.notes) {
                  'Agreement renewal' => context.tr('agreementRenewal'),
                  'Marked paid from dashboard alert' => context.tr(
                    'dashboardAlertPayment',
                  ),
                  _ => pay.notes,
                };
                final foreground = pay.isPaid
                    ? AppColors.successColor
                    : const Color(0xff854d0e);
                return Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.lightSurface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.borderColor),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: pay.isPaid
                            ? const Color(0xffe8f4ef)
                            : const Color(0xfffff7df),
                        foregroundColor: foreground,
                        child: Icon(
                          pay.isPaid
                              ? Icons.check_rounded
                              : Icons.schedule_rounded,
                          size: 17,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${pay.isPaid ? '${context.tr('paid')} · ${pay.amount.toStringAsFixed(2)}' : context.tr('notPaid')} · ${rentMonthsLabel(context, pay.periodMonths)}',
                              style: TextStyle(
                                color: foreground,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            if (pay.tenantName.isNotEmpty)
                              Text(
                                pay.tenantName,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textDark,
                                ),
                              ),
                            if (pay.dueDate != null)
                              Text(
                                '${context.tr('paymentDue')} · ${pay.dueDate}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.black54,
                                ),
                              ),
                            Text(
                              notes.isEmpty
                                  ? pay.paidDate
                                  : '${pay.paidDate} · $notes',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
    );
  }

  Widget _card({
    required String title,
    required IconData icon,
    required Widget child,
    Widget? trailing,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: const Color(0xffe8f4ef),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: AppColors.primary, size: 18),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.textDark,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _buildOverviewStrip(Room room) {
    final metrics = [
      (
        context.tr('monthlyRent'),
        room.rentValue?.toStringAsFixed(0) ?? '—',
        Icons.payments_outlined,
      ),
      (
        context.tr('area'),
        room.areaValue == null ? '—' : '${room.area.toStringAsFixed(0)} m²',
        Icons.square_foot_rounded,
      ),
      if (room.isOccupied)
        (
          context.tr('nextPaymentDue'),
          room.nextPaymentDate?.isNotEmpty == true
              ? room.nextPaymentDate!
              : '—',
          Icons.event_outlined,
        ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 10.0;
        final columns = constraints.maxWidth >= 540 ? metrics.length : 2;
        final itemWidth =
            (constraints.maxWidth - gap * (columns - 1)) / columns;

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (index, (label, value, icon)) in metrics.indexed)
              Container(
                width: columns == 2 && index == 2
                    ? constraints.maxWidth
                    : itemWidth,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: index == 0 ? AppColors.darkSurface : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: index == 0
                            ? Colors.white.withValues(alpha: 0.12)
                            : const Color(0xffe8f4ef),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Icon(
                          icon,
                          color: index == 0
                              ? AppColors.accentLight
                              : AppColors.primary,
                          size: 18,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        color: index == 0
                            ? AppColors.accentLight
                            : Colors.black54,
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        value,
                        style: TextStyle(
                          color: index == 0 ? Colors.white : AppColors.textDark,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: const TextStyle(color: Colors.black54, fontSize: 13),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  static (Color, Color) _statusColors(String status) {
    switch (status) {
      case 'Agreement Expired':
      case 'Payment Overdue':
        return (const Color(0xfffee2e2), const Color(0xffb91c1c));
      case 'Expiring Soon':
        return (const Color(0xfffef3c7), const Color(0xffb45309));
      case 'Occupied':
        return (const Color(0xffe8f4ef), const Color(0xff287354));
      default:
        return (const Color(0xfff2f3f2), Colors.black54);
    }
  }
}
