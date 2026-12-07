import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../models/payment.dart';
import '../models/room.dart';
import '../services/report_pdf_service.dart';
import '../utils/constants.dart';
import '../utils/date_helpers.dart';
import 'right_side_sheet.dart';

/// Right-side printable & exportable PDF/CSV report preview sheet.
class ReportPreviewSheet extends StatefulWidget {
  final Room? room;
  final List<Room> rooms;
  final List<Payment> payments;
  final int? initialMonths;

  const ReportPreviewSheet({
    super.key,
    this.room,
    this.rooms = const [],
    this.payments = const [],
    this.initialMonths,
  });

  /// Convenience launcher for a single room's printable report.
  static Future<void> openForRoom(
    BuildContext context, {
    required Room room,
    required List<Payment> payments,
    int? initialMonths,
    bool replaceCurrent = false,
  }) {
    return showRightSideSheet(
      context: context,
      width: 780,
      replaceCurrent: replaceCurrent,
      builder: (_) => ReportPreviewSheet(
        room: room,
        payments: payments,
        initialMonths: initialMonths ?? room.durationMonths,
      ),
    );
  }

  /// Convenience launcher for the general building report.
  static Future<void> openForBuilding(
    BuildContext context, {
    required List<Room> rooms,
    required List<Payment> payments,
    int? initialMonths,
  }) {
    return showRightSideSheet(
      context: context,
      width: 780,
      builder: (_) => ReportPreviewSheet(
        rooms: rooms,
        payments: payments,
        initialMonths: initialMonths,
      ),
    );
  }

  @override
  State<ReportPreviewSheet> createState() => _ReportPreviewSheetState();
}

class _ReportPreviewSheetState extends State<ReportPreviewSheet> {
  int? _selectedMonths;
  bool _busy = false;

  bool get isRoomReport => widget.room != null;

  @override
  void initState() {
    super.initState();
    _selectedMonths = widget.initialMonths;
  }

  String get _baseFileName {
    final today = DateHelpers.formatDate(DateHelpers.today());
    final period = _selectedMonths == null ? 'general' : '${_selectedMonths}m';
    if (isRoomReport) {
      final safeCode = widget.room!.code.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
      return 'room_${safeCode}_report_${period}_$today';
    }
    return 'building_report_${period}_$today';
  }

  Future<Uint8List> _generatePdf() {
    if (isRoomReport) {
      return ReportPdfService.buildRoomReportPdf(
        widget.room!,
        widget.payments,
        filterMonths: _selectedMonths,
      );
    }
    return ReportPdfService.buildBuildingReportPdf(
      widget.rooms,
      widget.payments,
      filterMonths: _selectedMonths,
    );
  }

  Future<void> _printReport() async {
    setState(() => _busy = true);
    try {
      final bytes = await _generatePdf();
      await Printing.layoutPdf(
        name: '$_baseFileName.pdf',
        onLayout: (_) async => bytes,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Print failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportPdf() async {
    setState(() => _busy = true);
    try {
      final bytes = await _generatePdf();
      final savedUri = await FilePicker.saveFile(
        dialogTitle: 'Export PDF Report',
        fileName: '$_baseFileName.pdf',
        bytes: bytes,
        mimeType: 'application/pdf',
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );
      if (savedUri == null) return;

      final finalPath =
          savedUri.scheme == 'file' ? savedUri.toFilePath() : savedUri.toString();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('PDF saved to $finalPath'),
            action: savedUri.scheme == 'file'
                ? SnackBarAction(
                    label: 'Open',
                    onPressed: () => _openExternally(finalPath),
                  )
                : null,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to export PDF: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportCsv() async {
    setState(() => _busy = true);
    try {
      final csvContent = isRoomReport
          ? ReportPdfService.buildRoomPaymentsCsv(
              widget.room!,
              widget.payments,
              filterMonths: _selectedMonths,
            )
          : ReportPdfService.buildBuildingCsv(widget.rooms);

      final savedUri = await FilePicker.saveFile(
        dialogTitle: 'Export CSV Report',
        fileName: '$_baseFileName.csv',
        bytes: Uint8List.fromList(utf8.encode(csvContent)),
        mimeType: 'text/csv',
        type: FileType.custom,
        allowedExtensions: const ['csv'],
      );
      if (savedUri == null) return;

      final finalPath =
          savedUri.scheme == 'file' ? savedUri.toFilePath() : savedUri.toString();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('CSV exported to $finalPath')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to export CSV: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openExternally(String path) async {
    try {
      if (Platform.isLinux) {
        await Process.run('xdg-open', [path]);
      } else if (Platform.isMacOS) {
        await Process.run('open', [path]);
      } else if (Platform.isWindows) {
        await Process.run('cmd', ['/c', 'start', '', path]);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final title = isRoomReport
        ? 'Printable Report · Room ${widget.room!.code}'
        : 'Printable General Building Report';
    final subtitle = isRoomReport
        ? 'Print or export tenant agreement and payment statement as PDF or CSV.'
        : 'Print or export overall occupancy, revenue, alerts, and payments as PDF or CSV.';

    return RightSideSheetLayout(
      title: title,
      subtitle: subtitle,
      icon: Icons.print_rounded,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            child: Row(
              children: [
                const Text(
                  'Report Period:',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('General (All)'),
                        selected: _selectedMonths == null,
                        onSelected: (_) => setState(() => _selectedMonths = null),
                      ),
                      for (final m in const [3, 6, 12])
                        ChoiceChip(
                          label: Text('$m Months'),
                          selected: _selectedMonths == m,
                          onSelected: (_) => setState(() => _selectedMonths = m),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.borderColor),
          Expanded(
            child: PdfPreview(
              key: ValueKey('pdf_preview_${_selectedMonths ?? "all"}'),
              build: (_) => _generatePdf(),
              useActions: false,
              canChangePageFormat: false,
              canChangeOrientation: false,
              canDebug: false,
              pdfFileName: '$_baseFileName.pdf',
              loadingWidget: const Center(child: CircularProgressIndicator()),
            ),
          ),
        ],
      ),
      footer: Row(
        children: [
          OutlinedButton.icon(
            onPressed: _busy ? null : _exportCsv,
            icon: const Icon(Icons.table_view_outlined, size: 18),
            label: const Text('Export CSV'),
          ),
          const Spacer(),
          OutlinedButton.icon(
            onPressed: _busy ? null : _exportPdf,
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
            label: const Text('Save PDF'),
          ),
          const SizedBox(width: 10),
          FilledButton.icon(
            onPressed: _busy ? null : _printReport,
            icon: const Icon(Icons.print_rounded, size: 18),
            label: const Text('Print Document'),
          ),
        ],
      ),
    );
  }
}
