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
  final bool newAgreement;

  const TenantDialog({
    super.key,
    required this.room,
    this.newAgreement = false,
  });

  static Future<Map<String, Object?>?> show(
    BuildContext context, {
    required Room room,
    bool replaceCurrent = false,
    bool newAgreement = false,
  }) {
    return showRightSideSheet<Map<String, Object?>>(
      context: context,
      width: 580,
      replaceCurrent: replaceCurrent,
      builder: (_) => TenantDialog(room: room, newAgreement: newAgreement),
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
  late final TextEditingController alternatePhone = TextEditingController(
    text: widget.room.tenantAlternatePhone ?? '',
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

  bool get occupied => widget.room.isOccupied && !widget.newAgreement;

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
    alternatePhone.dispose();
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
    } catch (_) {
      if (mounted) {
        setState(() => error = context.tr('customerFileUploadError'));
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
      setState(() => error = context.tr('customerNameRequired'));
      return;
    }
    final starts = DateHelpers.parseDate(start.text);
    final ends = DateHelpers.parseDate(end.text);
    if (starts == null || ends == null || !ends.isAfter(starts)) {
      setState(() => error = context.tr('invalidLeaseDates'));
      return;
    }
    final monthlyRent = rent.text.trim().isEmpty
        ? widget.room.rent
        : double.tryParse(rent.text.trim());
    if (monthlyRent == null || !monthlyRent.isFinite || monthlyRent < 0) {
      setState(() => error = context.tr('invalidLeaseRent'));
      return;
    }
    Navigator.pop(context, {
      'name': name.text.trim(),
      'phone': phone.text.trim(),
      'alternate_phone': alternatePhone.text.trim(),
      'email': email.text.trim(),
      'id_number': idno.text.trim(),
      'start_date': start.text.trim(),
      'end_date': end.text.trim(),
      'duration_months': _durationMonths,
      'next_payment_date': nextPay.text.trim(),
      'last_paid_date': widget.room.lastPaidDate,
      'notes': notes.text.trim(),
      'agreement_path': agreement,
      'identity_path': identity,
      'rent': monthlyRent,
    });
  }

  Future<void> _confirmEndAgreement() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('endCustomerAgreement')),
        content: Text(context.tr('endCustomerAgreementDescription')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.tr('endCustomerAgreement')),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      Navigator.pop(context, {'remove': true, 'rent': widget.room.rent});
    }
  }

  @override
  Widget build(BuildContext context) {
    return RightSideSheetLayout(
      title: occupied
          ? '${context.tr('editTenant')} · ${context.tr('room')} ${widget.room.code}'
          : '${context.tr('assignTenant')} · ${context.tr('room')} ${widget.room.code}',
      subtitle: context.tr('customerAgreementFormDescription'),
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
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _fieldPair(
                    _input(rent, context.tr('monthlyRent'), number: true),
                    _input(name, context.tr('tenantName')),
                  ),
                  _fieldPair(
                    _input(phone, context.tr('phone'), phoneNumber: true),
                    _input(
                      alternatePhone,
                      context.tr('alternatePhoneOptional'),
                      phoneNumber: true,
                    ),
                  ),
                  _fieldPair(
                    _input(email, context.tr('customerEmail')),
                    _input(idno, context.tr('customerIdNumber')),
                  ),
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
                  Text(
                    context.tr('leaseDurationAndPayment'),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final m in const [3, 6, 12])
                        ChoiceChip(
                          label: Text(
                            context
                                .tr('leaseMonths')
                                .replaceAll('{count}', '$m'),
                          ),
                          selected: !_isCustomDuration && _durationMonths == m,
                          onSelected: (_) => _selectDuration(m),
                        ),
                      ChoiceChip(
                        label: Text(context.tr('leaseCustomDuration')),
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
                            decoration: InputDecoration(
                              labelText: context.tr('leaseDurationMonths'),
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
                  _fieldPair(
                    _dateInput(
                      start,
                      context.tr('leaseStartDate'),
                      onPick: () => _pickDate(
                        start,
                        onSelected: () {
                          _recalculateEndDate();
                          if (!occupied) {
                            final date = DateHelpers.parseDate(start.text);
                            if (date != null) {
                              nextPay.text = DateHelpers.formatDate(
                                DateHelpers.addMonths(date, 1),
                              );
                            }
                          }
                        },
                      ),
                    ),
                    _dateInput(
                      end,
                      context.tr('leaseEndDate'),
                      onPick: () => _pickDate(end),
                    ),
                  ),
                  _dateInput(
                    nextPay,
                    context.tr('leaseNextPaymentDate'),
                    onPick: () => _pickDate(nextPay),
                  ),
                  _input(notes, context.tr('leaseNotes'), maxLines: 2),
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
                  Text(
                    context.tr('leaseDocuments'),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _attachmentPicker(
                    label: context.tr('leaseAgreementDocument'),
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
                            title:
                                '${context.tr('leaseAgreementDocument')} · ${widget.room.code}',
                            filePath: agreement!,
                          ),
                  ),
                  const SizedBox(height: 12),
                  _attachmentPicker(
                    label: context.tr('leaseCustomerIdDocument'),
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
                            title:
                                '${context.tr('leaseCustomerIdDocument')} · ${widget.room.code}',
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
      footer: OverflowBar(
        alignment: MainAxisAlignment.end,
        overflowAlignment: OverflowBarAlignment.end,
        spacing: 8,
        overflowSpacing: 4,
        children: [
          if (occupied)
            TextButton.icon(
              onPressed: _confirmEndAgreement,
              icon: const Icon(
                Icons.person_remove_outlined,
                color: AppColors.errorColor,
                size: 18,
              ),
              label: Text(
                context.tr('endCustomerAgreement'),
                style: const TextStyle(color: AppColors.errorColor),
              ),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('cancel')),
          ),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check_rounded, size: 18),
            label: Text(context.tr('saveCustomerDetails')),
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
        label: Text(
          context.tr('customerAttachDocument').replaceAll('{document}', label),
        ),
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
                      : context.tr('customerFileMissing'),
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
              tooltip: context
                  .tr('customerViewDocument')
                  .replaceAll('{document}', label),
              onPressed: onView,
              icon: const Icon(Icons.visibility_outlined, size: 20),
            ),
          IconButton(
            tooltip: context
                .tr('customerReplaceDocument')
                .replaceAll('{document}', label),
            onPressed: onPick,
            icon: const Icon(Icons.upload_file_outlined, size: 20),
          ),
          IconButton(
            tooltip: context
                .tr('customerRemoveDocument')
                .replaceAll('{document}', label),
            onPressed: onClear,
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _fieldPair(Widget first, Widget second) => LayoutBuilder(
    builder: (context, constraints) => constraints.maxWidth < 350
        ? Column(children: [first, second])
        : Row(
            children: [
              Expanded(child: first),
              const SizedBox(width: 12),
              Expanded(child: second),
            ],
          ),
  );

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
          tooltip: context.tr('customerPickDate'),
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
    bool phoneNumber = false,
    int maxLines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextField(
      controller: c,
      maxLines: maxLines,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : (phoneNumber ? TextInputType.phone : TextInputType.text),
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
    ),
  );
}
