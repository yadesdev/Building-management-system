import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../models/room.dart';
import '../services/local_file_service.dart';
import '../localization/app_localizations.dart';
import '../utils/constants.dart';
import 'document_viewer_dialog.dart';
import 'right_side_sheet.dart';

/// Right-side slide form for adding or editing a rental space/room.
class RoomDialog extends StatefulWidget {
  final Room? existingRoom;

  const RoomDialog({super.key, this.existingRoom});

  static Future<Map<String, Object?>?> show(
    BuildContext context, {
    Room? existingRoom,
    bool replaceCurrent = false,
  }) {
    return showRightSideSheet<Map<String, Object?>>(
      context: context,
      width: 540,
      replaceCurrent: replaceCurrent,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
          ),
          child: RoomDialog(existingRoom: existingRoom),
        ),
      ),
    );
  }

  @override
  State<RoomDialog> createState() => _RoomDialogState();
}

class _RoomDialogState extends State<RoomDialog> {
  late final TextEditingController code = TextEditingController(
    text: widget.existingRoom?.code ?? '',
  );
  late final TextEditingController block = TextEditingController(
    text: widget.existingRoom?.block ?? 'Block A',
  );
  late final TextEditingController floor = TextEditingController(
    text: widget.existingRoom?.floor ?? 'Floor 1',
  );
  late final TextEditingController area = TextEditingController(
    text: widget.existingRoom != null
        ? widget.existingRoom!.area.toStringAsFixed(0)
        : '',
  );
  late final TextEditingController rent = TextEditingController(
    text: widget.existingRoom != null
        ? widget.existingRoom!.rent.toStringAsFixed(0)
        : '',
  );
  late final TextEditingController roomNotes = TextEditingController(
    text: widget.existingRoom?.roomNotes ?? '',
  );

  String? imagePath;
  String? photoError;
  bool showValidation = false;
  late bool vatRegistered;
  late TextEditingController vatRate;

  @override
  void initState() {
    super.initState();
    imagePath = widget.existingRoom?.imagePath;
    vatRegistered = widget.existingRoom?.vatRegistered ?? false;
    vatRate = TextEditingController(
      text: (widget.existingRoom?.vatRate ?? 15).toStringAsFixed(0),
    );
  }

