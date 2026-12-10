import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:pdf/pdf.dart';
import 'package:url_launcher/url_launcher.dart';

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
  Future<Uint8List>? _pdf;
  int _previewRevision = 0;
  late final _reportDate = DateHelpers.today();

  bool get isRoomReport => widget.room != null;

  @override
  void initState() {
    super.initState();
    final initialMonths = widget.initialMonths;
    _selectedMonths = initialMonths != null && initialMonths > 0
        ? initialMonths
        : null;
  }

  String get _baseFileName {
    final today = DateHelpers.formatDate(_reportDate);
    final period = _selectedMonths == null ? 'general' : '${_selectedMonths}m';
    if (isRoomReport) {
      final safeCode = widget.room!.code.replaceAll(
        RegExp(r'[^A-Za-z0-9_-]'),
        '_',
      );
      return 'room_${safeCode}_report_${period}_$today';
    }
    return 'building_report_${period}_$today';
  }

  Future<Uint8List> _previewBytes() => _pdf ??= _generatePdf();

  void _resetPreview() {
    _pdf = null;
    _previewRevision++;
  }

  Future<Uint8List> _generatePdf() {
    if (isRoomReport) {
      return ReportPdfService.buildRoomReportPdf(
        widget.room!,
        widget.payments,
        filterMonths: _selectedMonths,
        now: _reportDate,
      );
    }
    return ReportPdfService.buildBuildingReportPdf(
      widget.rooms,
      widget.payments,
      filterMonths: _selectedMonths,
      now: _reportDate,
    );
  }

  Future<void> _printReport() async {
    setState(() => _busy = true);
    try {
      final bytes = await _previewBytes();
      await Printing.layoutPdf(
        name: '$_baseFileName.pdf',
        format: PdfPageFormat.a4,
        dynamicLayout: false,
        onLayout: (_) async => bytes,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Print failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportPdf() async {
    setState(() => _busy = true);
    try {
      final bytes = await _previewBytes();
      final savedUri = await FilePicker.saveFile(
        dialogTitle: 'Export PDF Report',
        fileName: '$_baseFileName.pdf',
        bytes: bytes,
        mimeType: 'application/pdf',
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );
      if (savedUri == null) return;

      final finalPath = savedUri.scheme == 'file'
          ? savedUri.toFilePath()
          : savedUri.toString();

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
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed to export PDF: $e')));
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
              now: _reportDate,
            )
          : ReportPdfService.buildBuildingCsv(widget.rooms, _reportDate);

      final savedUri = await FilePicker.saveFile(
        dialogTitle: 'Export CSV Report',
        fileName: isRoomReport
            ? '$_baseFileName.csv'
            : 'building_offices_${DateHelpers.formatDate(_reportDate)}.csv',
        bytes: Uint8List.fromList(utf8.encode(csvContent)),
        mimeType: 'text/csv',
        type: FileType.custom,
        allowedExtensions: const ['csv'],
      );
      if (savedUri == null) return;

      final finalPath = savedUri.scheme == 'file'
          ? savedUri.toFilePath()
          : savedUri.toString();

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('CSV exported to $finalPath')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed to export CSV: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openExternally(String path) async {
    try {
      final opened = await launchUrl(
        Uri.file(path),
        mode: LaunchMode.externalApplication,
      );
      if (opened || !mounted) return;
    } catch (_) {
      if (!mounted) return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Could not open the saved PDF.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = isRoomReport
        ? 'Room ${widget.room!.code} report'
        : 'General building report';
    final months = {3, 6, 12, ?_selectedMonths}.toList()..sort();

    return RightSideSheetLayout(
      title: title,
      subtitle: 'A4 PDF',
      icon: Icons.description_outlined,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            alignment: AlignmentDirectional.centerStart,
            child: SizedBox(
              width: 260,
              child: DropdownButtonFormField<int>(
                initialValue: _selectedMonths ?? 0,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Payment period',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  const DropdownMenuItem(value: 0, child: Text('All time')),
                  for (final month in months)
                    DropdownMenuItem(
                      value: month,
                      child: Text(
                        month == 1 ? 'Last month' : 'Last $month months',
                      ),
                    ),
                ],
                onChanged: _busy
                    ? null
                    : (value) {
                        final selected = value == 0 ? null : value;
                        if (_selectedMonths == selected) return;
                        setState(() {
                          _selectedMonths = selected;
                          _resetPreview();
                        });
                      },
              ),
            ),
          ),
          if (_busy)
            const LinearProgressIndicator(minHeight: 2)
          else
            const Divider(height: 2, color: AppColors.borderColor),
          Expanded(
            child: PdfPreview(
              key: ValueKey(_previewRevision),
              build: (_) => _previewBytes(),
              initialPageFormat: PdfPageFormat.a4,
              maxPageWidth: 650,
              useActions: false,
              canChangePageFormat: false,
              canChangeOrientation: false,
              canDebug: false,
              dynamicLayout: false,
              pdfFileName: '$_baseFileName.pdf',
              loadingWidget: const Center(child: CircularProgressIndicator()),
              onError: (context, error) => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Could not load the PDF preview.'),
                    TextButton(
                      onPressed: _busy ? null : () => setState(_resetPreview),
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      footer: Wrap(
        alignment: WrapAlignment.end,
        spacing: 8,
        runSpacing: 4,
        children: [
          TextButton.icon(
            onPressed: _busy ? null : _exportCsv,
            icon: const Icon(Icons.table_view_outlined, size: 18),
            label: const Text('Export CSV'),
          ),
          OutlinedButton.icon(
            onPressed: _busy ? null : _exportPdf,
            icon: const Icon(Icons.download_outlined, size: 18),
            label: const Text('Save PDF'),
          ),
          FilledButton.icon(
            onPressed: _busy ? null : _printReport,
            icon: const Icon(Icons.print_outlined, size: 18),
            label: const Text('Print'),
          ),
        ],
      ),
    );
  }
}
