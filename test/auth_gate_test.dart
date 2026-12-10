import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:building_management_system/database/store.dart';
import 'package:building_management_system/localization/app_localizations.dart';
import 'package:building_management_system/screens/auth/gate.dart';

void main() {
  testWidgets('remembered session opens the app without showing login fields', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({'remembered_session': true});
    await tester.runAsync(() async {
      await Store.open(customPath: inMemoryDatabasePath);
      await Store.createUser('test-user', 'test-password');
      addTearDown(Store.db.close);

      await tester.pumpWidget(
        AppLocalizations(
          locale: const Locale('en'),
          onLocaleChanged: (_) {},
          child: const MaterialApp(home: Gate()),
        ),
      );
      final deadline = DateTime.now().add(const Duration(seconds: 3));
      while (find.text('Building overview & analytics').evaluate().isEmpty &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
      await tester.pump();
    });

    expect(find.text('Building overview & analytics'), findsOneWidget);
    expect(find.text('Username'), findsNothing);
    expect(find.text('Password'), findsNothing);
  });
}
