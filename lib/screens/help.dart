import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../localization/app_localizations.dart';
import '../utils/constants.dart';

/// Help screen with user guidance and support information.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final horizontalPadding = constraints.maxWidth < 600 ? 16.0 : 32.0;
        return ListView(
          padding: EdgeInsets.all(horizontalPadding),
          children: [
            Text(
              context.tr('help'),
              style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              context.tr('helpSubtitle'),
              style: const TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 24),
            _sectionCard(
              title: context.tr('faq'),
              icon: Icons.menu_book_outlined,
              children: [
                _helpItem(
                  context.tr('howAddRoom'),
                  context.tr('howAddRoomAnswer'),
                ),
                _helpItem(
                  context.tr('howAssignTenant'),
                  context.tr('howAssignTenantAnswer'),
                ),
                _helpItem(
                  context.tr('howSearch'),
                  context.tr('howSearchAnswer'),
                ),
                _helpItem(
                  context.tr('isDataSafe'),
                  context.tr('isDataSafeAnswer'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _sectionCard(
              title: context.tr('quickTutorial'),
              icon: Icons.school_outlined,
              children: [
                _helpItem(
                  context.tr('tutorialStepOne'),
                  context.tr('tutorialStepOneAnswer'),
                ),
                _helpItem(
                  context.tr('tutorialStepTwo'),
                  context.tr('tutorialStepTwoAnswer'),
                ),
                _helpItem(
                  context.tr('tutorialStepThree'),
                  context.tr('tutorialStepThreeAnswer'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _sectionCard(
              title: context.tr('maintenanceGuide'),
              icon: Icons.build_circle_outlined,
              children: [
                _helpItem(
                  context.tr('maintenanceBackupTitle'),
                  context.tr('maintenanceBackupAnswer'),
                ),
                _helpItem(
                  context.tr('maintenanceRecordsTitle'),
                  context.tr('maintenanceRecordsAnswer'),
                ),
                _helpItem(
                  context.tr('maintenanceFilesTitle'),
                  context.tr('maintenanceFilesAnswer'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _sectionCard(
              title: context.tr('support'),
              icon: Icons.support_agent_rounded,
              children: [
                _contactTile(
                  context,
                  icon: Icons.phone_outlined,
                  title: context.tr('generalSupport'),
                  value: '+251 988 107 722',
                  uri: Uri(scheme: 'tel', path: '+251988107722'),
                ),
                _contactTile(
                  context,
                  icon: Icons.build_outlined,
                  title: context.tr('maintenanceSupport'),
                  value: '+251 956 309 313',
                  uri: Uri(scheme: 'tel', path: '+251956309313'),
                ),
                _contactTile(
                  context,
                  icon: Icons.email_outlined,
                  title: context.tr('emailSupport'),
                  value: 'yades.dev@gmail.com',
                  uri: Uri(
                    scheme: 'mailto',
                    path: 'yades.dev@gmail.com',
                    queryParameters: {'subject': 'Building Management Support'},
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _sectionCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: AppColors.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _helpItem(String title, String detail) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(detail, style: const TextStyle(color: Colors.black54)),
      ],
    ),
  );

  Widget _contactTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String value,
    required Uri uri,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: AppColors.primary),
      title: Text(title),
      subtitle: SelectableText(value),
      trailing: const Icon(Icons.open_in_new_rounded, size: 18),
      onTap: () async {
        try {
          final opened = await launchUrl(
            uri,
            mode: LaunchMode.externalApplication,
          );
          if (!opened && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(context.tr('contactOpenFailed'))),
            );
          }
        } catch (error) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('${context.tr('contactOpenFailed')} $error'),
              ),
            );
          }
        }
      },
    );
  }
}
