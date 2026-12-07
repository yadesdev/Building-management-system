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
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({'remembered_session': true});
    await Store.open(customPath: inMemoryDatabasePath);
    await Store.createUser('test-user', 'test-password');
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await Store.db.close();
    });

    await tester.pumpWidget(
      AppLocalizations(
        locale: const Locale('en'),
        onLocaleChanged: (_) {},
        child: const MaterialApp(home: Gate()),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('Building overview & analytics'), findsOneWidget);
    expect(find.text('Username'), findsNothing);
    expect(find.text('Password'), findsNothing);
  });
}
