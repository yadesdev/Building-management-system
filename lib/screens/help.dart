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
        final wide = constraints.maxWidth >= 900;
        final padding = constraints.maxWidth < 600 ? 12.0 : 24.0;
        final faq = _sectionCard(
          title: context.tr('faq'),
          icon: Icons.menu_book_outlined,
          children: [
            _faqItem(context.tr('howAddRoom'), context.tr('howAddRoomAnswer')),
            _faqItem(
              context.tr('howAssignTenant'),
              context.tr('howAssignTenantAnswer'),
            ),
            _faqItem(context.tr('howSearch'), context.tr('howSearchAnswer')),
            _faqItem(context.tr('isDataSafe'), context.tr('isDataSafeAnswer')),
          ],
        );
        final quickTutorial = _sectionCard(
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
        );
        final maintenanceGuide = _sectionCard(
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
        );
        final support = _sectionCard(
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
        );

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
                      context.tr('helpSubtitle'),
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
                                quickTutorial,
                                const SizedBox(height: 12),
                                faq,
                              ],
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            flex: 2,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                support,
                                const SizedBox(height: 12),
                                maintenanceGuide,
                              ],
                            ),
                          ),
                        ],
                      )
                    else ...[
                      quickTutorial,
                      const SizedBox(height: 12),
                      faq,
                      const SizedBox(height: 12),
                      maintenanceGuide,
                      const SizedBox(height: 12),
                      support,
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

  Widget _sectionCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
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

  Widget _faqItem(String title, String detail) => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    childrenPadding: const EdgeInsets.only(bottom: 12),
    expandedAlignment: AlignmentDirectional.centerStart,
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
    children: [Text(detail, style: const TextStyle(color: Colors.black54))],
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
