import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/room/room_bloc.dart';
import '../bloc/room/room_event.dart';
import '../models/room.dart';
import '../localization/app_localizations.dart';
import '../utils/constants.dart';
import '../services/building_profile_service.dart';

/// Settings screen for application configuration and local data management.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  List<DeletedOfficeBackup> _backups = const [];
  bool _loadingBackups = true;

  final _name = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _taxId = TextEditingController();
  final _manager = TextEditingController();
  final _vatRate = TextEditingController(text: '15');
  bool _vatRegistered = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final profile = await BuildingProfileService.load();
    final backups = await OfficeBackupService.listBackups();
    if (!mounted) return;
    setState(() {
      _backups = backups;
      _loadingBackups = false;
      _name.text = profile.name;
      _address.text = profile.address;
      _phone.text = profile.phone;
      _email.text = profile.email;
      _taxId.text = profile.taxId;
      _manager.text = profile.managerName;
      _vatRegistered = profile.vatRegistered;
      _vatRate.text = profile.vatRate.toStringAsFixed(0);
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _phone.dispose();
    _email.dispose();
    _taxId.dispose();
    _manager.dispose();
    _vatRate.dispose();
    super.dispose();
  }

  Future<void> _confirmClearRooms(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.tr('clearOffices')),
        content: Text(context.tr('clearOfficesDescription')),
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
    if (confirm == true && context.mounted) {
      context.read<RoomBloc>().add(const RoomClearAll());
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 960;
        final padding = constraints.maxWidth < 600 ? 12.0 : 24.0;
        final profile = _buildProfileSection(
          context,
          pairFields: constraints.maxWidth >= 560,
        );
        final language = _buildLanguageSection(context);
        final data = _buildDataSection(context);
        final backups = _buildBackupSection(context);
        final about = _buildAboutSection();

        return ListView(
          padding: EdgeInsets.all(padding),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1160),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      context.tr('settingsSubtitle'),
                      style: const TextStyle(color: Colors.black54),
                    ),
                    const SizedBox(height: 16),
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 3,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                profile,
                                const SizedBox(height: 12),
                                backups,
                              ],
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            flex: 2,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                language,
                                const SizedBox(height: 12),
                                data,
                                const SizedBox(height: 12),
                                about,
                              ],
                            ),
                          ),
                        ],
                      )
                    else ...[
                      language,
                      const SizedBox(height: 12),
                      profile,
                      const SizedBox(height: 12),
                      data,
                      const SizedBox(height: 12),
                      backups,
                      const SizedBox(height: 12),
                      about,
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildLanguageSection(BuildContext context) {
    final localization = context.l10n;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeading(
            localization.text('language'),
            Icons.language_rounded,
          ),
          const SizedBox(height: 5),
          Text(
            localization.text('languageSubtitle'),
            style: const TextStyle(fontSize: 13, color: Colors.black54),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<Locale>(
            initialValue: localization.locale,
            isExpanded: true,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              isDense: true,
              contentPadding: EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
            ),
            items: AppLocalizations.supportedLanguages
                .map(
                  (language) => DropdownMenuItem<Locale>(
                    value: language.locale,
                    child: Text(language.name),
                  ),
                )
                .toList(),
            onChanged: (locale) {
              if (locale != null) localization.onLocaleChanged(locale);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildDataSection(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionHeading(
                  context.tr('localData'),
                  Icons.storage_outlined,
                ),
                const SizedBox(height: 5),
                Text(
                  context.tr('localDataSubtitle'),
                  style: const TextStyle(fontSize: 13, color: Colors.black54),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          _settingsAction(
            icon: Icons.auto_awesome_outlined,
            title: context.tr('loadSamples'),
            description: context.tr('loadSamplesDescription'),
            actionLabel: context.tr('loadSample'),
            onTap: () {
              context.read<RoomBloc>().add(const RoomSeedSamples());
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(context.tr('sampleRoomsLoaded'))),
              );
            },
          ),
          const Divider(height: 1),
          _settingsAction(
            icon: Icons.delete_outline,
            title: context.tr('clearRooms'),
            description: context.tr('clearRoomsDescription'),
            actionLabel: context.tr('clearData'),
            destructive: true,
            onTap: () => _confirmClearRooms(context),
          ),
        ],
      ),
    );
  }

  Future<void> _saveProfile() async {
    final profile = BuildingProfile(
      name: _name.text.trim(),
      address: _address.text.trim(),
      phone: _phone.text.trim(),
      email: _email.text.trim(),
      taxId: _taxId.text.trim(),
      managerName: _manager.text.trim(),
      vatRegistered: _vatRegistered,
      vatRate: double.tryParse(_vatRate.text.trim()) ?? 15,
    );
    await BuildingProfileService.save(profile);
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.tr('profileSaved'))));
  }

  Widget _buildProfileSection(
    BuildContext context, {
    required bool pairFields,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeading(
            context.tr('buildingProfile'),
            Icons.business_rounded,
          ),
          const SizedBox(height: 5),
          Text(
            context.tr('profileReportUse'),
            style: TextStyle(fontSize: 13, color: Colors.black54),
          ),
          const SizedBox(height: 14),
          _profileField(
            _name,
            context.tr('buildingName'),
            Icons.apartment_rounded,
          ),
          _profileField(
            _address,
            context.tr('address'),
            Icons.location_on_outlined,
          ),
          _profilePair(
            pairFields,
            _profileField(_phone, context.tr('phone'), Icons.phone_outlined),
            _profileField(
              _email,
              context.tr('customerEmail'),
              Icons.email_outlined,
            ),
          ),
          _profilePair(
            pairFields,
            _profileField(
              _taxId,
              context.tr('taxRegistrationId'),
              Icons.badge_outlined,
            ),
            _profileField(
              _manager,
              context.tr('propertyManager'),
              Icons.person_outline,
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(context.tr('buildingVatRegistered')),
              value: _vatRegistered,
              onChanged: (value) => setState(() => _vatRegistered = value),
            ),
          ),
          if (_vatRegistered)
            _profileField(
              _vatRate,
              context.tr('vatRate'),
              Icons.percent_rounded,
            ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: _saveProfile,
              icon: const Icon(Icons.save_outlined, size: 18),
              label: Text(context.tr('saveProfile')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _profilePair(bool paired, Widget first, Widget second) {
    if (!paired) return Column(children: [first, second]);
    return Row(
      children: [
        Expanded(child: first),
        const SizedBox(width: 10),
        Expanded(child: second),
      ],
    );
  }

  Widget _sectionHeading(String title, IconData icon) => Row(
    children: [
      Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: const Color(0xffe8f4ef),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, color: AppColors.primary, size: 19),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          title,
          style: const TextStyle(
            color: AppColors.textDark,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ],
  );

  Widget _profileField(
    TextEditingController controller,
    String label,
    IconData icon,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: controller,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon, size: 19),
          isDense: true,
        ),
      ),
    );
  }

  Future<void> _restoreBackup(DeletedOfficeBackup backup) async {
    final roomMap = backup.room;
    final room = Room(
      code: roomMap['code'] as String,
      block: roomMap['block'] as String? ?? 'Block A',
      floor: roomMap['floor'] as String? ?? 'Floor 1',
      area: (roomMap['area'] as num?)?.toDouble() ?? 0,
      rent: (roomMap['rent'] as num?)?.toDouble() ?? 0,
      vatRegistered: roomMap['vat_registered'] as bool? ?? false,
      vatRate: (roomMap['vat_rate'] as num?)?.toDouble() ?? 15,
      status: roomMap['status'] as String? ?? 'Vacant',
      imagePath: roomMap['image_path'] as String?,
      roomNotes: roomMap['room_notes'] as String?,
      tenantName: roomMap['tenant_name'] as String?,
      tenantPhone: roomMap['tenant_phone'] as String?,
      tenantAlternatePhone: roomMap['tenant_alternate_phone'] as String?,
      tenantEmail: roomMap['tenant_email'] as String?,
      tenantIdNumber: roomMap['tenant_id_number'] as String?,
      tenantStartDate: roomMap['tenant_start_date'] as String?,
      tenantEndDate: roomMap['tenant_end_date'] as String?,
      durationMonths: roomMap['duration_months'] as int?,
      nextPaymentDate: roomMap['next_payment_date'] as String?,
      lastPaidDate: roomMap['last_paid_date'] as String?,
      agreementPath: roomMap['agreement_path'] as String?,
      identityPath: roomMap['identity_path'] as String?,
      otherDocumentPaths: Room.decodeDocumentPaths(
        roomMap['other_document_paths'],
      ),
      notes: roomMap['notes'] as String?,
    );

    context.read<RoomBloc>().add(RoomAdd(room: room));
    await OfficeBackupService.deleteBackup(backup.id);
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tr('officeRestored').replaceAll('{office}', room.code),
        ),
      ),
    );
  }

  Widget _buildBackupSection(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeading(
            context.tr('deletedOfficeBackup'),
            Icons.archive_outlined,
          ),
          const SizedBox(height: 5),
          Text(
            context.tr('deletedOfficeBackupDescription'),
            style: TextStyle(fontSize: 13, color: Colors.black54),
          ),
          const SizedBox(height: 14),
          if (_loadingBackups)
            const LinearProgressIndicator()
          else if (_backups.isEmpty)
            Text(
              context.tr('noOfficeBackups'),
              style: TextStyle(color: Colors.black54),
            )
          else
            Column(
              children: _backups.map((backup) {
                final room = backup.room;
                final deleted = backup.deletedAt.toLocal();
                final date =
                    '${deleted.year}-${deleted.month.toString().padLeft(2, '0')}-${deleted.day.toString().padLeft(2, '0')} ${deleted.hour.toString().padLeft(2, '0')}:${deleted.minute.toString().padLeft(2, '0')}';
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.lightSurface,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: AppColors.borderColor),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.apartment_rounded,
                        size: 18,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              room['code']?.toString() ?? 'Office',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              context
                                  .tr('deletedOn')
                                  .replaceAll('{date}', date),
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: context.tr('restoreOffice'),
                        onPressed: () => _restoreBackup(backup),
                        icon: const Icon(
                          Icons.restore_rounded,
                          color: AppColors.primary,
                        ),
                      ),
                      IconButton(
                        tooltip: context.tr('removeOfficeBackup'),
                        onPressed: () async {
                          await OfficeBackupService.deleteBackup(backup.id);
                          await _load();
                        },
                        icon: const Icon(
                          Icons.delete_outline,
                          color: AppColors.errorColor,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildAboutSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.apartment_rounded, color: AppColors.primary),
              const SizedBox(width: 10),
              Text(
                'BMS ET',
                style: TextStyle(
                  fontSize: 15,
                  letterSpacing: 2,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            context.tr('buildingManager'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            context.tr('appVersion').replaceAll('{version}', '1.0.0'),
            style: const TextStyle(fontSize: 13, color: Colors.black54),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              const Icon(
                Icons.cloud_off_outlined,
                size: 17,
                color: AppColors.successColor,
              ),
              const SizedBox(width: 8),
              Text(
                context.tr('offlineWorkspace'),
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.successColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _settingsAction({
    required IconData icon,
    required String title,
    required String description,
    required String actionLabel,
    required VoidCallback onTap,
    bool destructive = false,
  }) {
    final color = destructive ? AppColors.errorColor : AppColors.primary;
    final details = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 19, color: color),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                description,
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ],
          ),
        ),
      ],
    );
    final action = OutlinedButton(
      onPressed: onTap,
      style: destructive
          ? OutlinedButton.styleFrom(foregroundColor: color)
          : null,
      child: Text(actionLabel),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 420) {
            return Row(
              children: [
                Expanded(child: details),
                const SizedBox(width: 12),
                action,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              details,
              const SizedBox(height: 6),
              Align(alignment: AlignmentDirectional.centerEnd, child: action),
            ],
          );
        },
      ),
    );
  }
}
