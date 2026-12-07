import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:building_management_system/database/store.dart';
import 'package:building_management_system/main.dart';

void main() {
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
