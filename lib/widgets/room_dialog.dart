import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    text: widget.existingRoom?.areaValue?.toString() ?? '',
  );
  late final TextEditingController rent = TextEditingController(
    text: widget.existingRoom?.rentValue?.toString() ?? '',
  );
  late final TextEditingController roomNotes = TextEditingController(
    text: widget.existingRoom?.roomNotes ?? '',
  );

  String? imagePath;
  String? photoError;
  final _formKey = GlobalKey<FormState>();
  static final _decimalPattern = RegExp(r'^\d*(?:\.\d*)?$');
  static final _decimalInput = TextInputFormatter.withFunction(
    (previous, next) => _decimalPattern.hasMatch(next.text) ? next : previous,
  );
  late bool vatRegistered;
  late TextEditingController vatRate;

  @override
  void initState() {
    super.initState();
    imagePath = widget.existingRoom?.imagePath;
    vatRegistered = widget.existingRoom?.vatRegistered ?? false;
    vatRate = TextEditingController(
      text: widget.existingRoom?.vatRate.toString() ?? '15',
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
    } catch (_) {
      if (mounted) {
        setState(() => photoError = context.tr('photoUploadError'));
      }
    }
  }

  void _submit() {
    final invalidFields = _formKey.currentState!.validateGranularly();
    if (invalidFields.isNotEmpty) {
      final firstInvalid = invalidFields.first;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (firstInvalid.mounted) {
          Scrollable.ensureVisible(
            firstInvalid.context,
            alignment: 0.2,
            duration: const Duration(milliseconds: 180),
          );
        }
      });
      return;
    }
    final isNew = widget.existingRoom == null;
    final blockName = block.text.trim();
    final floorName = floor.text.trim();
    Navigator.pop(context, {
      'code': code.text.trim(),
      'block': isNew && blockName.isEmpty ? 'Block A' : blockName,
      'floor': isNew && floorName.isEmpty ? 'Floor 1' : floorName,
      'area': double.tryParse(area.text.trim()),
      'rent': double.tryParse(rent.text.trim()),
      'status': widget.existingRoom?.status ?? 'Vacant',
      'image_path': imagePath,
      'room_notes': roomNotes.text.trim(),
      'vat_registered': vatRegistered,
      'vat_rate': vatRegistered
          ? double.parse(vatRate.text.trim())
          : widget.existingRoom?.vatRate ?? 15.0,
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
            padding: EdgeInsets.fromLTRB(
              compact ? 12 : 20,
              16,
              compact ? 12 : 20,
              20,
            ),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14,
                children: [
                  _section(
                    title: context.tr('officeDetails'),
                    icon: Icons.apartment_outlined,
                    children: [
                      _input(
                        code,
                        context.tr('roomNumber'),
                        required: true,
                        icon: Icons.meeting_room_outlined,
                        validator: (value) => value?.trim().isNotEmpty == true
                            ? null
                            : context.tr('officeNameRequired'),
                      ),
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
                        required: !isEdit,
                        validator: (value) => _validateNumber(
                          value,
                          'officeAreaInvalid',
                          positive: true,
                          allowBlank: isEdit,
                        ),
                      ),
                    ],
                  ),
                  _section(
                    title: context.tr('payment'),
                    icon: Icons.payments_outlined,
                    children: [
                      _input(
                        rent,
                        context.tr('monthlyRent'),
                        number: true,
                        required: !isEdit,
                        icon: Icons.payments_outlined,
                        validator: (value) => _validateNumber(
                          value,
                          'officeRentInvalid',
                          allowBlank: isEdit,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Material(
                        color: AppColors.lightSurface,
                        borderRadius: BorderRadius.circular(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SwitchListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 2,
                              ),
                              title: Text(context.tr('vatRegistered')),
                              subtitle: Text(context.tr('includeVatInRent')),
                              value: vatRegistered,
                              onChanged: (value) =>
                                  setState(() => vatRegistered = value),
                            ),
                            if (vatRegistered)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  0,
                                  12,
                                  12,
                                ),
                                child: _input(
                                  vatRate,
                                  context.tr('vatRate'),
                                  number: true,
                                  required: true,
                                  validator: (value) => _validateNumber(
                                    value,
                                    'officeVatInvalid',
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  _section(
                    title: context.tr('roomPhoto'),
                    icon: Icons.photo_outlined,
                    children: [
                      if (hasImage) ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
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
                      if (hasAttachment)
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
                                  p.basename(imagePath!),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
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
                        )
                      else
                        OutlinedButton.icon(
                          onPressed: _pickImage,
                          style: OutlinedButton.styleFrom(
                            backgroundColor: AppColors.lightSurface,
                            foregroundColor: AppColors.primary,
                            minimumSize: const Size.fromHeight(68),
                            side: const BorderSide(color: Color(0xffcddbd5)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.add_photo_alternate_outlined),
                          label: Text(context.tr('attachPhoto')),
                        ),
                      if (photoError != null)
                        Text(
                          photoError!,
                          style: const TextStyle(color: AppColors.errorColor),
                        ),
                    ],
                  ),
                  _section(
                    title: context.tr('leaseNotes'),
                    icon: Icons.notes_rounded,
                    children: [
                      _input(roomNotes, context.tr('roomNotes'), maxLines: 3),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
      footer: OverflowBar(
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
    );
  }

  Widget _section({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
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
                borderRadius: BorderRadius.circular(10),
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
                  fontSize: 15,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        ...children,
      ],
    ),
  );

  String? _validateNumber(
    String? value,
    String errorKey, {
    bool positive = false,
    bool allowBlank = false,
  }) {
    final input = value?.trim() ?? '';
    if (allowBlank && input.isEmpty) return null;
    final number = double.tryParse(input);
    if (number == null ||
        !number.isFinite ||
        number < 0 ||
        (positive && number == 0)) {
      return context.tr(errorKey);
    }
    return null;
  }

  Widget _input(
    TextEditingController controller,
    String label, {
    bool number = false,
    bool required = false,
    int maxLines = 1,
    IconData? icon,
    FormFieldValidator<String>? validator,
  }) => TextFormField(
    controller: controller,
    validator: validator,
    autovalidateMode: AutovalidateMode.onUserInteraction,
    inputFormatters: number ? [_decimalInput] : null,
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
      errorMaxLines: 2,
      alignLabelWithHint: maxLines > 1,
      prefixIcon: icon == null ? null : Icon(icon, size: 18),
      prefixIconColor: AppColors.primary,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      filled: true,
      fillColor: const Color(0xfff9fbfa),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xffcddbd5)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
      isDense: true,
    ),
  );
}
