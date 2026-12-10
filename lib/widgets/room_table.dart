import 'dart:io';

import 'package:flutter/material.dart';

import '../models/room.dart';
import '../models/payment.dart';
import '../localization/app_localizations.dart';
import '../services/local_file_service.dart';
import '../utils/constants.dart';
import 'room_detail_dialog.dart';

class RoomTable extends StatelessWidget {
  final List<Room> rooms;
  final ValueChanged<Room>? onRoomTap;
  final bool shrinkWrap;
  final List<Payment> paymentHistory;
  final void Function(Room, bool)? onPaymentStatus;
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
    final latest = <(int, String), Payment>{};
    final paidDates = <(int, String, String)>{};
    for (final entry in paymentHistory) {
      latest.putIfAbsent((entry.roomId, entry.tenantName), () => entry);
      if (entry.isPaid) {
        paidDates.add((entry.roomId, entry.tenantName, entry.paidDate));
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
                  final payment = latest[(room.id, room.tenantName)];
                  final covered = room.isRentCovered(
                    hasRecordedPayment: paidDates.contains((
                      room.id,
                      room.tenantName,
                      room.lastPaidDate,
                    )),
                  );
                  return compact
                      ? _buildCompactCard(context, room, payment, covered)
                      : _buildRow(context, room, payment, covered);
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

  Widget _buildCompactCard(
    BuildContext context,
    Room room,
    Payment? latest,
    bool covered,
  ) {
    final status = room.effectiveStatus();
    final statusLabel = switch (status) {
      'Occupied' => context.tr('occupied'),
      'Vacant' => context.tr('vacant'),
      _ => status,
    };
    final (badgeBg, badgeFg) = _statusColors(status);
    final expiryDays = room.daysUntilAgreementExpiry();
    final overdueDays = room.daysOverduePayment();
    final renewalTiming = expiryDays != null && expiryDays >= 0
        ? _renewalTiming(expiryDays)
        : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _handleTap(context, room),
        child: Ink(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xfff9fbfa),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      room.code,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Flexible(
                    child: Container(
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
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                '${room.block} · ${room.floor} · ${room.area.toStringAsFixed(0)} m²',
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              ),
              const Divider(height: 18),
              _compactDetail(
                context.tr('tenant'),
                room.isOccupied ? room.tenantName! : context.tr('vacant'),
              ),
              if (room.isOccupied && (room.tenantPhone?.isNotEmpty ?? false))
                _compactDetail(context.tr('phone'), room.tenantPhone!),
              _compactDetail(
                context.tr('monthlyRent'),
                room.rent.toStringAsFixed(0),
              ),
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
                if (overdueDays > 0)
                  _compactDetail(
                    context.tr('payment'),
                    '$overdueDays day${overdueDays == 1 ? '' : 's'} overdue',
                    color: const Color(0xffb91c1c),
                  ),
              ],
              if (room.id != null && onPaymentStatus != null) ...[
                const Divider(height: 18),
                _paymentActions(context, room, latest, covered),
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

  Widget _buildRow(
    BuildContext context,
    Room r,
    Payment? latest,
    bool covered,
  ) {
    final isOccupied = r.isOccupied;
    final status = r.effectiveStatus();
    final statusLabel = switch (status) {
      'Occupied' => context.tr('occupied'),
      'Vacant' => context.tr('vacant'),
      _ => status,
    };
    final (badgeBg, badgeFg) = _statusColors(status);
    final daysUntilExpiry = r.daysUntilAgreementExpiry();
    final renewalTiming = daysUntilExpiry != null && daysUntilExpiry >= 0
        ? _renewalTiming(daysUntilExpiry)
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
                          '${r.block} · ${r.floor} · ${r.area.toStringAsFixed(0)} m²',
                          style: const TextStyle(
                            color: Colors.black45,
                            fontSize: 12,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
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
                          '${r.durationMonths ?? 3} Months',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          'Ends ${r.tenantEndDate ?? '—'}',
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
                    r.rent.toStringAsFixed(0),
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
                  if (overdueDays > 0)
                    Padding(
                      padding: const EdgeInsets.only(left: 4, top: 3),
                      child: Text(
                        '$overdueDays day${overdueDays == 1 ? '' : 's'} overdue',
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
                    ? _paymentActions(context, r, latest, covered)
                    : const Text('—'),
              ),
            IconButton(
              tooltip: 'Open room details & documents',
              onPressed: () => _handleTap(context, r),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ),
    );
  }

  Widget _paymentActions(
    BuildContext context,
    Room room,
    Payment? latest,
    bool covered,
  ) {
    final due = room.nextPaymentDate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (covered)
          Text(
            context.tr('rentPaidUntil').replaceAll('{date}', due!),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.successColor,
            ),
          )
        else if (room.isOccupied && due != null && due.isNotEmpty)
          Text(
            '${context.tr('nextPaymentDue')} · $due',
            style: const TextStyle(fontSize: 12, color: AppColors.textDark),
          ),
        if (!covered && latest != null)
          Text(
            '${latest.paidDate} · ${context.tr(latest.isPaid ? 'paid' : 'notPaid')}',
            style: TextStyle(
              fontSize: 12,
              color: latest.isPaid
                  ? AppColors.successColor
                  : const Color(0xffb45309),
            ),
          ),
        Wrap(
          spacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (room.isOccupied && !covered) ...[
              TextButton(
                onPressed: () => onPaymentStatus!(room, true),
                child: Text(context.tr('paid')),
              ),
              TextButton(
                onPressed: () => onPaymentStatus!(room, false),
                child: Text(context.tr('notPaid')),
              ),
            ],
            IconButton(
              tooltip: context.tr('paymentHistory'),
              icon: const Icon(Icons.receipt_long_outlined, size: 19),
              onPressed: () => RoomDetailDialog.show(
                context,
                roomId: room.id!,
                initialRoom: room,
                showPaymentHistory: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _handleTap(BuildContext context, Room room) {
    if (onRoomTap != null) {
      onRoomTap!(room);
      return;
    }
    if (room.id == null) return;
    RoomDetailDialog.show(context, roomId: room.id!, initialRoom: room);
  }

  static String? _renewalTiming(int? days) {
    if (days == null) return null;
    if (days == 0) return 'Renew today';
    return 'Renew in $days day${days == 1 ? '' : 's'}';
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
