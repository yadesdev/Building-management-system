import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/room/room_bloc.dart';
import '../bloc/room/room_event.dart';
import '../models/payment.dart';
import '../models/room.dart';
import '../utils/constants.dart';
import '../localization/app_localizations.dart';
import '../widgets/report_preview_sheet.dart';
import '../widgets/room_dialog.dart';
import '../widgets/room_table.dart';
import '../widgets/search_bar.dart';
import '../services/spreadsheet_service.dart';

enum RoomFilter { all, occupied, vacant, attention }

class RoomsScreen extends StatefulWidget {
  final List<Room> rooms;
  final List<Payment> payments;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;

  const RoomsScreen({
    super.key,
    required this.rooms,
    this.payments = const [],
    required this.searchQuery,
    required this.onSearchChanged,
  });

  @override
  State<RoomsScreen> createState() => _RoomsScreenState();
}

class _RoomsScreenState extends State<RoomsScreen> {
  late TextEditingController _searchController;
  RoomFilter _filter = RoomFilter.all;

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
    try {
      final result = await FilePicker.pickFiles(
        dialogTitle: 'Select an Excel or CSV file',
        type: FileType.custom,
        allowedExtensions: const ['xlsx', 'csv'],
      );
      if (result.isEmpty) return;

      final file = result.first;
      final bytes = await file.readAsBytes();

      final imported = await SpreadsheetService.readFile(file.name, bytes);
      if (!mounted) return;
      if (imported.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('noOfficeNamesInExcel'))),
        );
        return;
      }

      final existingNames = widget.rooms
          .map((room) => room.code.toLowerCase())
          .toSet();
      var added = 0;
      for (final item in imported) {
        if (existingNames.contains(item.name.toLowerCase())) continue;
        existingNames.add(item.name.toLowerCase());
        context.read<RoomBloc>().add(
          RoomAdd(
            room: Room(
              code: item.name,
              block: item.block,
              floor: item.floor,
              area: item.area,
              rent: item.rent,
              status: 'Vacant',
              roomNotes: item.notes,
            ),
          ),
        );
        added++;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Imported $added room${added == 1 ? '' : 's'} from spreadsheet.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not import spreadsheet: $error')),
      );
    }
  }

  Future<void> _exportSpreadsheet() async {
    try {
      final bytes = SpreadsheetService.exportXlsx(widget.rooms);
      final path = await FilePicker.saveFile(
        dialogTitle: context.tr('exportOfficesExcel'),
        fileName: 'BMS ET_rooms.xlsx',
        type: FileType.custom,
        allowedExtensions: const ['xlsx'],
        bytes: bytes,
        mimeType:
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      if (path == null) return;

      final finalPath = path.scheme == 'file'
          ? path.toFilePath()
          : path.toString();
      await File(finalPath).writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.tr('officesExported'))));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not export Excel file: $error')),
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
          return r.isOccupied &&
              (r.isAgreementExpired() ||
                  r.isAgreementExpiringSoon() ||
                  r.isPaymentOverdue());
      }
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredRooms();
    final attentionCount = widget.rooms
        .where(
          (r) =>
              r.isOccupied &&
              (r.isAgreementExpired() ||
                  r.isAgreementExpiringSoon() ||
                  r.isPaymentOverdue()),
        )
        .length;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 1120;
        final content = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildToolbar(context, compact),
            const SizedBox(height: 16),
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
            _buildOfficeSummary(context),
            const SizedBox(height: 16),
            if (compact)
              RoomTable(
                rooms: filtered,
                shrinkWrap: true,
                emptyMessage: widget.rooms.isEmpty
                    ? context.tr('noRooms')
                    : context.tr('noMatches'),
              )
            else
              Expanded(
                child: RoomTable(
                  rooms: filtered,
                  emptyMessage: widget.rooms.isEmpty
                      ? context.tr('noRooms')
                      : context.tr('noMatches'),
                ),
              ),
          ],
        );

        return Padding(
          padding: EdgeInsets.all(compact ? 16 : 32),
          child: compact ? SingleChildScrollView(child: content) : content,
        );
      },
    );
  }

  Widget _buildToolbar(BuildContext context, bool compact) {
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('roomListTitle'),
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          context.tr('roomListSubtitle'),
          style: const TextStyle(fontSize: 13, color: Colors.black54),
        ),
      ],
    );
    final search = SizedBox(
      width: compact ? double.infinity : 250,
      child: GlobalSearchBar(
        controller: _searchController,
        onChanged: widget.onSearchChanged,
        hintText: context.tr('searchRooms'),
      ),
    );
    final actions = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: _importSpreadsheet,
          icon: const Icon(Icons.upload_file_outlined, size: 18),
          label: Text(context.tr('importExcel')),
        ),
        OutlinedButton.icon(
          onPressed: _exportSpreadsheet,
          icon: const Icon(Icons.download_outlined, size: 18),
          label: Text(context.tr('exportExcel')),
        ),
        OutlinedButton.icon(
          onPressed: () => ReportPreviewSheet.openForBuilding(
            context,
            rooms: widget.rooms,
            payments: widget.payments,
          ),
          icon: const Icon(Icons.print_outlined, size: 18),
          label: Text(context.tr('reportPdf')),
        ),
        if (widget.rooms.isNotEmpty)
          OutlinedButton.icon(
            onPressed: _confirmClearAll,
            icon: const Icon(Icons.delete_sweep_outlined, size: 18),
            label: Text(context.tr('clearList')),
          ),
        FilledButton.icon(
          onPressed: _addRoom,
          icon: const Icon(Icons.add),
          label: Text(context.tr('addSpace')),
        ),
      ],
    );

    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title,
          const SizedBox(height: 14),
          search,
          const SizedBox(height: 10),
          actions,
        ],
      );
    }

    return Row(
      children: [
        Expanded(child: title),
        const SizedBox(width: 16),
        search,
        const SizedBox(width: 10),
        Expanded(child: actions),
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

    return ChoiceChip(
      selected: selected,
      onSelected: onSelected,
      showCheckmark: false,
      side: BorderSide(color: selected ? accent : AppColors.borderColor),
      backgroundColor: Colors.white,
      selectedColor: accent.withValues(alpha: 0.11),
      labelPadding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              color: selected ? accent : Colors.black87,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              fontSize: 13,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? accent : AppColors.lightSurface,
              shape: BoxShape.circle,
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
        if (constraints.maxWidth < 520) {
          final itemWidth = (constraints.maxWidth - 10) / 2;
          return Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.borderColor),
            ),
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _summaryCompactItem(
                  context.tr('occupied'),
                  '$occupied',
                  AppColors.successColor,
                  itemWidth,
                ),
                _summaryCompactItem(
                  context.tr('vacant'),
                  '$vacant',
                  AppColors.primary,
                  itemWidth,
                ),
                _summaryCompactItem(
                  context.tr('monthlyRent'),
                  monthly.toStringAsFixed(0),
                  const Color(0xff7c5e10),
                  constraints.maxWidth,
                ),
              ],
            ),
          );
        }

        return Container(
          height: 58,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.borderColor),
          ),
          child: Row(
            children: [
              _summaryItem(
                context.tr('occupied'),
                '$occupied',
                AppColors.successColor,
              ),
              _summaryDivider(),
              _summaryItem(context.tr('vacant'), '$vacant', AppColors.primary),
              _summaryDivider(),
              _summaryItem(
                context.tr('monthlyRent'),
                monthly.toStringAsFixed(0),
                const Color(0xff7c5e10),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _summaryCompactItem(
    String label,
    String value,
    Color color,
    double width,
  ) {
    return SizedBox(
      width: width,
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
            child: Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: Colors.black54),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryItem(String label, String value, Color color) {
    return Expanded(
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
            child: Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: Colors.black54),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryDivider() => Container(
    width: 1,
    height: 34,
    margin: const EdgeInsets.only(right: 16),
    color: AppColors.borderColor,
  );

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }
}
