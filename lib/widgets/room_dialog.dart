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
      width: 500,
      replaceCurrent: replaceCurrent,
      builder: (_) => RoomDialog(existingRoom: existingRoom),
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
  String? error;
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
          error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = 'Could not attach photo: $e');
      }
    }
  }

  void _submit() {
    final parsedArea = double.tryParse(area.text.trim());
    final parsedRent = double.tryParse(rent.text.trim());
    if (code.text.trim().isEmpty ||
        parsedArea == null ||
        parsedArea <= 0 ||
        parsedRent == null ||
        parsedRent < 0) {
      setState(() => error = context.tr('validOfficeRequired'));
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
    final hasImage = LocalFileService.isImagePath(imagePath);

    return RightSideSheetLayout(
      title: isEdit
          ? '${context.tr('editRoomTitle')} ${widget.existingRoom!.code}'
          : context.tr('addRoomTitle'),
      subtitle: isEdit
          ? context.tr('updateOfficeDescription')
          : context.tr('createOfficeDescription'),
      icon: Icons.meeting_room_rounded,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _input(code, context.tr('roomNumber')),
              Row(
                children: [
                  Expanded(child: _input(block, context.tr('block'))),
                  const SizedBox(width: 12),
                  Expanded(child: _input(floor, context.tr('floor'))),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: _input(area, context.tr('area'), number: true),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _input(
                      rent,
                      context.tr('monthlyRent'),
                      number: true,
                    ),
                  ),
                ],
              ),
              _input(roomNotes, context.tr('roomNotes'), maxLines: 2),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('VAT registered'),
                subtitle: const Text('Include VAT in the rent calculation'),
                value: vatRegistered,
                onChanged: (value) => setState(() => vatRegistered = value),
              ),
              if (vatRegistered) _input(vatRate, 'VAT rate (%)', number: true),
              const SizedBox(height: 6),
              Text(
                context.tr('roomPhoto'),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.black54,
                ),
              ),
              const SizedBox(height: 8),
              if (hasImage) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.file(
                    File(imagePath!),
                    height: 150,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox(
                      height: 150,
                      child: Center(child: Icon(Icons.broken_image_outlined)),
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
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: Text(
                        imagePath == null || imagePath!.isEmpty
                            ? context.tr('attachPhoto')
                            : p.basename(imagePath!),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  if (imagePath != null && imagePath!.isNotEmpty) ...[
                    const SizedBox(width: 8),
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
                      onPressed: () => setState(() => imagePath = null),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ],
              ),
              if (error != null) ...[
                const SizedBox(height: 14),
                Text(
                  error!,
                  style: const TextStyle(color: AppColors.errorColor),
                ),
              ],
            ],
          ),
        ),
      ),
      footer: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('cancel')),
          ),
          const SizedBox(width: 10),
          FilledButton.icon(
            onPressed: _submit,
            icon: const Icon(Icons.check_rounded, size: 18),
            label: Text(
              isEdit ? context.tr('updateRoom') : context.tr('saveSpace'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _input(
    TextEditingController c,
    String label, {
    bool number = false,
    int maxLines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextField(
      controller: c,
      maxLines: maxLines,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
    ),
  );
}
