import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../models/room.dart';
import '../services/local_file_service.dart';
import '../utils/constants.dart';
import '../utils/date_helpers.dart';
import '../localization/app_localizations.dart';
import 'document_viewer_dialog.dart';
import 'right_side_sheet.dart';

/// Right-side slide form for assigning or editing tenant details and rental agreement duration.
class TenantDialog extends StatefulWidget {
  final Room room;

  const TenantDialog({super.key, required this.room});

  static Future<Map<String, Object?>?> show(
    BuildContext context, {
    required Room room,
    bool replaceCurrent = false,
  }) {
    return showRightSideSheet<Map<String, Object?>>(
      context: context,
      width: 580,
      replaceCurrent: replaceCurrent,
      builder: (_) => TenantDialog(room: room),
    );
  }

  @override
  State<TenantDialog> createState() => _TenantDialogState();
}

class _TenantDialogState extends State<TenantDialog> {
  late final TextEditingController name = TextEditingController(
    text: widget.room.tenantName ?? '',
  );
  late final TextEditingController phone = TextEditingController(
    text: widget.room.tenantPhone ?? '',
  );
  late final TextEditingController email = TextEditingController(
    text: widget.room.tenantEmail ?? '',
  );
  late final TextEditingController idno = TextEditingController(
    text: widget.room.tenantIdNumber ?? '',
  );
  late final TextEditingController start = TextEditingController(
    text: widget.room.tenantStartDate?.isNotEmpty == true
        ? widget.room.tenantStartDate!
        : DateHelpers.formatDate(DateHelpers.today()),
  );
  late final TextEditingController end = TextEditingController();
  late final TextEditingController nextPay = TextEditingController();
  late final TextEditingController customDuration = TextEditingController();
  late final TextEditingController notes = TextEditingController(
    text: widget.room.notes ?? '',
  );
  late final TextEditingController rent = TextEditingController(
    text: widget.room.rent > 0 ? widget.room.rent.toStringAsFixed(0) : '',
  );

  late int _durationMonths;
  bool _isCustomDuration = false;
  String? agreement, identity, error;

  bool get occupied => widget.room.isOccupied;

