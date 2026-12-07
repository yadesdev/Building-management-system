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
import 'room_dialog.dart';
import 'tenant_dialog.dart';

/// Right-side detail panel for inspecting a room, its tenant agreement, payments, and documents/images.
class RoomDetailDialog extends StatefulWidget {
  final int roomId;
  final Room initialRoom;
  final BuildContext hostContext;

  const RoomDetailDialog({
    super.key,
    required this.roomId,
    required this.initialRoom,
    required this.hostContext,
  });

  static Future<void> show(
    BuildContext context, {
    required int roomId,
    required Room initialRoom,
  }) {
    final roomBloc = context.read<RoomBloc>();
    final width = MediaQuery.sizeOf(context).width;
    return showRightSideSheet<void>(
      context: context,
      width: width >= 900 ? width * 0.52 : 780,
      builder: (_) => BlocProvider.value(
        value: roomBloc,
        child: RoomDetailDialog(
          roomId: roomId,
          initialRoom: initialRoom,
          hostContext: context,
        ),
      ),
    );
  }

  @override
  State<RoomDetailDialog> createState() => _RoomDetailDialogState();
}

class _RoomDetailDialogState extends State<RoomDetailDialog> {
  Room _resolveRoom(RoomState state) {
    if (state is RoomLoaded) {
      for (final r in state.rooms) {
        if (r.id == widget.roomId) return r;
      }
    }
    return widget.initialRoom;
  }

  List<Payment> _resolvePayments(RoomState state) {
    if (state is RoomLoaded) {
      return state.payments.where((p) => p.roomId == widget.roomId).toList();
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
        area: (result['area'] as num).toDouble(),
        rent: (result['rent'] as num).toDouble(),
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
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.errorColor,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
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
      widget.hostContext.read<RoomBloc>().add(
        RoomUpsertTenant(
          roomId: room.id!,
          data: {
            'name': result['name'],
            'phone': result['phone'],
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
    final baseEnd = room.endDateParsed;
    final today = DateHelpers.today();
    final newStart = (baseEnd != null && !baseEnd.isBefore(today))
        ? baseEnd
        : today;
    final newEnd = DateHelpers.addMonths(newStart, months);
    final nextDue =
        room.nextPaymentDateParsed == null ||
            room.nextPaymentDateParsed!.isBefore(today)
        ? DateHelpers.addMonths(today, 1)
        : room.nextPaymentDateParsed!;

    context.read<RoomBloc>().add(
      RoomUpsertTenant(
        roomId: room.id!,
        data: {
          'name': room.tenantName ?? '',
          'phone': room.tenantPhone ?? '',
          'email': room.tenantEmail ?? '',
          'id_number': room.tenantIdNumber ?? '',
          'start_date': DateHelpers.formatDate(newStart),
          'end_date': DateHelpers.formatDate(newEnd),
          'duration_months': months,
          'next_payment_date': DateHelpers.formatDate(nextDue),
          'last_paid_date': room.lastPaidDate ?? '',
          'agreement_path': room.agreementPath,
          'identity_path': room.identityPath,
          'notes': room.notes ?? '',
          'rent': room.rent,
        },
      ),
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${context.tr('office')} ${room.code} agreement renewed for $months months until ${DateHelpers.formatDate(newEnd)}.',
          ),
        ),
      );
    }
  }

  Future<void> _recordPayment(Room room) async {
    int periodMonths = 1;
    final amountController = TextEditingController(
      text: room.rent.toStringAsFixed(0),
    );
    final notesController = TextEditingController();

    final confirmed = await showRightSideSheet<bool>(
      context: context,
      width: 450,
      replaceCurrent: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => RightSideSheetLayout(
          title: 'Record Rent Payment',
          subtitle:
              '${context.tr('office')} ${room.code} · ${room.tenantName ?? ''}',
          icon: Icons.payments_outlined,
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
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
                  const Text(
                    'Payment Period',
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
                          label: Text(m == 1 ? '1 Month' : '$m Months'),
                          selected: periodMonths == m,
                          onSelected: (_) {
                            setLocal(() {
                              periodMonths = m;
                              amountController.text = (room.rent * m)
                                  .toStringAsFixed(0);
                            });
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: amountController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Amount received',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: notesController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Reference / notes (optional)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
          footer: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: () => Navigator.pop(ctx, true),
                icon: const Icon(Icons.check_rounded, size: 18),
                label: const Text('Save payment'),
              ),
            ],
          ),
        ),
      ),
    );

