import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:pdf/pdf.dart';

import '../localization/app_localizations.dart';
import '../models/payment.dart';
import '../models/room.dart';
import '../services/local_file_service.dart';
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
  final _messages = GlobalKey<ScaffoldMessengerState>();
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
    } catch (_) {
      if (mounted) {
        _showMessage(context.tr('printError'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _export({required bool pdf}) async {
    setState(() => _busy = true);
    try {
      final bytes = pdf
          ? await _previewBytes()
          : Uint8List.fromList(utf8.encode(_csvContent()));
      if (!mounted) return;
      final labels = MaterialLocalizations.of(context);
      final saved = await LocalFileService.saveExport(
        filename: pdf
            ? '$_baseFileName.pdf'
            : isRoomReport
            ? '$_baseFileName.csv'
            : 'building_offices_${DateHelpers.formatDate(_reportDate)}.csv',
        bytes: bytes,
        mimeType: pdf ? 'application/pdf' : 'text/csv',
        title: context.tr(pdf ? 'exportPdfReport' : 'exportCsvReport'),
        cancelLabel: labels.cancelButtonLabel,
        saveLabel: labels.saveButtonLabel,
      );
      if (!mounted || saved == null) return;
      final path = saved.scheme == 'file'
          ? saved.toFilePath()
          : saved.toString();
      _showMessage(
        context.tr('fileSavedLocally').replaceAll('{file}', path),
        action: saved.scheme == 'file'
            ? SnackBarAction(
                label: context.tr('open'),
                onPressed: () => _openExport(saved),
              )
            : null,
      );
    } catch (error) {
      debugPrint('Report export failed: $error');
      if (mounted) _showMessage(context.tr('exportReportError'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _csvContent() => isRoomReport
      ? ReportPdfService.buildRoomPaymentsCsv(
          widget.room!,
          widget.payments,
          filterMonths: _selectedMonths,
          now: _reportDate,
        )
      : ReportPdfService.buildBuildingCsv(widget.rooms, _reportDate);

  Future<void> _openExport(Uri file) async {
    final opened = await LocalFileService.openExternally(file);
    if (!mounted || opened) return;
    _showMessage(context.tr('fileOpenError'));
  }

  void _showMessage(String message, {SnackBarAction? action}) {
    _messages.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), action: action));
  }

  @override
  Widget build(BuildContext context) {
    final title = isRoomReport
        ? context.tr('officeReport').replaceAll('{office}', widget.room!.code)
        : context.tr('buildingReport');
    final months = {3, 6, 12, ?_selectedMonths}.toList()..sort();

    return ScaffoldMessenger(
      key: _messages,
      child: Scaffold(
        body: RightSideSheetLayout(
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
                    decoration: InputDecoration(
                      labelText: context.tr('paymentPeriod'),
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      DropdownMenuItem(
                        value: 0,
                        child: Text(context.tr('allTime')),
                      ),
                      for (final month in months)
                        DropdownMenuItem(
                          value: month,
                          child: Text(
                            context
                                .tr(month == 1 ? 'lastMonth' : 'lastMonths')
                                .replaceAll('{count}', '$month'),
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
                  loadingWidget: const Center(
                    child: CircularProgressIndicator(),
                  ),
                  onError: (context, error) => Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(context.tr('pdfPreviewError')),
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => setState(_resetPreview),
                          child: Text(context.tr('tryAgain')),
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
                onPressed: _busy ? null : () => _export(pdf: false),
                icon: const Icon(Icons.table_view_outlined, size: 18),
                label: Text(context.tr('exportCsv')),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _export(pdf: true),
                icon: const Icon(Icons.download_outlined, size: 18),
                label: Text(context.tr('savePdf')),
              ),
              FilledButton.icon(
                onPressed: _busy ? null : _printReport,
                icon: const Icon(Icons.print_outlined, size: 18),
                label: Text(context.tr('print')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