  @override
  void initState() {
    super.initState();
    agreement = widget.room.agreementPath;
    identity = widget.room.identityPath;
    _durationMonths = widget.room.durationMonths ?? 3;
    _isCustomDuration = ![3, 6, 12].contains(_durationMonths);
    if (_isCustomDuration) {
      customDuration.text = '$_durationMonths';
    }

    if (widget.room.tenantEndDate?.isNotEmpty == true) {
      end.text = widget.room.tenantEndDate!;
    } else {
      _recalculateEndDate();
    }

    if (widget.room.nextPaymentDate?.isNotEmpty == true) {
      nextPay.text = widget.room.nextPaymentDate!;
    } else {
      final s = DateHelpers.parseDate(start.text) ?? DateHelpers.today();
      nextPay.text = DateHelpers.formatDate(DateHelpers.addMonths(s, 1));
    }
  }

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    email.dispose();
    idno.dispose();
    start.dispose();
    end.dispose();
    nextPay.dispose();
    customDuration.dispose();
    notes.dispose();
    rent.dispose();
    super.dispose();
  }

  void _recalculateEndDate() {
    final s = DateHelpers.parseDate(start.text);
    if (s == null || _durationMonths <= 0) return;
    end.text = DateHelpers.formatDate(
      DateHelpers.addMonths(s, _durationMonths),
    );
  }

  Future<void> _pickDate(
    TextEditingController controller, {
    VoidCallback? onSelected,
  }) async {
    final initial =
        DateHelpers.parseDate(controller.text) ?? DateHelpers.today();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2015),
      lastDate: DateTime(2040),
    );
    if (picked != null) {
      setState(() {
        controller.text = DateHelpers.formatDate(picked);
        onSelected?.call();
      });
    }
  }

  Future<String?> _pickFile(String prefix) async {
    try {
      final path = await LocalFileService.pickAndStoreFile(prefix: prefix);
      if (path != null && mounted) {
        setState(() => error = null);
      }
      return path;
    } catch (e) {
      if (mounted) {
        setState(() => error = 'Could not upload file: $e');
      }
      return null;
    }
  }

  void _selectDuration(int months, {bool custom = false}) {
    setState(() {
      _isCustomDuration = custom;
      _durationMonths = months;
      _recalculateEndDate();
    });
  }

  void _save() {
    if (name.text.trim().isEmpty) {
      setState(() => error = 'Enter the customer name to save a tenant.');
      return;
    }
    if (DateHelpers.parseDate(start.text) == null ||
        DateHelpers.parseDate(end.text) == null) {
      setState(() => error = 'Enter valid start and end dates (YYYY-MM-DD).');
      return;
    }
    Navigator.pop(context, {
      'name': name.text.trim(),
      'phone': phone.text.trim(),
      'email': email.text.trim(),
      'id_number': idno.text.trim(),
      'start_date': start.text.trim(),
      'end_date': end.text.trim(),
      'duration_months': _durationMonths,
      'next_payment_date': nextPay.text.trim(),
      'last_paid_date': widget.room.lastPaidDate ?? start.text.trim(),
      'notes': notes.text.trim(),
      'agreement_path': agreement,
      'identity_path': identity,
      'rent': double.tryParse(rent.text) ?? widget.room.rent,
    });
  }

  @override
  Widget build(BuildContext context) {
    return RightSideSheetLayout(
      title: occupied
          ? '${context.tr('editTenant')} · ${context.tr('room')} ${widget.room.code}'
          : '${context.tr('assignTenant')} · ${context.tr('room')} ${widget.room.code}',
      subtitle: 'Configure tenant contact details, 3/6/12-month agreement term, and documents.',
      icon: Icons.person_outline_rounded,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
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
                    context.tr('tenantDetails'),
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _input(
                          rent,
                          context.tr('monthlyRent'),
                          number: true,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: _input(name, context.tr('tenantName'))),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(child: _input(phone, 'Phone number')),
                      const SizedBox(width: 12),
                      Expanded(child: _input(email, 'Email')),
                    ],
                  ),
                  _input(idno, 'ID / passport number'),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Rental Agreement Duration & Payment Due',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final m in const [3, 6, 12])
                        ChoiceChip(
                          label: Text('$m Months'),
                          selected: !_isCustomDuration && _durationMonths == m,
                          onSelected: (_) => _selectDuration(m),
                        ),
                      ChoiceChip(
                        label: const Text('Custom'),
                        selected: _isCustomDuration,
                        onSelected: (_) => _selectDuration(
                          int.tryParse(customDuration.text) ?? _durationMonths,
                          custom: true,
                        ),
                      ),
                      if (_isCustomDuration)
                        SizedBox(
                          width: 120,
                          child: TextField(
                            controller: customDuration,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Months',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            onChanged: (val) {
                              final parsed = int.tryParse(val);
                              if (parsed != null && parsed > 0) {
                                setState(() {
                                  _durationMonths = parsed;
                                  _recalculateEndDate();
                                });
                              }
                            },
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _dateInput(
                          start,
                          'Lease start (YYYY-MM-DD)',
                          onPick: () => _pickDate(
                            start,
                            onSelected: () {
                              _recalculateEndDate();
                              if (!occupied) {
                                final s = DateHelpers.parseDate(start.text);
                                if (s != null) {
                                  nextPay.text = DateHelpers.formatDate(
                                    DateHelpers.addMonths(s, 1),
                                  );
                                }
                              }
                            },
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _dateInput(
                          end,
                          'Lease end (YYYY-MM-DD)',
                          onPick: () => _pickDate(end),
                        ),
                      ),
                    ],
                  ),
                  _dateInput(
                    nextPay,
                    'Next rent payment due (YYYY-MM-DD)',
                    onPick: () => _pickDate(nextPay),
                  ),
                  _input(notes, 'Notes', maxLines: 2),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Documents & IDs',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  _attachmentPicker(
                    label: 'Rental Agreement',
                    path: agreement,
                    icon: Icons.upload_file,
                    onPick: () async {
                      final path = await _pickFile('agreement');
                      if (path != null) setState(() => agreement = path);
                    },
                    onClear: () => setState(() => agreement = null),
                    onView: agreement == null || agreement!.isEmpty
                        ? null
                        : () => DocumentViewerDialog.show(
                            context,
                            title: 'Rental Agreement · ${widget.room.code}',
                            filePath: agreement!,
                          ),
                  ),
                  const SizedBox(height: 12),
                  _attachmentPicker(
                    label: 'Customer ID',
                    path: identity,
                    icon: Icons.badge_outlined,
                    onPick: () async {
                      final path = await _pickFile('id');
                      if (path != null) setState(() => identity = path);
                    },
                    onClear: () => setState(() => identity = null),
                    onView: identity == null || identity!.isEmpty
                        ? null
                        : () => DocumentViewerDialog.show(
                            context,
                            title: 'Customer ID · ${widget.room.code}',
                            filePath: identity!,
                          ),
                  ),
                ],
              ),
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  error!,
                  style: const TextStyle(color: AppColors.errorColor),
                ),
              ),
          ],
        ),
      ),
      footer: Row(
        children: [
          if (occupied)
            TextButton.icon(
              onPressed: () => Navigator.pop(context, {
                'remove': true,
                'rent': double.tryParse(rent.text) ?? widget.room.rent,
              }),
              icon: const Icon(
                Icons.person_remove_outlined,
                color: AppColors.errorColor,
                size: 18,
              ),
              label: const Text(
                'Clear tenant',
                style: TextStyle(color: AppColors.errorColor),
              ),
            ),
          const Spacer(),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          const SizedBox(width: 10),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check_rounded, size: 18),
            label: const Text('Save details'),
          ),
        ],
      ),
    );
  }

  Widget _attachmentPicker({
    required String label,
    required String? path,
    required IconData icon,
    required VoidCallback onPick,
    required VoidCallback onClear,
    VoidCallback? onView,
  }) {
    final hasFile = path != null && path.isNotEmpty;
    final exists = hasFile && File(path).existsSync();
    final isImg = exists && LocalFileService.isImagePath(path);
    final isPdf = exists && LocalFileService.isPdfPath(path);

    if (!hasFile) {
      return OutlinedButton.icon(
        onPressed: onPick,
        icon: Icon(icon, size: 18),
        label: Text('Attach $label'),
      );
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.lightSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.borderColor),
      ),
      child: Row(
        children: [
          if (isImg)
            GestureDetector(
              onTap: onView,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.file(
                  File(path),
                  width: 56,
                  height: 56,
                  fit: BoxFit.cover,
                ),
              ),
            )
          else
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.borderColor),
              ),
              child: Icon(
                isPdf ? Icons.picture_as_pdf_rounded : icon,
                color: isPdf ? const Color(0xffb91c1c) : AppColors.primary,
                size: 28,
              ),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
                Text(
                  p.basename(path),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Colors.black87),
                ),
                Text(
                  exists
                      ? LocalFileService.formatFileSize(path)
                      : 'File missing locally',
                  style: TextStyle(
                    fontSize: 11,
                    color: exists ? Colors.black54 : AppColors.errorColor,
                  ),
                ),
              ],
            ),
          ),
          if (onView != null && exists)
            IconButton(
              tooltip: 'View $label',
              onPressed: onView,
              icon: const Icon(Icons.visibility_outlined, size: 20),
            ),
          IconButton(
            tooltip: 'Replace $label',
            onPressed: onPick,
            icon: const Icon(Icons.upload_file_outlined, size: 20),
          ),
          IconButton(
            tooltip: 'Remove $label',
            onPressed: onClear,
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _dateInput(
    TextEditingController c,
    String label, {
    required VoidCallback onPick,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextField(
      controller: c,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
        suffixIcon: IconButton(
          tooltip: 'Pick date',
          icon: const Icon(Icons.calendar_today_rounded, size: 18),
          onPressed: onPick,
        ),
      ),
    ),
  );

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
