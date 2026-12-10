import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/room/room_bloc.dart';
import '../bloc/room/room_event.dart';
import '../models/payment.dart';
import '../models/room.dart';
import '../utils/constants.dart';
import '../localization/app_localizations.dart';
import '../utils/date_helpers.dart';
import '../widgets/metric_card.dart';
import '../widgets/report_preview_sheet.dart';
import '../widgets/room_detail_dialog.dart';
import '../widgets/room_dialog.dart';
import '../widgets/room_table.dart';

/// Represents a lease expiration or overdue rent payment alert for a room.
class RoomAlert {
  final Room room;
  final String type; // 'expired', 'expiring', 'overdue'
  final String badge;
  final String message;
  final Color color;
  final Color background;

  const RoomAlert({
    required this.room,
    required this.type,
    required this.badge,
    required this.message,
    required this.color,
    required this.background,
  });
}

/// Builds all active agreement expiry and payment overdue alerts for a list of rooms.
List<RoomAlert> buildRoomAlerts(
  List<Room> rooms, {
  DateTime? now,
  String locale = 'en',
}) {
  final amharic = locale == 'am';
  final tigrinya = locale == 'ti';
  final oromo = locale == 'om';
  final somali = locale == 'so';
  final alerts = <RoomAlert>[];
  for (final r in rooms) {
    if (!r.isOccupied) continue;
    final daysLeft = r.daysUntilAgreementExpiry(now);
    final overdueDays = r.daysOverduePayment(now);

    if (r.isAgreementExpired(now) && daysLeft != null) {
      alerts.add(
        RoomAlert(
          room: r,
          type: 'expired',
          badge: amharic
              ? 'የኪራይ ስምምነት አብቅቷል'
              : tigrinya
              ? 'ስምምዕ ኪራይ ተወዲኡ'
              : oromo
              ? 'WALIIGALTEE XUMURAME'
              : somali
              ? 'HESHIISKA WAA DHAMAADAY'
              : 'AGREEMENT EXPIRED',
          message: amharic
              ? 'ክፍል ${r.code} (${r.tenantName}) የኪራይ ስምምነቱ በ ${r.tenantEndDate} አብቅቷል (${daysLeft.abs()} ቀናት በፊት).'
              : 'Office ${r.code}, ${r.tenantName}: rental agreement expired on ${r.tenantEndDate}, ${daysLeft.abs()} days ago.',
          color: const Color(0xffb91c1c),
          background: const Color(0xfffef2f2),
        ),
      );
    } else if (r.isAgreementExpiringSoon(withinDays: 30, now: now) &&
        daysLeft != null) {
      final whenText = amharic
          ? (daysLeft == 0 ? 'ዛሬ' : 'ከ$daysLeft ቀን በኋላ')
          : (daysLeft == 0 ? 'today' : 'in $daysLeft days');
      alerts.add(
        RoomAlert(
          room: r,
          type: 'expiring',
          badge: amharic
              ? 'ስምምነት በቅርቡ ያበቃል'
              : tigrinya
              ? 'ስምምዕ ቀሪቡ ይውደእ'
              : oromo
              ? 'WALIIGALTEE YEROONIHI DHUFAA'
              : somali
              ? 'HESHIISKU DHAQSO AYUU DHAMAANAYAA'
              : 'EXPIRING SOON',
          message: amharic
              ? 'ክፍል ${r.code} (${r.tenantName}) የኪራይ ስምምነቱ በ ${r.tenantEndDate} ያበቃል ($whenText).'
              : 'Office ${r.code}, ${r.tenantName}: rental agreement ends on ${r.tenantEndDate}, $whenText.',
          color: const Color(0xffb45309),
          background: const Color(0xfffffbeb),
        ),
      );
    }

    if (overdueDays > 0) {
      alerts.add(
        RoomAlert(
          room: r,
          type: 'overdue',
          badge: amharic
              ? 'ክፍያ ዘግይቷል'
              : tigrinya
              ? 'ክፍሊት ዘገየ'
              : oromo
              ? 'KAFFALTIIN YEROODHAAN ALAA'
              : somali
              ? 'LACAGTA WAXAY DAHAY'
              : 'PAYMENT OVERDUE',
          message: amharic
              ? 'ክፍል ${r.code} (${r.tenantName}) የወር ክፍያው በ ${r.nextPaymentDate} አልተከፈለም ($overdueDays ቀናት ዘግይቷል).'
              : 'Office ${r.code}, ${r.tenantName}: rent payment was due on ${r.nextPaymentDate} and is $overdueDays days overdue.',
          color: const Color(0xffb91c1c),
          background: const Color(0xfffef2f2),
        ),
      );
    }
  }
  return alerts;
}

