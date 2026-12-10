import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/room/room_bloc.dart';
import '../bloc/room/room_event.dart';
import '../bloc/room/room_state.dart';
import '../database/store.dart';
import '../models/payment.dart';
import '../models/room.dart';
import '../utils/constants.dart';
import '../utils/date_helpers.dart';
import '../localization/app_localizations.dart';
import '../widgets/report_preview_sheet.dart';
import '../widgets/room_dialog.dart';
import '../widgets/rent_payment_status.dart';
import '../widgets/room_table.dart';
import '../widgets/search_bar.dart';
import '../services/local_file_service.dart';
import '../services/spreadsheet_service.dart';

enum RoomFilter { all, occupied, vacant, attention }

class RoomsScreen extends StatefulWidget {
  final List<Room> rooms;
  final List<Payment> payments;
  final List<Payment> paymentHistory;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;

  const RoomsScreen({
    super.key,
    required this.rooms,
    this.payments = const [],
    this.paymentHistory = const [],
    required this.searchQuery,
    required this.onSearchChanged,
  });

  @override
  State<RoomsScreen> createState() => _RoomsScreenState();
}

class _RoomsScreenState extends State<RoomsScreen> {
  late TextEditingController _searchController;
  RoomFilter _filter = RoomFilter.all;
  String? _importPhase;
  String? _importError;
  RoomsImported? _importResult;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.searchQuery);
  }

  @override
  void didUpdateWidget(RoomsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.searchQuery != oldWidget.searchQuery &&
        _searchController.text != widget.searchQuery) {
      _searchController.text = widget.searchQuery;
    }
  }

  Future<void> _addRoom() async {
    final result = await RoomDialog.show(context);
    if (result != null && mounted) {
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

  Future<void> _importSpreadsheet() async {
    if (_importPhase != null) return;
    final bloc = context.read<RoomBloc>();
    setState(() {
      _importPhase = 'officeImportChooseFile';
      _importError = null;
      _importResult = null;
    });
    try {
      final labels = MaterialLocalizations.of(context);
      final file = await LocalFileService.pickSpreadsheet(
        title: context.tr('selectSpreadsheet'),
        cancelLabel: labels.cancelButtonLabel,
        openLabel: context.tr('open'),
      );
      if (file == null) {
        if (mounted) setState(() => _importPhase = null);
        return;
      }
      if (mounted) setState(() => _importPhase = 'officeImportReading');
      final imported = await compute(
        (input) => SpreadsheetService.readFile(input.filename, input.bytes),
        file,
      );
      if (imported.isEmpty) {
        _finishImport(error: 'noOfficeNamesInExcel');
        return;
      }
      if (bloc.isClosed) return;
      if (mounted) setState(() => _importPhase = 'officeImportSaving');
      bloc.add(
        RoomImport([
          for (final item in imported)
            Room(
              code: item.name,
              block: item.block,
              floor: item.floor,
              area: item.area,
              rent: item.rent,
              tenantName: item.tenantName,
              tenantPhone: item.tenantPhone,
              tenantAlternatePhone: item.tenantAlternatePhone,
              tenantEmail: item.tenantEmail,
              roomNotes: item.notes,
            ),
        ]),
      );
    } catch (error) {
      debugPrint('Office import failed: $error');
      _finishImport(error: 'importSpreadsheetError');
    }
  }

  void _finishImport({RoomsImported? result, String? error}) {
    if (!mounted) return;
    setState(() {
      _importPhase = null;
      _importResult = result;
      _importError = error;
    });
  }

  Future<void> _exportSpreadsheet() async {
    try {
      final offices = await Store.rooms();
      if (!mounted) return;
      final labels = MaterialLocalizations.of(context);
      final saved = await LocalFileService.saveExport(
        title: context.tr('exportOfficesExcel'),
        filename: 'BMS ET_rooms.xlsx',
        bytes: SpreadsheetService.exportXlsx(offices),
        mimeType:
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        cancelLabel: labels.cancelButtonLabel,
        saveLabel: labels.saveButtonLabel,
      );
      if (!mounted || saved == null) return;
      final path = saved.scheme == 'file'
          ? saved.toFilePath()
          : saved.toString();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr('fileSavedLocally').replaceAll('{file}', path),
          ),
          action: saved.scheme == 'file'
              ? SnackBarAction(
                  label: context.tr('open'),
                  onPressed: () async {
                    final opened = await LocalFileService.openExternally(saved);
                    if (!mounted || opened) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(context.tr('fileOpenError'))),
                    );
                  },
                )
              : null,
        ),
      );
    } catch (error) {
      debugPrint('Office spreadsheet export failed: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('exportSpreadsheetError'))),
      );
    }
  }

  Future<void> _confirmClearAll() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.tr('clearRooms')),
        content: Text(context.tr('clearRoomsDescription')),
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
            child: Text(context.tr('clearData')),
          ),
        ],
      ),
    );
    if (confirm == true && mounted) {
      _searchController.clear();
      widget.onSearchChanged('');
      context.read<RoomBloc>().add(const RoomClearAll());
    }
  }

  List<Room> _filteredRooms() {
    return widget.rooms.where((r) {
      switch (_filter) {
        case RoomFilter.all:
          return true;
        case RoomFilter.occupied:
          return r.isOccupied;
        case RoomFilter.vacant:
          return !r.isOccupied;
        case RoomFilter.attention:
          return _needsAttention(r);
      }
    }).toList();
  }

  Future<void> _setPaymentStatus(Room room, bool paid, int months) async {
    final amount = paid ? room.rent * months : 0.0;
    final bloc = context.read<RoomBloc>();
    final due = room.nextPaymentDateParsed;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${room.code} · ${context.tr(paid ? 'paid' : 'notPaid')}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (due != null) ...[
              Text(
                '${context.tr('paymentDue')} · ${DateHelpers.formatDate(due)}',
              ),
              const SizedBox(height: 8),
            ],
            Text(
              paid
                  ? '${rentMonthsLabel(context, months)} · ${amount.toStringAsFixed(2)}'
                  : context.tr('confirmRentUnpaid'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.tr(paid ? 'paid' : 'notPaid')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || bloc.isClosed) return;
    bloc.add(
      RoomRecordPayment(
        roomId: room.id!,
        tenantName: room.tenantName ?? '',
        amount: amount,
        periodMonths: months,
        paidDate: DateHelpers.formatDate(DateHelpers.today()),
        isPaid: paid,
        expectedRoom: room,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredRooms();
    final attentionCount = widget.rooms.where(_needsAttention).length;

    return BlocListener<RoomBloc, RoomState>(
      listener: (context, state) {
        if (state is RoomsImported) {
          _finishImport(result: state);
        } else if (state is RoomError &&
            state.localizationKey == 'importSpreadsheetError') {
          _finishImport(error: 'importSpreadsheetError');
        }
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 600;
          final scrollPage = compact || constraints.maxHeight < 580;
          final content = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildToolbar(context, compact),
              const SizedBox(height: 16),
              _buildOfficeSummary(context),
              const SizedBox(height: 16),
              if (!scrollPage) ...[
                _buildListControls(context),
                const SizedBox(height: 8),
              ],
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _filterChip(
                    label: context.tr('all'),
                    count: widget.rooms.length,
                    selected: _filter == RoomFilter.all,
                    onSelected: (_) => setState(() => _filter = RoomFilter.all),
                  ),
                  _filterChip(
                    label: context.tr('occupied'),
                    count: widget.rooms.where((r) => r.isOccupied).length,
                    selected: _filter == RoomFilter.occupied,
                    onSelected: (_) =>
                        setState(() => _filter = RoomFilter.occupied),
                  ),
                  _filterChip(
                    label: context.tr('vacant'),
                    count: widget.rooms.where((r) => !r.isOccupied).length,
                    selected: _filter == RoomFilter.vacant,
                    onSelected: (_) =>
                        setState(() => _filter = RoomFilter.vacant),
                  ),
                  _filterChip(
                    label: context.tr('needsAttention'),
                    count: attentionCount,
                    selected: _filter == RoomFilter.attention,
                    onSelected: (_) =>
                        setState(() => _filter = RoomFilter.attention),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (scrollPage)
                RoomTable(
                  rooms: filtered,
                  paymentHistory: widget.paymentHistory,
                  onPaymentStatus: _setPaymentStatus,
                  shrinkWrap: true,
                  emptyMessage: widget.rooms.isEmpty
                      ? context.tr('noRooms')
                      : context.tr('noMatches'),
                )
              else
                Expanded(
                  child: RoomTable(
                    rooms: filtered,
                    paymentHistory: widget.paymentHistory,
                    onPaymentStatus: _setPaymentStatus,
                    emptyMessage: widget.rooms.isEmpty
                        ? context.tr('noRooms')
                        : context.tr('noMatches'),
                  ),
                ),
            ],
          );

          return Padding(
            padding: EdgeInsets.all(compact ? 12 : 24),
            child: scrollPage
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildListControls(context),
                      const SizedBox(height: 12),
                      Expanded(child: SingleChildScrollView(child: content)),
                    ],
                  )
                : content,
          );
        },
      ),
    );
  }

  bool _needsAttention(Room room) =>
      room.needsOfficeDetails ||
      room.isAgreementExpired() ||
      room.isAgreementExpiringSoon() ||
      room.isPaymentOverdue();

  Widget _buildImportStatus() {
    final phase = _importPhase;
    final result = _importResult;
    final error = _importError;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: error == null
              ? const Color(0xffedf4f1)
              : const Color(0xfffef2f2),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            if (phase != null) ...[
              Text(context.tr(phase)),
              const LinearProgressIndicator(),
            ],
            if (error != null) Text(context.tr(error)),
            if (result != null) ...[
              Text(
                context
                    .tr('officeImportSummary')
                    .replaceAll('{added}', '${result.added}')
                    .replaceAll('{skipped}', '${result.skipped}'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              if (result.incomplete > 0)
                Text(
                  context
                      .tr('officeImportNeedsDetails')
                      .replaceAll('{count}', '${result.incomplete}'),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildToolbar(BuildContext context, bool compact) {
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('roomListTitle'),
          style: TextStyle(
            color: AppColors.textDark,
            fontSize: compact ? 22 : 28,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          context.tr('roomListSubtitle'),
          style: const TextStyle(fontSize: 13, color: Colors.black54),
        ),
      ],
    );
    final addOffice = FilledButton.icon(
      onPressed: _addRoom,
      icon: const Icon(Icons.add_rounded, size: 19),
      label: Text(context.tr('addSpace')),
    );

    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [title, const SizedBox(height: 8), addOffice],
      );
    }

    return Row(
      children: [
        Expanded(child: title),
        const SizedBox(width: 16),
        addOffice,
      ],
    );
  }

  Widget _buildListControls(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: GlobalSearchBar(
                  controller: _searchController,
                  onChanged: widget.onSearchChanged,
                  hintText: context.tr('searchRooms'),
                ),
              ),
            ),
            const SizedBox(width: 8),
            MenuAnchor(
              builder: (context, controller, _) => IconButton.outlined(
                tooltip: MaterialLocalizations.of(context).showMenuTooltip,
                onPressed: () =>
                    controller.isOpen ? controller.close() : controller.open(),
                icon: const Icon(Icons.more_horiz_rounded),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: AppColors.borderColor),
                ),
              ),
              menuChildren: [
                MenuItemButton(
                  onPressed: _importPhase == null ? _importSpreadsheet : null,
                  leadingIcon: const Icon(Icons.upload_file_outlined),
                  child: Text(context.tr('importExcel')),
                ),
                MenuItemButton(
                  onPressed: _exportSpreadsheet,
                  leadingIcon: const Icon(Icons.download_outlined),
                  child: Text(context.tr('exportExcel')),
                ),
                MenuItemButton(
                  onPressed: () => ReportPreviewSheet.openForBuilding(
                    context,
                    rooms: widget.rooms,
                    payments: widget.payments,
                  ),
                  leadingIcon: const Icon(Icons.print_outlined),
                  child: Text(context.tr('reportPdf')),
                ),
                if (widget.rooms.isNotEmpty)
                  MenuItemButton(
                    onPressed: _confirmClearAll,
                    leadingIcon: const Icon(Icons.delete_sweep_outlined),
                    child: Text(context.tr('clearList')),
                  ),
              ],
            ),
          ],
        ),
        if (_importPhase != null ||
            _importError != null ||
            _importResult != null) ...[
          const SizedBox(height: 8),
          _buildImportStatus(),
        ],
      ],
    );
  }

  Widget _filterChip({
    required String label,
    required int count,
    required bool selected,
    required ValueChanged<bool> onSelected,
  }) {
    final accent = label == context.tr('needsAttention')
        ? const Color(0xffb91c1c)
        : label == context.tr('occupied')
        ? AppColors.successColor
        : AppColors.primary;

    return Semantics(
      selected: selected,
      child: OutlinedButton(
        onPressed: () => onSelected(!selected),
        style: OutlinedButton.styleFrom(
          foregroundColor: selected ? accent : AppColors.textDark,
          backgroundColor: selected
              ? accent.withValues(alpha: 0.11)
              : Colors.white,
          side: BorderSide(color: selected ? accent : AppColors.borderColor),
          minimumSize: const Size(0, 36),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? accent : Colors.black87,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  fontSize: 13,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              constraints: const BoxConstraints(minWidth: 24),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? accent : AppColors.lightSurface,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: selected ? accent : AppColors.borderColor,
                ),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  color: selected ? Colors.white : accent,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOfficeSummary(BuildContext context) {
    final occupied = widget.rooms.where((room) => room.isOccupied).length;
    final vacant = widget.rooms.length - occupied;
    final monthly = widget.rooms.fold<double>(
      0,
      (sum, room) => sum + (room.isOccupied ? room.rent : 0),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 8.0;
        final wide = constraints.maxWidth >= 560;
        final paired = constraints.maxWidth >= 260;
        final count = wide ? 3 : (paired ? 2 : 1);
        final width = (constraints.maxWidth - spacing * (count - 1)) / count;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            _summaryItem(
              context.tr('occupied'),
              '$occupied',
              Icons.meeting_room_outlined,
              AppColors.successColor,
              width,
            ),
            _summaryItem(
              context.tr('vacant'),
              '$vacant',
              Icons.door_front_door_outlined,
              AppColors.primary,
              width,
            ),
            _summaryItem(
              context.tr('monthlyRent'),
              monthly.toStringAsFixed(0),
              Icons.payments_outlined,
              const Color(0xff7c5e10),
              wide ? width : constraints.maxWidth,
            ),
          ],
        );
      },
    );
  }

  Widget _summaryItem(
    String label,
    String value,
    IconData icon,
    Color color,
    double width,
  ) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderColor),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 17),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    value,
                    style: const TextStyle(
                      color: AppColors.textDark,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }
}