    final amount = double.tryParse(amountController.text.trim()) ?? room.rent;
    final payNotes = notesController.text.trim();
    amountController.dispose();
    notesController.dispose();

    if (confirmed == true && widget.hostContext.mounted) {
      final today = DateHelpers.today();
      final currentDue = room.nextPaymentDateParsed;
      final base = (currentDue != null && currentDue.isAfter(today))
          ? currentDue
          : today;
      final newNextDue = DateHelpers.addMonths(base, periodMonths);

      widget.hostContext.read<RoomBloc>().add(
        RoomRecordPayment(
          roomId: room.id!,
          tenantName: room.tenantName ?? '',
          amount: amount,
          paidDate: DateHelpers.formatDate(today),
          periodMonths: periodMonths,
          nextPaymentDate: DateHelpers.formatDate(newNextDue),
          notes: payNotes,
        ),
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
          area: room.area,
          rent: room.rent,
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
              'rent': room.rent,
            },
          ),
        );
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Saved ${p.basename(path)} locally.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed to upload file: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<RoomBloc, RoomState>(
      builder: (context, state) {
        final room = _resolveRoom(state);
        final payments = _resolvePayments(state);
        final isOccupied = room.isOccupied;
        final daysLeft = room.daysUntilAgreementExpiry();
        final overdueDays = room.daysOverduePayment();
        final status = room.effectiveStatus();
        final (bg, fg) = _statusColors(status);
        final compactHeader = MediaQuery.sizeOf(context).width < 1150;

        return RightSideSheetLayout(
          title: '${context.tr('room')} ${room.code}',
          subtitle:
              '${room.block} · ${room.floor} · ${room.area.toStringAsFixed(0)} m²',
          icon: Icons.meeting_room_rounded,
          badge: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              status,
              style: TextStyle(
                color: fg,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          headerActions: [
            if (compactHeader) ...[
              IconButton(
                tooltip: context.tr('reportPdf'),
                onPressed: () => ReportPreviewSheet.openForRoom(
                  context,
                  room: room,
                  payments: payments,
                  replaceCurrent: true,
                ),
                icon: const Icon(Icons.print_outlined),
              ),
              IconButton(
                tooltip: context.tr('editRoomTitle'),
                onPressed: () => _editRoom(room),
                icon: const Icon(Icons.edit_outlined),
              ),
            ] else ...[
              OutlinedButton.icon(
                onPressed: () => ReportPreviewSheet.openForRoom(
                  context,
                  room: room,
                  payments: payments,
                  replaceCurrent: true,
                ),
                icon: const Icon(Icons.print_outlined, size: 17),
                label: Text(context.tr('reportPdf')),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => _editRoom(room),
                icon: const Icon(Icons.edit_outlined, size: 17),
                label: Text(context.tr('editRoomTitle')),
              ),
              const SizedBox(width: 4),
            ],
            IconButton(
              tooltip: context.tr('deleteRoom'),
              onPressed: () => _deleteRoom(room),
              icon: const Icon(
                Icons.delete_outline,
                color: AppColors.errorColor,
              ),
            ),
          ],
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isOccupied &&
                    (room.isAgreementExpired() ||
                        room.isAgreementExpiringSoon() ||
                        room.isPaymentOverdue())) ...[
                  _buildAlertBanner(room, daysLeft, overdueDays),
                  const SizedBox(height: 14),
                ],
                _buildOverviewStrip(room, status, bg, fg),
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth > 620;
                    final leftCol = Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildRoomInfoCard(room),
                        const SizedBox(height: 16),
                        _buildDocumentsCard(room),
                      ],
                    );
                    final rightCol = Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildTenantCard(room, payments, daysLeft),
                        const SizedBox(height: 16),
                        _buildPaymentHistoryCard(payments),
                      ],
                    );
                    if (wide) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 5, child: leftCol),
                          const SizedBox(width: 16),
                          Expanded(flex: 6, child: rightCol),
                        ],
                      );
                    }
                    return Column(
                      children: [leftCol, const SizedBox(height: 16), rightCol],
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildAlertBanner(Room room, int? daysLeft, int overdueDays) {
    final messages = <String>[];
    final amharic = context.l10n.locale.languageCode == 'am';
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
      title: 'Office Details',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasPhoto) ...[
            GestureDetector(
              onTap: () =>
                  _openDocViewer('Office ${room.code} Photo', room.imagePath!),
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
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.zoom_in, color: Colors.white, size: 15),
                          SizedBox(width: 4),
                          Text(
                            'Click to view',
                            style: TextStyle(color: Colors.white, fontSize: 11),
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
          _infoRow(
            'Monthly Rent',
            room.vatRegistered
                ? '${room.rent.toStringAsFixed(0)} + VAT ${room.vatAmount.toStringAsFixed(0)} = ${room.rentIncludingVat.toStringAsFixed(0)}'
                : room.rent.toStringAsFixed(0),
          ),
          if (room.vatRegistered)
            _infoRow('VAT', '${room.vatRate.toStringAsFixed(0)}%'),
          _infoRow('Area', '${room.area.toStringAsFixed(0)} m²'),
          _infoRow('Block / Floor', '${room.block} · ${room.floor}'),
          if (room.roomNotes != null && room.roomNotes!.isNotEmpty)
            _infoRow('Notes', room.roomNotes!),
        ],
      ),
    );
  }

  Widget _buildDocumentsCard(Room room) {
    return _card(
      title: 'Files & Images (Offline)',
      child: Column(
        children: [
          _docTile(
            title: 'Office Photo',
            path: room.imagePath,
            emptyLabel: 'No office photo attached',
            icon: Icons.photo_library_outlined,
            onUpload: () => _quickAttach(room, 'room_photo'),
          ),
          const Divider(height: 18),
          _docTile(
            title: 'Rental Agreement',
            path: room.agreementPath,
            emptyLabel: room.isOccupied
                ? 'No agreement document attached'
                : 'Assign a tenant to attach agreement',
            icon: Icons.description_outlined,
            onUpload: room.isOccupied
                ? () => _quickAttach(room, 'agreement')
                : null,
          ),
          const Divider(height: 18),
          _docTile(
            title: 'Customer ID / Passport',
            path: room.identityPath,
            emptyLabel: room.isOccupied
                ? 'No customer ID attached'
                : 'Assign a tenant to attach customer ID',
            icon: Icons.badge_outlined,
            onUpload: room.isOccupied
                ? () => _quickAttach(room, 'identity')
                : null,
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
                      ? 'Stored offline · ${LocalFileService.formatFileSize(path)}'
                      : 'Missing locally — replace file',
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
            tooltip: 'View $title',
            onPressed: () => _openDocViewer(title, path),
            icon: const Icon(Icons.visibility_outlined, size: 20),
          ),
        if (onUpload != null)
          Tooltip(
            message: hasFile ? 'Replace $title' : 'Upload $title',
            child: IconButton.filledTonal(
              onPressed: onUpload,
              icon: const Icon(Icons.upload_file_outlined, size: 20),
            ),
          ),
      ],
    );
  }

  Widget _buildTenantCard(Room room, List<Payment> payments, int? daysLeft) {
    if (!room.isOccupied) {
      return _card(
        title: 'Tenant & Lease',
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            children: [
              const Icon(
                Icons.person_add_alt_1_outlined,
                size: 40,
                color: Colors.black38,
              ),
              const SizedBox(height: 10),
              const Text(
                'This office is currently vacant.',
                style: TextStyle(color: Colors.black54),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () => _editTenant(room),
                icon: const Icon(Icons.person_add_rounded),
                label: const Text('Assign Tenant & Agreement'),
              ),
            ],
          ),
        ),
      );
    }

    final durationLabel = room.durationMonths != null
        ? '${room.durationMonths} Months'
        : 'Custom';
    return _card(
      title: 'Tenant & Lease',
      trailing: TextButton.icon(
        onPressed: () => _editTenant(room),
        icon: const Icon(Icons.edit_outlined, size: 16),
        label: const Text('Edit'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _infoRow('Tenant Name', room.tenantName ?? '—'),
          _infoRow(
            'Phone',
            (room.tenantPhone?.isNotEmpty == true) ? room.tenantPhone! : '—',
          ),
          _infoRow(
            'Email',
            (room.tenantEmail?.isNotEmpty == true) ? room.tenantEmail! : '—',
          ),
          _infoRow(
            'ID / Passport',
            (room.tenantIdNumber?.isNotEmpty == true)
                ? room.tenantIdNumber!
                : '—',
          ),
          const Divider(height: 20),
          _infoRow('Agreement Duration', durationLabel),
          _infoRow('Start Date', room.tenantStartDate ?? '—'),
          _infoRow('End Date', room.tenantEndDate ?? '—'),
          if (daysLeft != null) ...[
            const SizedBox(height: 2),
            Align(
              alignment: Alignment.centerLeft,
              child: _renewalStatus(daysLeft),
            ),
          ],
          _infoRow(
            'Total Agreement Value',
            room.totalContractValue.toStringAsFixed(0),
          ),
          _infoRow(
            'Next Payment Due',
            (room.nextPaymentDate?.isNotEmpty == true)
                ? room.nextPaymentDate!
                : '—',
          ),
          if (room.lastPaidDate != null && room.lastPaidDate!.isNotEmpty)
            _infoRow('Last Payment Date', room.lastPaidDate!),
          if (room.notes != null && room.notes!.isNotEmpty)
            _infoRow('Notes', room.notes!),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => _recordPayment(room),
                icon: const Icon(Icons.payments_outlined, size: 18),
                label: const Text('Record Rent Payment'),
              ),
              OutlinedButton.icon(
                onPressed: () => ReportPreviewSheet.openForRoom(
                  context,
                  room: room,
                  payments: payments,
                  initialMonths: 3,
                  replaceCurrent: true,
                ),
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                label: const Text('3-Mo Report / PDF'),
              ),
              OutlinedButton.icon(
                onPressed: () => _renewAgreement(room, 3),
                icon: const Icon(Icons.autorenew_rounded, size: 18),
                label: const Text('Renew 3 Mo'),
              ),
              OutlinedButton.icon(
                onPressed: () => _renewAgreement(room, 6),
                icon: const Icon(Icons.autorenew_rounded, size: 18),
                label: const Text('Renew 6 Mo'),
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
        ? 'Renewal due today'
        : 'Renews in $daysLeft day${daysLeft == 1 ? '' : 's'}';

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
      title: 'Payment History (${payments.length})',
      child: payments.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'No rent payments recorded for this office yet.',
                style: TextStyle(color: Colors.black54, fontSize: 13),
              ),
            )
          : Column(
              children: payments.take(6).map((pay) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.check_circle_outline,
                        size: 18,
                        color: AppColors.successColor,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${pay.amount.toStringAsFixed(0)} · ${pay.periodMonths} month(s)',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              pay.notes.isEmpty
                                  ? 'Paid on ${pay.paidDate}'
                                  : 'Paid on ${pay.paidDate} · ${pay.notes}',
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
    required Widget child,
    Widget? trailing,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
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

  Widget _buildOverviewStrip(Room room, String status, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.borderColor),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final items = <Widget>[
            _overviewItem(
              'Monthly rent',
              room.rent.toStringAsFixed(0),
              Icons.payments_outlined,
            ),
            _overviewItem(
              'Area',
              '${room.area.toStringAsFixed(0)} m²',
              Icons.square_foot_rounded,
            ),
            _overviewItem(
              'Location',
              '${room.block} · ${room.floor}',
              Icons.location_on_outlined,
            ),
            _overviewItem(
              status,
              room.isOccupied ? 'Leased' : 'Available',
              Icons.circle_rounded,
              bg: bg,
              fg: fg,
            ),
          ];
          if (constraints.maxWidth < 520) {
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: items
                  .map(
                    (item) => SizedBox(
                      width: (constraints.maxWidth - 10) / 2,
                      child: item,
                    ),
                  )
                  .toList(),
            );
          }
          return Row(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                Expanded(child: items[i]),
                if (i != items.length - 1)
                  Container(
                    width: 1,
                    height: 38,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    color: AppColors.borderColor,
                  ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _overviewItem(
    String label,
    String value,
    IconData icon, {
    Color? bg,
    Color? fg,
  }) {
    final iconColor = fg ?? AppColors.primary;
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: bg ?? AppColors.primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 18, color: iconColor),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(fontSize: 10, color: Colors.black45),
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: const TextStyle(color: Colors.black54, fontSize: 13),
            ),
          ),
          Expanded(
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
