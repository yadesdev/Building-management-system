import 'dart:io';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/payment.dart';
import '../models/room.dart';
import '../screens/dashboard.dart';
import '../utils/date_helpers.dart';
import 'building_profile_service.dart';
import 'local_file_service.dart';

/// Generates printable PDF documents and CSV exports for rooms and building analytics.
class ReportPdfService {
  static final PdfColor _primary = PdfColor.fromHex('#176b5b');
  static final PdfColor _lightBg = PdfColor.fromHex('#f5f7f6');
  static final PdfColor _border = PdfColor.fromHex('#d7e0dc');
  static final PdfColor _muted = PdfColor.fromHex('#546e68');

  static List<Payment> filterPaymentsByMonths(
    List<Payment> payments,
    int? filterMonths, [
    DateTime? now,
  ]) {
    final collected = payments.where((payment) => payment.isPaid);
    if (filterMonths == null || filterMonths <= 0) return collected.toList();
    final cutoff = DateHelpers.addMonths(DateHelpers.today(now), -filterMonths);
    return collected.where((p) {
      final paid = DateHelpers.parseDate(p.paidDate);
      if (paid == null) return true;
      return !paid.isBefore(cutoff);
    }).toList();
  }

  /// Generates a printable PDF rental agreement & payment statement for one room/customer.
  static Future<Uint8List> buildRoomReportPdf(
    Room room,
    List<Payment> roomPayments, {
    int? filterMonths,
    DateTime? now,
  }) async {
    final doc = pw.Document();
    final today = DateHelpers.today(now);
    final todayStr = DateHelpers.formatDate(today);
    final filteredPayments = filterPaymentsByMonths(
      roomPayments,
      filterMonths,
      today,
    );
    final totalCollected = filteredPayments.fold<double>(
      0,
      (sum, p) => sum + p.amount,
    );
    final periodLabel = filterMonths == null
        ? 'All-time history'
        : 'Last $filterMonths ${filterMonths == 1 ? 'Month' : 'Months'}';
    final alerts = buildRoomAlerts([room], now: today);
    final profile = await BuildingProfileService.load();
    final reportImages = <MapEntry<String, pw.MemoryImage>>[];
    final officePhoto = await _loadReportImage(room.imagePath);
    if (officePhoto != null) {
      reportImages.add(MapEntry('Office Photo', officePhoto));
    }
    final tenantIdImage = await _loadReportImage(room.identityPath);
    if (tenantIdImage != null) {
      reportImages.add(MapEntry('Tenant ID / Passport', tenantIdImage));
    }

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (ctx) => [
          _headerBanner(
            title: profile.isConfigured
                ? profile.name.toUpperCase()
                : 'BMS ET BUILDING MANAGEMENT',
            subtitle:
                'Rental Statement | Office ${room.code}\n${profile.address}${profile.address.isNotEmpty && profile.phone.isNotEmpty ? ' | ' : ''}${profile.phone}',
            metaRight: 'Date: $todayStr\nScope: $periodLabel',
          ),
          if (reportImages.isNotEmpty) ...[
            pw.SizedBox(height: 14),
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                color: _lightBg,
                border: pw.Border.all(color: _border),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  for (var index = 0; index < reportImages.length; index++) ...[
                    if (index > 0) pw.SizedBox(width: 12),
                    pw.Expanded(
                      child: _reportImageCard(
                        reportImages[index].key,
                        reportImages[index].value,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          pw.SizedBox(height: 16),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: _sectionBox(
                  title: 'Room / Space Information',
                  rows: [
                    ['Room Code', room.code],
                    ['Block & Floor', '${room.block} / ${room.floor}'],
                    ['Area', '${room.area.toStringAsFixed(0)} m2'],
                    [
                      'Monthly Rent',
                      room.vatRegistered
                          ? 'Rent ${room.rent.toStringAsFixed(2)}; VAT ${room.vatAmount.toStringAsFixed(2)}; total ${room.rentIncludingVat.toStringAsFixed(2)}'
                          : room.rent.toStringAsFixed(2),
                    ],
                    ['Status', room.effectiveStatus(today)],
                  ],
                ),
              ),
              pw.SizedBox(width: 14),
              pw.Expanded(
                child: _sectionBox(
                  title: 'Tenant & Rental Agreement',
                  rows: room.isOccupied
                      ? [
                          ['Tenant Name', room.tenantName ?? '-'],
                          [
                            'Phone',
                            (room.tenantPhone?.isNotEmpty == true)
                                ? room.tenantPhone!
                                : '-',
                          ],
                          [
                            'ID / Passport',
                            (room.tenantIdNumber?.isNotEmpty == true)
                                ? room.tenantIdNumber!
                                : '-',
                          ],
                          [
                            'VAT',
                            room.vatRegistered
                                ? '${room.vatRate.toStringAsFixed(0)}% Registered'
                                : 'Not Registered',
                          ],
                          [
                            'Agreement Term',
                            '${room.durationMonths ?? 3} Months',
                          ],
                          [
                            'Lease Dates',
                            '${room.tenantStartDate ?? '-'} to ${room.tenantEndDate ?? '-'}',
                          ],
                          [
                            'Total Value',
                            room.totalContractValue.toStringAsFixed(2),
                          ],
                          [
                            'Next Payment Due',
                            (room.nextPaymentDate?.isNotEmpty == true)
                                ? room.nextPaymentDate!
                                : '-',
                          ],
                        ]
                      : [
                          ['Occupancy', 'Currently Vacant'],
                          ['Tenant', 'None assigned'],
                        ],
                ),
              ),
            ],
          ),
          if (alerts.isNotEmpty) ...[
            pw.SizedBox(height: 14),
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#fef2f2'),
                border: pw.Border.all(color: PdfColor.fromHex('#fecaca')),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'IMPORTANT NOTICES',
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColor.fromHex('#b91c1c'),
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  ...alerts.map(
                    (a) => pw.Padding(
                      padding: const pw.EdgeInsets.only(bottom: 2),
                      child: pw.Text(
                        '- ${a.message}',
                        style: pw.TextStyle(
                          fontSize: 9.5,
                          color: PdfColor.fromHex('#991b1b'),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          pw.SizedBox(height: 16),
          pw.Text(
            'Payment History - $periodLabel',
            style: pw.TextStyle(
              fontSize: 12,
              fontWeight: pw.FontWeight.bold,
              color: _primary,
            ),
          ),
          pw.SizedBox(height: 6),
          if (filteredPayments.isEmpty)
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: _lightBg,
                border: pw.Border.all(color: _border),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Text(
                'No payments recorded during this period.',
                style: pw.TextStyle(fontSize: 10, color: _muted),
              ),
            )
          else
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontSize: 9.5,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
              ),
              headerDecoration: pw.BoxDecoration(color: _primary),
              cellStyle: const pw.TextStyle(fontSize: 9.5),
              cellPadding: const pw.EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 6,
              ),
              border: pw.TableBorder.all(color: _border, width: 0.6),
              headers: ['Paid Date', 'Tenant', 'Period', 'Amount', 'Notes'],
              data: filteredPayments
                  .map(
                    (p) => [
                      p.paidDate,
                      p.tenantName,
                      '${p.periodMonths} month${p.periodMonths == 1 ? '' : 's'}',
                      p.amount.toStringAsFixed(2),
                      p.notes.isEmpty ? '-' : p.notes,
                    ],
                  )
                  .toList(),
            ),
          pw.SizedBox(height: 10),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Container(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 8,
              ),
              decoration: pw.BoxDecoration(
                color: _lightBg,
                border: pw.Border.all(color: _border),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Text(
                'Total Collected - $periodLabel: ${totalCollected.toStringAsFixed(2)}',
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                  color: _primary,
                ),
              ),
            ),
          ),
          pw.SizedBox(height: 36),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              _signatureBlock('Building Manager Signature'),
              _signatureBlock('Tenant Signature'),
            ],
          ),
        ],
      ),
    );

    return doc.save();
  }

  static Future<pw.MemoryImage?> _loadReportImage(String? path) async {
    if (path == null || !LocalFileService.isImagePath(path)) return null;
    return pw.MemoryImage(await File(path).readAsBytes());
  }

  static pw.Widget _reportImageCard(String label, pw.MemoryImage image) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          label,
          style: pw.TextStyle(
            fontSize: 9,
            fontWeight: pw.FontWeight.bold,
            color: _muted,
          ),
        ),
        pw.SizedBox(height: 5),
        pw.ClipRRect(
          horizontalRadius: 4,
          verticalRadius: 4,
          child: pw.Image(image, height: 92, fit: pw.BoxFit.cover),
        ),
      ],
    );
  }

  /// Generates a printable general building summary, analytics, and payment report PDF.
  static Future<Uint8List> buildBuildingReportPdf(
    List<Room> rooms,
    List<Payment> payments, {
    int? filterMonths,
    DateTime? now,
  }) async {
    final doc = pw.Document(title: 'Building report');
    final today = DateHelpers.today(now);
    final todayStr = DateHelpers.formatDate(today);
    final periodLabel = filterMonths == null
        ? 'All time'
        : 'Last $filterMonths ${filterMonths == 1 ? 'Month' : 'Months'}';
    final filteredPayments = filterPaymentsByMonths(
      payments,
      filterMonths,
      today,
    );

    final occupied = rooms.where((r) => r.isOccupied).length;
    final vacant = rooms.length - occupied;
    final occupancyPct = rooms.isEmpty ? 0.0 : (occupied / rooms.length) * 100;
    final monthlyRent = rooms.fold<double>(
      0,
      (s, r) => s + (r.isOccupied ? r.rent : 0),
    );
    final totalContractValue = rooms.fold<double>(
      0,
      (s, r) => s + r.totalContractValue,
    );
    final totalCollected = filteredPayments.fold<double>(
      0,
      (s, p) => s + p.amount,
    );
    final alerts = buildRoomAlerts(rooms, now: today);
    final profile = await BuildingProfileService.load();

    final roomCodeById = {
      for (final room in rooms)
        if (room.id != null) room.id!: room.code,
    };
    final buildingName = profile.isConfigured ? profile.name : 'BMS ET';
    final contact = [
      profile.address,
      profile.phone,
      profile.email,
    ].where((value) => value.trim().isNotEmpty).join(' | ');

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(36, 32, 36, 28),
        maxPages: 20 + rooms.length + filteredPayments.length + alerts.length,
        header: (context) => context.pageNumber == 1
            ? pw.SizedBox()
            : pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 10),
                child: pw.Text(
                  'Building report | $buildingName',
                  style: pw.TextStyle(color: _muted, fontSize: 9),
                ),
              ),
        footer: (context) => pw.Container(
          padding: const pw.EdgeInsets.only(top: 7),
          margin: const pw.EdgeInsets.only(top: 10),
          decoration: pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: _border, width: 0.6)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Building report | $todayStr',
                style: pw.TextStyle(fontSize: 8, color: _muted),
              ),
              pw.Text(
                'Page ${context.pageNumber} of ${context.pagesCount}',
                style: pw.TextStyle(fontSize: 8, color: _muted),
              ),
            ],
          ),
        ),
        build: (context) => [
          pw.Container(
            padding: const pw.EdgeInsets.only(bottom: 12),
            decoration: pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(color: _primary, width: 1.5),
              ),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'Building report',
                        style: pw.TextStyle(
                          fontSize: 25,
                          color: _primary,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        buildingName,
                        style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      if (contact.isNotEmpty) ...[
                        pw.SizedBox(height: 3),
                        pw.Text(
                          contact,
                          style: pw.TextStyle(fontSize: 9, color: _muted),
                        ),
                      ],
                    ],
                  ),
                ),
                pw.SizedBox(width: 12),
                pw.Text(
                  'Report date: $todayStr\nPayments: $periodLabel',
                  textAlign: pw.TextAlign.right,
                  style: pw.TextStyle(
                    fontSize: 9,
                    color: _muted,
                    lineSpacing: 3,
                  ),
                ),
              ],
            ),
          ),
          _buildingSectionHeading('Building summary'),
          _metricRow([
            ('Total offices', '${rooms.length}'),
            ('Occupied', '$occupied'),
            ('Vacant', '$vacant'),
            ('Occupancy rate', '${occupancyPct.toStringAsFixed(0)}%'),
          ]),
          pw.SizedBox(height: 6),
          _metricRow([
            ('Monthly rent', monthlyRent.toStringAsFixed(2)),
            ('Agreement value', totalContractValue.toStringAsFixed(2)),
            ('Rent collected', totalCollected.toStringAsFixed(2)),
            ('Active alerts', '${alerts.length}'),
          ]),
          _buildingSectionHeading('Office directory (${rooms.length})'),
          if (rooms.isEmpty)
            pw.Text(
              'No offices added.',
              style: pw.TextStyle(fontSize: 9, color: _muted),
            )
          else
            _buildingTable(
              headers: [
                'Office',
                'Location',
                'Tenant',
                'Term',
                'Lease ends',
                'Rent due',
                'Monthly rent',
                'Status',
              ],
              widths: [0.9, 1.35, 1.5, 0.62, 1.06, 1.06, 1.1, 1.5],
              numericColumn: 6,
              rows: [
                for (final room in rooms)
                  [
                    room.code,
                    '${room.block} / ${room.floor}',
                    room.isOccupied ? room.tenantName! : '-',
                    room.isOccupied ? '${room.durationMonths ?? 3} mo' : '-',
                    room.tenantEndDate ?? '-',
                    room.nextPaymentDate ?? '-',
                    room.rent.toStringAsFixed(2),
                    room.effectiveStatus(today),
                  ],
              ],
            ),
          _buildingSectionHeading(
            'Payments received (${filteredPayments.length})',
          ),
          if (filteredPayments.isEmpty)
            pw.Text(
              'No payments recorded during this period.',
              style: pw.TextStyle(fontSize: 9, color: _muted),
            )
          else
            _buildingTable(
              headers: [
                'Paid on',
                'Office',
                'Tenant',
                'Period',
                'Amount',
                'Notes',
              ],
              widths: [1.08, 0.85, 1.65, 0.7, 1.05, 2.15],
              numericColumn: 4,
              rows: [
                for (final payment in filteredPayments)
                  [
                    payment.paidDate,
                    roomCodeById[payment.roomId] ?? '#${payment.roomId}',
                    payment.tenantName,
                    '${payment.periodMonths} mo',
                    payment.amount.toStringAsFixed(2),
                    payment.notes.isEmpty ? '-' : payment.notes,
                  ],
              ],
            ),
          if (alerts.isNotEmpty) ...[
            _buildingSectionHeading(
              'Expiry and payment alerts (${alerts.length})',
            ),
            _buildingTable(
              headers: ['Status', 'Details'],
              widths: [1.2, 4],
              rows: [
                for (final alert in alerts) [alert.badge, alert.message],
              ],
            ),
          ],
        ],
      ),
    );

    return doc.save();
  }

  /// Generates CSV string for all building rooms and tenant status.
  static String buildBuildingCsv(List<Room> rooms, [DateTime? now]) {
    final today = DateHelpers.today(now);
    final buf = StringBuffer();
    buf.writeln(
      'Room Code,Block,Floor,Area m2,Monthly Rent,Status,Tenant Name,Phone,Duration Months,Start Date,End Date,Next Payment Due,Contract Value',
    );
    for (final r in rooms) {
      buf.writeln(
        [
          _csv(r.code),
          _csv(r.block),
          _csv(r.floor),
          r.areaValue?.toStringAsFixed(2) ?? '',
          r.rentValue?.toStringAsFixed(2) ?? '',
          _csv(r.effectiveStatus(today)),
          _csv(r.tenantName ?? ''),
          _csv(r.tenantPhone ?? ''),
          r.isOccupied ? '${r.durationMonths ?? 3}' : '',
          _csv(r.tenantStartDate ?? ''),
          _csv(r.tenantEndDate ?? ''),
          _csv(r.nextPaymentDate ?? ''),
          r.totalContractValue.toStringAsFixed(2),
        ].join(','),
      );
    }
    return buf.toString();
  }

  /// Generates CSV string for a single room's payment report.
  static String buildRoomPaymentsCsv(
    Room room,
    List<Payment> payments, {
    int? filterMonths,
    DateTime? now,
  }) {
    final filtered = filterPaymentsByMonths(payments, filterMonths, now);
    final buf = StringBuffer();
    buf.writeln('Room Code,Paid Date,Tenant Name,Period Months,Amount,Notes');
    for (final p in filtered) {
      buf.writeln(
        [
          _csv(room.code),
          _csv(p.paidDate),
          _csv(p.tenantName),
          '${p.periodMonths}',
          p.amount.toStringAsFixed(2),
          _csv(p.notes),
        ].join(','),
      );
    }
    return buf.toString();
  }

  static String _csv(String val) {
    final escaped = val.replaceAll('"', '""');
    return '"$escaped"';
  }

  static pw.Widget _headerBanner({
    required String title,
    required String subtitle,
    required String metaRight,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(
        color: _primary,
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  title,
                  style: pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 15,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  subtitle,
                  style: const pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 10.5,
                  ),
                ),
              ],
            ),
          ),
          pw.Text(
            metaRight,
            textAlign: pw.TextAlign.right,
            style: const pw.TextStyle(color: PdfColors.white, fontSize: 9.5),
          ),
        ],
      ),
    );
  }

  static pw.Widget _sectionBox({
    required String title,
    required List<List<String>> rows,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: _lightBg,
        border: pw.Border.all(color: _border),
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            title,
            style: pw.TextStyle(
              fontSize: 10.5,
              fontWeight: pw.FontWeight.bold,
              color: _primary,
            ),
          ),
          pw.SizedBox(height: 8),
          ...rows.map(
            (r) => pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 4),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.SizedBox(
                    width: 85,
                    child: pw.Text(
                      r[0],
                      style: pw.TextStyle(fontSize: 9, color: _muted),
                    ),
                  ),
                  pw.Expanded(
                    child: pw.Text(
                      r[1],
                      style: pw.TextStyle(
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildingSectionHeading(String title) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 13, bottom: 6),
    child: pw.Text(
      title,
      style: pw.TextStyle(
        fontSize: 11,
        fontWeight: pw.FontWeight.bold,
        color: _primary,
      ),
    ),
  );

  static pw.Widget _buildingTable({
    required List<String> headers,
    required List<double> widths,
    required List<List<String>> rows,
    int? numericColumn,
  }) => pw.TableHelper.fromTextArray(
    headers: headers,
    data: rows,
    columnWidths: {
      for (final (index, width) in widths.indexed)
        index: pw.FlexColumnWidth(width),
    },
    cellAlignments: {?numericColumn: pw.Alignment.centerRight},
    headerStyle: pw.TextStyle(
      fontSize: 8,
      fontWeight: pw.FontWeight.bold,
      color: _primary,
    ),
    headerDecoration: pw.BoxDecoration(color: _lightBg),
    oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
    cellStyle: const pw.TextStyle(fontSize: 8),
    cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
    border: pw.TableBorder(
      top: pw.BorderSide(color: _border, width: 0.5),
      horizontalInside: pw.BorderSide(color: _border, width: 0.4),
      bottom: pw.BorderSide(color: _border, width: 0.5),
    ),
  );

  static pw.Widget _metricRow(List<(String, String)> metrics) => pw.Row(
    children: [
      for (final (index, (label, value)) in metrics.indexed) ...[
        if (index > 0) pw.SizedBox(width: 6),
        pw.Expanded(
          child: pw.Container(
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(
              color: _lightBg,
              border: pw.Border.all(color: _border, width: 0.5),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  label,
                  style: pw.TextStyle(fontSize: 8.5, color: _muted),
                ),
                pw.SizedBox(height: 3),
                pw.FittedBox(
                  fit: pw.BoxFit.scaleDown,
                  alignment: pw.Alignment.centerLeft,
                  child: pw.Text(
                    value,
                    style: pw.TextStyle(
                      fontSize: 13,
                      fontWeight: pw.FontWeight.bold,
                      color: _primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ],
  );

  static pw.Widget _signatureBlock(String label) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Container(width: 190, height: 1, color: _muted),
        pw.SizedBox(height: 4),
        pw.Text(label, style: pw.TextStyle(fontSize: 9, color: _muted)),
      ],
    );
  }
}