class DashboardScreen extends StatelessWidget {
  final List<Room> rooms;
  final List<Payment> payments;
  final String searchQuery;
  final VoidCallback? onViewAllRooms;

  const DashboardScreen({
    super.key,
    required this.rooms,
    this.payments = const [],
    this.searchQuery = '',
    this.onViewAllRooms,
  });

  int get occupied => rooms.where((r) => r.isOccupied).length;
  int get vacant => rooms.length - occupied;
  double get monthlyRent =>
      rooms.fold<double>(0, (s, r) => s + (r.isOccupied ? r.rent : 0));
  double get monthlyVat => rooms.fold<double>(
    0,
    (sum, room) =>
        sum + (room.isOccupied && room.vatRegistered ? room.vatAmount : 0),
  );
  int get vatRegisteredOffices =>
      rooms.where((room) => room.isOccupied && room.vatRegistered).length;
  double get potentialMonthlyRent =>
      rooms.fold<double>(0, (s, r) => s + r.rent);
  double get totalContractValue =>
      rooms.fold<double>(0, (s, r) => s + r.totalContractValue);
  double get totalCollected => payments.fold<double>(0, (s, p) => s + p.amount);

  Future<void> _addRoom(BuildContext context) async {
    final result = await RoomDialog.show(context);
    if (result != null && context.mounted) {
      final room = Room(
        code: result['code'] as String,
        block: result['block'] as String,
        floor: result['floor'] as String,
        area: (result['area'] as num).toDouble(),
        rent: (result['rent'] as num).toDouble(),
        vatRegistered: result['vat_registered'] as bool? ?? false,
        vatRate: (result['vat_rate'] as num?)?.toDouble() ?? 15,
        status: result['status'] as String? ?? 'Vacant',
        imagePath: result['image_path'] as String?,
        roomNotes: result['room_notes'] as String?,
      );
      context.read<RoomBloc>().add(RoomAdd(room: room));
    }
  }

