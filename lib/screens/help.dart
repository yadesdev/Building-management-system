import 'package:flutter/material.dart';

import '../localization/app_localizations.dart';

/// Help screen with user guidance and support information.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(32),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr('help'),
              style: TextStyle(fontSize: 25, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              context.tr('helpSubtitle'),
              style: TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 32),
            Card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      context.tr('faq'),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Divider(height: 1),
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
            ),
            const SizedBox(height: 24),
            Card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      context.tr('support'),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.email_rounded),
                    title: Text(context.tr('emailSupport')),
                    subtitle: const Text('support@haven.building'),
                    onTap: () {},
                  ),
                  ListTile(
                    leading: const Icon(Icons.web_rounded),
                    title: Text(context.tr('documentation')),
                    subtitle: const Text('Read the user guide online.'),
                    onTap: () {},
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _helpItem(String question, String answer) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(question, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(answer, style: const TextStyle(color: Colors.black54)),
      ],
    ),
  );
}
