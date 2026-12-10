import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:building_management_system/database/store.dart';
import 'package:building_management_system/main.dart';

void main() {
  testWidgets('Startup renders while the local database is opening', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'app_locale': 'am'});
    final databaseReady = Completer<void>();
    await tester.pumpWidget(
      RentalApp(initializeStore: () => databaseReady.future),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pump();
    expect(find.text('የሥራ ቦታው በመጫን ላይ ነው…'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    databaseReady.completeError(StateError('Test database failure'));
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('የመነሻ ችግር'), findsOneWidget);
  });

  testWidgets('Amharic selection reaches Flutter controls', (tester) async {
    await tester.pumpWidget(
      const RentalApp(
        initialLocale: Locale('am'),
        startupError: 'Test startup error',
      ),
    );
    final title = find.text('የመነሻ ችግር');
    expect(title, findsOneWidget);
    final context = tester.element(title);
    expect(Localizations.localeOf(context), const Locale('am'));
    expect(
      MaterialLocalizations.of(context).cancelButtonLabel,
      isNot('Cancel'),
    );
  });

  testWidgets('App loads successfully', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.runAsync(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      await Store.open(customPath: inMemoryDatabasePath);
    });

    await tester.pumpWidget(const RentalApp());
    await tester.pump();

    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
