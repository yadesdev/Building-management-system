import 'dart:io';

import 'package:flutter/material.dart';

import '../models/room.dart';
import '../models/payment.dart';
import '../localization/app_localizations.dart';
import '../services/local_file_service.dart';
import '../utils/constants.dart';
import 'rent_payment_status.dart';
import 'room_detail_dialog.dart';

class RoomTable extends StatelessWidget {
  final List<Room> rooms;
  final ValueChanged<Room>? onRoomTap;
  final bool shrinkWrap;
  final List<Payment> paymentHistory;
  final void Function(Room, bool, int)? onPaymentStatus;
  final String emptyMessage;

  const RoomTable({
    super.key,
    required this.rooms,
    this.onRoomTap,
    this.shrinkWrap = false,
    this.paymentHistory = const [],
    this.onPaymentStatus,
    this.emptyMessage =
        'No rooms yet. Click "Add space" to add your first room.',
  });

  @override
  Widget build(BuildContext context) {
    final paidByDate = <(int, String, String), Payment>{};
    for (final entry in paymentHistory) {
      if (entry.isPaid) {
        paidByDate.putIfAbsent((
          entry.roomId,
          entry.tenantName,
          entry.paidDate,
        ), () => entry);
      }
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact =
            constraints.maxWidth < (onPaymentStatus == null ? 760 : 940);
        final listWidget = rooms.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 48,
                  horizontal: 24,
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.meeting_room_outlined,
                        size: 42,
                        color: Colors.black26,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        emptyMessage,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.black54),
                      ),
                    ],
                  ),
                ),
              )
            : ListView.builder(
                shrinkWrap: shrinkWrap,
                physics: shrinkWrap
                    ? const NeverScrollableScrollPhysics()
                    : null,
                itemCount: rooms.length,
                itemBuilder: (context, i) {
                  final room = rooms[i];
                  final payment =
                      paidByDate[(room.id, room.tenantName, room.lastPaidDate)];
                  return compact
                      ? _buildCompactCard(context, room, payment)
                      : _buildRow(context, room, payment);
                },
              );

        return Material(
          clipBehavior: Clip.antiAlias,
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: AppColors.borderColor),
          ),
          child: Column(
            mainAxisSize: shrinkWrap ? MainAxisSize.min : MainAxisSize.max,
            children: [
              if (!compact)
                Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  decoration: const BoxDecoration(
                    color: Color(0xffedf4f1),
                    border: Border(
                      bottom: BorderSide(color: AppColors.borderColor),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: _tableHeader(context.tr('space')),
                      ),
                      Expanded(
                        flex: 2,
                        child: _tableHeader(context.tr('tenant')),
                      ),
                      Expanded(
                        flex: 2,
                        child: _tableHeader(context.tr('agreement')),
                      ),
                      Expanded(
                        child: _tableHeader(
                          context.tr('monthlyRent').toUpperCase(),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: _tableHeader(context.tr('status')),
                      ),
                      if (onPaymentStatus != null)
                        Expanded(
                          flex: 3,
                          child: _tableHeader(context.tr('payment')),
                        ),
                      const SizedBox(width: 48),
                    ],
                  ),
                ),
              if (shrinkWrap) listWidget else Expanded(child: listWidget),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCompactCard(BuildContext context, Room room, Payment? payment) {
    final status = room.effectiveStatus();
    final statusLabel = localizedOfficeStatus(context, status);
    final (badgeBg, badgeFg) = _statusColors(status);
    final expiryDays = room.daysUntilAgreementExpiry();
    final overdueDays = room.daysOverduePayment();
    final renewalTiming = expiryDays != null && expiryDays >= 0
        ? _renewalTiming(context, expiryDays)
        : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _handleTap(context, room),
        child: Ink(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.lightSurface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xffe8f4ef),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.meeting_room_outlined,
                      color: AppColors.primary,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 3,
                    child: Text(
                      room.code,
                      style: const TextStyle(
                        color: AppColors.textDark,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    flex: 2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        statusLabel,
                        style: TextStyle(
                          color: badgeFg,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 19,
                    color: AppColors.textMuted,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                _officeMetadata(room),
                style: const TextStyle(fontSize: 13, color: Colors.black54),
              ),
              if (room.needsOfficeDetails) _missingOfficeDetails(context),
              const Divider(height: 20, color: AppColors.borderColor),
              _compactDetail(
                context.tr('monthlyRent'),
                room.rentValue?.toStringAsFixed(0) ?? '—',
                color: AppColors.primary,
              ),
              _compactDetail(
                context.tr('tenant'),
                room.isOccupied ? room.tenantName! : context.tr('vacant'),
              ),
              if (room.isOccupied && (room.tenantPhone?.isNotEmpty ?? false))
                _compactDetail(context.tr('phone'), room.tenantPhone!),
              if (room.vatRegistered) ...[
                _compactDetail(
                  context.tr('vat'),
                  room.vatAmount.toStringAsFixed(2),
                ),
                _compactDetail(
                  context.tr('includingVat'),
                  room.rentIncludingVat.toStringAsFixed(2),
                ),
              ],
              if (room.isOccupied) ...[
                _compactDetail(
                  context.tr('agreement'),
                  '${room.tenantEndDate ?? '—'}${renewalTiming == null ? '' : ' · $renewalTiming'}',
                  color: _renewalTimingColor(expiryDays),
                ),
                if (expiryDays != null && expiryDays < 0)
                  _compactDetail(
                    context.tr('status'),
                    _expiredDaysLabel(context, expiryDays.abs()),
                    color: const Color(0xffb91c1c),
                  ),
                if (onPaymentStatus == null && overdueDays > 0)
                  _compactDetail(
                    context.tr('payment'),
                    context
                        .tr(
                          overdueDays == 1
                              ? 'rentOverdueOneDay'
                              : 'rentOverdueDays',
                        )
                        .replaceAll('{days}', '$overdueDays'),
                    color: const Color(0xffb91c1c),
                  ),
              ],
              if (room.id != null && onPaymentStatus != null) ...[
                const Divider(height: 18),
                _paymentCell(context, room, payment),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _compactDetail(String label, String value, {Color? color}) => Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          flex: 2,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 3,
          child: Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _buildRow(BuildContext context, Room r, Payment? payment) {
    final isOccupied = r.isOccupied;
    final status = r.effectiveStatus();
    final statusLabel = localizedOfficeStatus(context, status);
    final (badgeBg, badgeFg) = _statusColors(status);
    final daysUntilExpiry = r.daysUntilAgreementExpiry();
    final renewalTiming = daysUntilExpiry != null && daysUntilExpiry >= 0
        ? _renewalTiming(context, daysUntilExpiry)
        : null;
    final overdueDays = r.daysOverduePayment();
    final hasPhoto = LocalFileService.isImagePath(r.imagePath);
    final hasDocs =
        (r.agreementPath?.isNotEmpty ?? false) ||
        (r.identityPath?.isNotEmpty ?? false) ||
        r.otherDocumentPaths.isNotEmpty;

    return InkWell(
      onTap: () => _handleTap(context, r),
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Color(0xfff0f2f1))),
        ),
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: Row(
                children: [
                  if (hasPhoto) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.file(
                        File(r.imagePath!),
                        width: 38,
                        height: 38,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox(
                          width: 38,
                          height: 38,
                          child: Icon(Icons.broken_image_outlined, size: 18),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                r.code,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (hasDocs) ...[
                              const SizedBox(width: 6),
                              const Icon(
                                Icons.attach_file_rounded,
                                size: 14,
                                color: AppColors.primary,
                              ),
                            ],
                          ],
                        ),
                        Text(
                          _officeMetadata(r),
                          style: const TextStyle(
                            color: Colors.black45,
                            fontSize: 12,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (r.needsOfficeDetails)
                          _missingOfficeDetails(context),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 2,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isOccupied ? r.tenantName! : '—',
                    style: TextStyle(
                      fontWeight: isOccupied
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: isOccupied ? Colors.black87 : Colors.black38,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (isOccupied && (r.tenantPhone?.isNotEmpty ?? false))
                    Text(
                      r.tenantPhone!,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.black45,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            Expanded(
              flex: 2,
              child: isOccupied
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          rentMonthsLabel(context, r.durationMonths ?? 3),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${context.tr('agreementEnds')} · ${r.tenantEndDate ?? '—'}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.black54,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (renewalTiming != null)
                          Text(
                            renewalTiming,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: _renewalTimingColor(daysUntilExpiry),
                            ),
                          ),
                      ],
                    )
                  : const Text('—', style: TextStyle(color: Colors.black38)),
            ),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    r.rentValue?.toStringAsFixed(0) ?? '—',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (r.vatRegistered)
                    Text(
                      '${context.tr('vat')}: ${r.vatAmount.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontSize: 10,
                        color: Colors.black54,
                      ),
                    ),
                  if (r.vatRegistered)
                    Text(
                      '${context.tr('includingVat')}: ${r.rentIncludingVat.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontSize: 10,
                        color: Colors.black54,
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              flex: 2,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        color: badgeFg,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (onPaymentStatus == null && overdueDays > 0)
                    Padding(
                      padding: const EdgeInsets.only(left: 4, top: 3),
                      child: Text(
                        context
                            .tr(
                              overdueDays == 1
                                  ? 'rentOverdueOneDay'
                                  : 'rentOverdueDays',
                            )
                            .replaceAll('{days}', '$overdueDays'),
                        style: const TextStyle(
                          color: Color(0xffb91c1c),
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  if (daysUntilExpiry != null && daysUntilExpiry < 0)
                    Padding(
                      padding: const EdgeInsets.only(left: 4, top: 3),
                      child: Text(
                        _expiredDaysLabel(context, daysUntilExpiry.abs()),
                        style: const TextStyle(
                          color: Color(0xffb91c1c),
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (onPaymentStatus != null)
              Expanded(
                flex: 3,
                child: r.id != null
                    ? _paymentCell(context, r, payment)
                    : const Text('—'),
              ),
            IconButton(
              tooltip: context.tr('openOfficeDetails'),
              onPressed: () => _handleTap(context, r),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ),
    );
  }

  Widget _paymentCell(BuildContext context, Room room, Payment? payment) {
    final covered = room.isRentCovered(hasRecordedPayment: payment != null);
    return Row(
      children: [
        Expanded(
          child: RentPaymentStatus(room: room, payment: payment),
        ),
        MenuAnchor(
          builder: (context, controller, _) => IconButton(
            tooltip: context.tr('payment'),
            icon: const Icon(Icons.more_horiz_rounded),
            color: AppColors.primary,
            onPressed: () =>
                controller.isOpen ? controller.close() : controller.open(),
          ),
          menuChildren: [
            if (room.isOccupied && !covered) ...[
              for (final months in const [1, 3])
                MenuItemButton(
                  leadingIcon: const Icon(Icons.payments_outlined),
                  onPressed: () => onPaymentStatus!(room, true, months),
                  child: Text(
                    '${context.tr('paid')} · ${rentMonthsLabel(context, months)}',
                  ),
                ),
              MenuItemButton(
                leadingIcon: const Icon(Icons.money_off_outlined),
                onPressed: () => onPaymentStatus!(room, false, 1),
                child: Text(context.tr('notPaid')),
              ),
            ],
            MenuItemButton(
              leadingIcon: const Icon(Icons.receipt_long_outlined),
              onPressed: () => RoomDetailDialog.show(
                context,
                roomId: room.id!,
                initialRoom: room,
                showPaymentHistory: true,
              ),
              child: Text(context.tr('paymentHistory')),
            ),
          ],
        ),
      ],
    );
  }

  Widget _missingOfficeDetails(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text(
      context.tr('officeNeedsDetails'),
      style: const TextStyle(
        color: Color(0xff854d0e),
        fontWeight: FontWeight.w700,
        fontSize: 12,
      ),
    ),
  );

  String _officeMetadata(Room room) {
    final details = [
      if (room.location.isNotEmpty) room.location,
      if (room.areaValue != null) '${room.area.toStringAsFixed(0)} m²',
    ];
    return details.isEmpty ? '—' : details.join(' · ');
  }

  void _handleTap(BuildContext context, Room room) {
    if (onRoomTap != null) {
      onRoomTap!(room);
      return;
    }
    if (room.id == null) return;
    RoomDetailDialog.show(context, roomId: room.id!, initialRoom: room);
  }

  static String _renewalTiming(BuildContext context, int days) {
    if (days == 0) return context.tr('renewalDueToday');
    return context
        .tr(days == 1 ? 'renewalInOneDay' : 'renewalInDays')
        .replaceAll('{days}', '$days');
  }

  static String _expiredDaysLabel(BuildContext context, int days) {
    final key = days == 1 ? 'expiredOneDayAgo' : 'expiredDaysAgo';
    return context.tr(key).replaceAll('{days}', '$days');
  }

  static Color _renewalTimingColor(int? days) {
    if (days == null) return Colors.black45;
    if (days < 0) return const Color(0xffb91c1c);
    if (days <= 5) return const Color(0xffb45309);
    return const Color(0xff287354);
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

  static Widget _tableHeader(String text) => Text(
    text,
    style: const TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      color: AppColors.textDark,
    ),
  );
}