  void _markPaymentPaid(BuildContext context, Room room) {
    final today = DateHelpers.today();
    final currentDue = room.nextPaymentDateParsed;
    final base = (currentDue != null && currentDue.isAfter(today))
        ? currentDue
        : today;
    final nextDue = DateHelpers.addMonths(base, 1);

    context.read<RoomBloc>().add(
      RoomRecordPayment(
        roomId: room.id!,
        tenantName: room.tenantName ?? '',
        amount: room.rent,
        paidDate: DateHelpers.formatDate(today),
        periodMonths: 1,
        nextPaymentDate: DateHelpers.formatDate(nextDue),
        notes: 'Marked paid from dashboard alert',
      ),
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context
              .tr('dashboardPaymentSaved')
              .replaceAll('{office}', room.code)
              .replaceAll('{date}', DateHelpers.formatDate(nextDue)),
        ),
      ),
    );
  }

  void _openDetail(BuildContext context, Room room) {
    if (room.id == null) return;
    RoomDetailDialog.show(context, roomId: room.id!, initialRoom: room);
  }

  @override
  Widget build(BuildContext context) {
    final alerts = buildRoomAlerts(
      rooms,
      locale: context.appLocale.languageCode,
    );
    final occupancyPct = rooms.isEmpty ? 0.0 : (occupied / rooms.length) * 100;

    return ListView(
      padding: const EdgeInsets.all(32),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('buildingOverview'),
                    style: TextStyle(fontSize: 25, fontWeight: FontWeight.w700),
                  ),
                  SizedBox(height: 6),
                  Text(
                    context.tr('dashboardSubtitle'),
                    style: TextStyle(color: Colors.black54),
                  ),
                ],
              ),
            ),
            OutlinedButton.icon(
              onPressed: () => ReportPreviewSheet.openForBuilding(
                context,
                rooms: rooms,
                payments: payments,
              ),
              icon: const Icon(Icons.print_outlined, size: 18),
              label: Text(context.tr('printExport')),
            ),
            const SizedBox(width: 10),
            FilledButton.icon(
              onPressed: () => _addRoom(context),
              icon: const Icon(Icons.add),
              label: Text(context.tr('addSpace')),
            ),
          ],
        ),
        const SizedBox(height: 22),

        // Alerts / Notifier Section
        _buildAlertsPanel(context, alerts),
        const SizedBox(height: 22),

        // KPI Metric Cards
        Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            MetricCard(
              label: context.tr('totalRooms'),
              value: '${rooms.length}',
              subtitle: context
                  .tr('dashboardRentCounts')
                  .replaceAll('{occupied}', '$occupied')
                  .replaceAll('{vacant}', '$vacant'),
              icon: Icons.meeting_room_rounded,
            ),
            MetricCard(
              label: context.tr('roomsRented'),
              value: '$occupied',
              subtitle: context
                  .tr('occupancyRate')
                  .replaceAll('{count}', occupancyPct.toStringAsFixed(0)),
              icon: Icons.key_rounded,
              accentColor: AppColors.successColor,
            ),
            MetricCard(
              label: context.tr('monthlyPrice'),
              value: monthlyRent.toStringAsFixed(0),
              subtitle: context
                  .tr('potentialRent')
                  .replaceAll(
                    '{amount}',
                    potentialMonthlyRent.toStringAsFixed(0),
                  ),
              icon: Icons.payments_rounded,
            ),
            MetricCard(
              label: context.tr('contractValue'),
              value: totalContractValue.toStringAsFixed(0),
              subtitle: context
                  .tr('collectedRent')
                  .replaceAll('{amount}', totalCollected.toStringAsFixed(0)),
              icon: Icons.account_balance_wallet_rounded,
            ),
            MetricCard(
              label: context.tr('vatThisMonth'),
              value: monthlyVat.toStringAsFixed(2),
              subtitle:
                  '$vatRegisteredOffices ${context.tr('vatRegisteredOffices')}',
              icon: Icons.receipt_long_rounded,
              accentColor: const Color(0xff7c5e10),
            ),
          ],
        ),
        const SizedBox(height: 26),

        Row(
          children: [
            Text(
              context.tr('spacesOverview'),
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
            ),
            const Spacer(),
            TextButton(
              onPressed: onViewAllRooms,
              child: Text('${context.tr('viewAllSpaces')} →'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        RoomTable(
          rooms: _prioritizedRooms().take(8).toList(),
          shrinkWrap: true,
        ),
      ],
    );
  }

  List<Room> _prioritizedRooms() {
    final sorted = List<Room>.from(rooms);
    sorted.sort((a, b) {
      int score(Room r) {
        if (r.isAgreementExpired() || r.isPaymentOverdue()) return 0;
        if (r.isAgreementExpiringSoon()) return 1;
        if (r.isOccupied) return 2;
        return 3;
      }

      return score(a).compareTo(score(b));
    });
    return sorted;
  }

  Widget _buildAlertsPanel(BuildContext context, List<RoomAlert> alerts) {
    if (rooms.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.borderColor),
        ),
        child: Row(
          children: [
            const Icon(Icons.info_outline, color: AppColors.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                context.tr('noBuildingRooms'),
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
            ),
            FilledButton.tonal(
              onPressed: () => _addRoom(context),
              child: Text(context.tr('addFirstRoom')),
            ),
          ],
        ),
      );
    }

    if (alerts.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xffe8f4ef),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xffb7dfd0)),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.check_circle_rounded,
              color: AppColors.successColor,
            ),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                context.tr('everythingUpToDate'),
                style: TextStyle(
                  color: AppColors.successColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xfffecaca)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.notifications_active_rounded,
                color: Color(0xffb91c1c),
              ),
              const SizedBox(width: 10),
              Text(
                '${context.tr('notifierAlerts')} (${alerts.length})',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Color(0xff991b1b),
                ),
              ),
              const Spacer(),
              Text(
                context.tr('agreementAndOverdue'),
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...alerts.map((alert) {
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: alert.background,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: alert.color.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: alert.color,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      alert.badge,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      alert.message,
                      style: TextStyle(
                        color: alert.color,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  if (alert.type == 'overdue') ...[
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      onPressed: () => _markPaymentPaid(context, alert.room),
                      child: Text(context.tr('markPaid')),
                    ),
                  ],
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () => _openDetail(context, alert.room),
                    child: Text(context.tr('viewRoom')),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  // ignore: unused_element
  Widget _buildAnalyticsSection(BuildContext context) {
    final total = rooms.length;
    final expiredOrOverdue = rooms
        .where(
          (r) =>
              r.isOccupied && (r.isAgreementExpired() || r.isPaymentOverdue()),
        )
        .length;
    final expiringSoon = rooms
        .where(
          (r) =>
              r.isOccupied &&
              !r.isAgreementExpired() &&
              !r.isPaymentOverdue() &&
              r.isAgreementExpiringSoon(),
        )
        .length;
    final healthyOccupied = occupied - expiredOrOverdue - expiringSoon;

    final dur3 = rooms
        .where((r) => r.isOccupied && r.durationMonths == 3)
        .length;
    final dur6 = rooms
        .where((r) => r.isOccupied && r.durationMonths == 6)
        .length;
    final dur12 = rooms
        .where((r) => r.isOccupied && r.durationMonths == 12)
        .length;
    final durOther = occupied - dur3 - dur6 - dur12;

    // Group rooms by floor for general building breakdown
    final Map<String, List<Room>> byFloor = {};
    for (final r in rooms) {
      final key = r.floor.isEmpty ? context.tr('unspecified') : r.floor;
      byFloor.putIfAbsent(key, () => []).add(r);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth > 760;
        final left = _analyticsCard(
          title: context.tr('occupancyAndAgreementHealth'),
          child: total == 0
              ? Text(
                  context.tr('noOccupancyAnalytics'),
                  style: TextStyle(color: Colors.black54, fontSize: 13),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        height: 14,
                        child: Row(
                          children: [
                            if (healthyOccupied > 0)
                              Expanded(
                                flex: healthyOccupied,
                                child: Container(color: AppColors.successColor),
                              ),
                            if (expiringSoon > 0)
                              Expanded(
                                flex: expiringSoon,
                                child: Container(
                                  color: const Color(0xfff59e0b),
                                ),
                              ),
                            if (expiredOrOverdue > 0)
                              Expanded(
                                flex: expiredOrOverdue,
                                child: Container(
                                  color: const Color(0xffdc2626),
                                ),
                              ),
                            if (vacant > 0)
                              Expanded(
                                flex: vacant,
                                child: Container(
                                  color: const Color(0xffe5e7eb),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 16,
                      runSpacing: 8,
                      children: [
                        _legendDot(
                          AppColors.successColor,
                          '${context.tr('activeOnTrack')} ($healthyOccupied)',
                        ),
                        _legendDot(
                          const Color(0xfff59e0b),
                          '${context.tr('agreementExpiringSoon')} ($expiringSoon)',
                        ),
                        _legendDot(
                          const Color(0xffdc2626),
                          '${context.tr('expiredOrOverdue')} ($expiredOrOverdue)',
                        ),
                        _legendDot(
                          const Color(0xff9ca3af),
                          '${context.tr('vacant')} ($vacant)',
                        ),
                      ],
                    ),
                    const Divider(height: 24),
                    Text(
                      context.tr('rentedOfficeAgreementDurations'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _durationBar(
                      context
                          .tr('agreementsOfMonths')
                          .replaceAll('{count}', '3'),
                      dur3,
                      occupied,
                    ),
                    _durationBar(
                      context
                          .tr('agreementsOfMonths')
                          .replaceAll('{count}', '6'),
                      dur6,
                      occupied,
                    ),
                    _durationBar(
                      context
                          .tr('agreementsOfMonths')
                          .replaceAll('{count}', '12'),
                      dur12,
                      occupied,
                    ),
                    if (durOther > 0)
                      _durationBar(
                        context.tr('customDuration'),
                        durOther,
                        occupied,
                      ),
                  ],
                ),
        );

        final right = _analyticsCard(
          title: context.tr('floorRevenueAnalytics'),
          child: byFloor.isEmpty
              ? Text(
                  context.tr('noFloorData'),
                  style: TextStyle(color: Colors.black54, fontSize: 13),
                )
              : Column(
                  children: byFloor.entries.map((entry) {
                    final list = entry.value;
                    final occ = list.where((r) => r.isOccupied).length;
                    final rev = list.fold<double>(
                      0,
                      (s, r) => s + (r.isOccupied ? r.rent : 0),
                    );
                    final ratio = list.isEmpty ? 0.0 : occ / list.length;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  entry.key,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              Text(
                                '$occ/${list.length} rented · ${rev.toStringAsFixed(0)}/mo',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.black54,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: ratio,
                              minHeight: 8,
                              backgroundColor: const Color(0xffeef2f0),
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
        );

        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: left),
              const SizedBox(width: 18),
              Expanded(child: right),
            ],
          );
        }
        return Column(children: [left, const SizedBox(height: 18), right]);
      },
    );
  }

  Widget _analyticsCard({required String title, required Widget child}) {
    return Container(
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
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: Colors.black87),
        ),
      ],
    );
  }

  Widget _durationBar(String label, int count, int totalOccupied) {
    final ratio = totalOccupied == 0 ? 0.0 : count / totalOccupied;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          SizedBox(
            width: 150,
            child: Text(label, style: const TextStyle(fontSize: 12)),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 8,
                backgroundColor: const Color(0xffeef2f0),
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 28,
            child: Text(
              '$count',
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