  @override
  void dispose() {
    code.dispose();
    block.dispose();
    floor.dispose();
    area.dispose();
    rent.dispose();
    roomNotes.dispose();
    vatRate.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    try {
      final dest = await LocalFileService.pickAndStoreFile(
        type: FileType.image,
        prefix: 'room',
      );
      if (dest != null && mounted) {
        setState(() {
          imagePath = dest;
          photoError = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => photoError = 'Could not attach photo: $e');
      }
    }
  }

  void _submit() {
    final parsedArea = double.tryParse(area.text.trim());
    final parsedRent = double.tryParse(rent.text.trim());
    if (code.text.trim().isEmpty ||
        parsedArea == null ||
        !parsedArea.isFinite ||
        parsedArea <= 0 ||
        parsedRent == null ||
        !parsedRent.isFinite ||
        parsedRent < 0) {
      setState(() => showValidation = true);
      return;
    }
    Navigator.pop(context, {
      'code': code.text.trim(),
      'block': block.text.trim().isEmpty ? 'Block A' : block.text.trim(),
      'floor': floor.text.trim().isEmpty ? 'Floor 1' : floor.text.trim(),
      'area': parsedArea,
      'rent': parsedRent,
      'status': widget.existingRoom?.status ?? 'Vacant',
      'image_path': imagePath,
      'room_notes': roomNotes.text.trim(),
      'vat_registered': vatRegistered,
      'vat_rate': double.tryParse(vatRate.text.trim()) ?? 15,
    });
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existingRoom != null;
    final hasAttachment = imagePath?.isNotEmpty ?? false;
    final hasImage = LocalFileService.isImagePath(imagePath);

    return RightSideSheetLayout(
      title: isEdit
          ? '${context.tr('editRoomTitle')} ${widget.existingRoom!.code}'
          : context.tr('addRoomTitle'),
      subtitle: isEdit
          ? context.tr('updateOfficeDescription')
          : context.tr('createOfficeDescription'),
      icon: Icons.meeting_room_rounded,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 420;
          return SingleChildScrollView(
            padding: EdgeInsets.all(compact ? 12 : 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _section(
                  title: context.tr('office'),
                  icon: Icons.apartment_outlined,
                  children: [
                    _input(code, context.tr('roomNumber'), required: true),
                    const SizedBox(height: 12),
                    if (compact) ...[
                      _input(block, context.tr('block')),
                      const SizedBox(height: 12),
                      _input(floor, context.tr('floor')),
                    ] else
                      Row(
                        children: [
                          Expanded(child: _input(block, context.tr('block'))),
                          const SizedBox(width: 12),
                          Expanded(child: _input(floor, context.tr('floor'))),
                        ],
                      ),
                    const SizedBox(height: 12),
                    _input(
                      area,
                      context.tr('area'),
                      number: true,
                      required: true,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _section(
                  title: context.tr('payment'),
                  icon: Icons.payments_outlined,
                  children: [
                    _input(
                      rent,
                      context.tr('monthlyRent'),
                      number: true,
                      required: true,
                    ),
                    const SizedBox(height: 8),
                    Material(
                      type: MaterialType.transparency,
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('VAT registered'),
                        subtitle: const Text(
                          'Include VAT in the rent calculation',
                        ),
                        value: vatRegistered,
                        onChanged: (value) =>
                            setState(() => vatRegistered = value),
                      ),
                    ),
                    if (vatRegistered) ...[
                      const SizedBox(height: 8),
                      _input(vatRate, 'VAT rate (%)', number: true),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                _section(
                  title: context.tr('roomPhoto'),
                  icon: Icons.photo_outlined,
                  children: [
                    if (hasImage) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.file(
                          File(imagePath!),
                          height: 150,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox(
                            height: 96,
                            child: Center(
                              child: Icon(Icons.broken_image_outlined),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _pickImage,
                            icon: const Icon(
                              Icons.add_photo_alternate_outlined,
                              size: 18,
                            ),
                            label: Text(
                              hasAttachment
                                  ? p.basename(imagePath!)
                                  : context.tr('attachPhoto'),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        if (hasAttachment) ...[
                          IconButton(
                            tooltip: context.tr('previewPhoto'),
                            onPressed: () => DocumentViewerDialog.show(
                              context,
                              title: context.tr('roomPhoto'),
                              filePath: imagePath!,
                            ),
                            icon: const Icon(Icons.visibility_outlined),
                          ),
                          IconButton(
                            tooltip: context.tr('removePhoto'),
                            onPressed: () => setState(() {
                              imagePath = null;
                              photoError = null;
                            }),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ],
                    ),
                    if (photoError != null)
                      Text(
                        photoError!,
                        style: const TextStyle(color: AppColors.errorColor),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                _input(roomNotes, context.tr('roomNotes'), maxLines: 3),
              ],
            ),
          );
        },
      ),
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showValidation)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  context.tr('validOfficeRequired'),
                  style: const TextStyle(color: Color(0xffb91c1c)),
                ),
              ),
            ),
          OverflowBar(
            alignment: MainAxisAlignment.end,
            overflowAlignment: OverflowBarAlignment.end,
            spacing: 8,
            overflowSpacing: 4,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(context.tr('cancel')),
              ),
              FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.check_rounded, size: 18),
                label: Text(
                  isEdit ? context.tr('updateRoom') : context.tr('saveSpace'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _section({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.borderColor),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xffe8f4ef),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Padding(
                padding: const EdgeInsets.all(7),
                child: Icon(icon, size: 17, color: AppColors.primary),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: AppColors.textDark,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ...children,
      ],
    ),
  );

  Widget _input(
    TextEditingController controller,
    String label, {
    bool number = false,
    bool required = false,
    int maxLines = 1,
  }) => TextField(
    controller: controller,
    maxLines: maxLines,
    textInputAction: maxLines == 1
        ? TextInputAction.next
        : TextInputAction.newline,
    keyboardType: number
        ? const TextInputType.numberWithOptions(decimal: true)
        : maxLines == 1
        ? TextInputType.text
        : TextInputType.multiline,
    decoration: InputDecoration(
      labelText: required ? '$label *' : label,
      alignLabelWithHint: maxLines > 1,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Color(0xffcddbd5)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
      isDense: true,
    ),
  );
}
