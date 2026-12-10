import 'dart:io';

import 'package:building_management_system/localization/app_localizations.dart';
import 'package:building_management_system/screens/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('profile fields reflow when the settings window narrows', (
    tester,
  ) async {
    final supportDirectory = Directory.systemTemp.createTempSync(
      'bms-settings-',
    );
    addTearDown(() => supportDirectory.deleteSync(recursive: true));
    SharedPreferences.setMockInitialValues({});
    const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      pathProvider,
      (_) async => supportDirectory.path,
    );
    addTearDown(() => messenger.setMockMethodCallHandler(pathProvider, null));

    await tester.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.runAsync(() async {
      await tester.pumpWidget(
        AppLocalizations(
          locale: const Locale('en'),
          onLocaleChanged: (_) {},
          child: const MaterialApp(home: Scaffold(body: SettingsScreen())),
        ),
      );
      final loading = find.byType(LinearProgressIndicator);
      final deadline = DateTime.now().add(const Duration(seconds: 2));
      while (loading.evaluate().isNotEmpty &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
      expect(loading, findsNothing);
    });

    final phone = find.widgetWithText(TextField, 'Phone');
    final email = find.widgetWithText(TextField, 'Email');
    expect(
      tester.getTopLeft(email).dy,
      greaterThan(tester.getTopLeft(phone).dy),
    );

    await tester.binding.setSurfaceSize(const Size(1280, 800));
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(email).dy, tester.getTopLeft(phone).dy);
    expect(
      tester.getTopLeft(email).dx,
      greaterThan(tester.getTopLeft(phone).dx),
    );
    expect(tester.takeException(), isNull);
  });
}
