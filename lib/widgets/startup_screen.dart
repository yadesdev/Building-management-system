import 'package:flutter/material.dart';

import '../localization/app_localizations.dart';

class StartupScreen extends StatelessWidget {
  const StartupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final label = context.tr('loadingWorkspace');
    return Scaffold(
      backgroundColor: const Color(0xff173e35),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'assets/branding/bms-et-logo.png',
              width: 88,
              height: 88,
              semanticLabel: 'BMS ET',
            ),
            const SizedBox(height: 24),
            const SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Color(0xffa7decf),
              ),
            ),
            const SizedBox(height: 12),
            Text(label, style: const TextStyle(color: Colors.white)),
          ],
        ),
      ),
    );
  }
}
