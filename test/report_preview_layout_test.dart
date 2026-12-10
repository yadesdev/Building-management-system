import 'dart:io';

import 'package:building_management_system/models/room.dart';
import 'package:building_management_system/services/local_file_service.dart';
import 'package:building_management_system/services/spreadsheet_service.dart';
import 'package:building_management_system/widgets/report_preview_sheet.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Linux reports save real files and show Open inside the sheet', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final directory = Directory.systemTemp.createTempSync('bms-export-test-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final messenger = tester.binding.defaultBinaryMessenger;
    const picker = MethodChannel('bms_et/export_file');
    const printing = MethodChannel('net.nfet.printing');
    const launcher = MethodChannel('plugins.flutter.io/url_launcher');
    const linuxLauncher = BasicMessageChannel<Object?>(
      'dev.flutter.pigeon.url_launcher_linux.UrlLauncherApi.launchUrl',
      StandardMessageCodec(),
    );
    String? openedUrl;
    messenger.setMockMethodCallHandler(launcher, (call) async {
      openedUrl = call.arguments['url'] as String;
      return true;
    });
    messenger.setMockDecodedMessageHandler(linuxLauncher, (arguments) async {
      openedUrl = (arguments as List<Object?>).single as String;
      return <Object?>[null];
    });
    String? savedPath;
    messenger.setMockMethodCallHandler(
      printing,
      (_) async => {'canRaster': false},
    );
    messenger.setMockMethodCallHandler(picker, (call) async {
      expect(call.method, 'selectSavePath');
      final filename = call.arguments['filename'] as String;
      savedPath = '${directory.path}/Saved $filename';
      return savedPath;
    });

    final previousPlatform = debugDefaultTargetPlatformOverride;
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      await tester.pumpWidget(const MaterialApp(home: ReportPreviewSheet()));
      for (final (button, extension) in [
        ('Save PDF', '.pdf'),
        ('Export CSV', '.csv'),
      ]) {
        await tester.runAsync(() async {
          await tester.tap(find.text(button));
          final deadline = DateTime.now().add(const Duration(seconds: 3));
          while (find.text('Open').evaluate().isEmpty &&
              DateTime.now().isBefore(deadline)) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
            await tester.pump();
          }
          expect(savedPath, endsWith(extension));
          final bytes = await File(savedPath!).readAsBytes();
          if (extension == '.pdf') {
            expect(String.fromCharCodes(bytes.take(4)), '%PDF');
          } else {
            expect(String.fromCharCodes(bytes), contains('Room Code'));
          }
        });
        await tester.pumpAndSettle();
        expect(find.text('Open').hitTestable(), findsOneWidget);
        await tester.runAsync(() async {
          await tester.tap(find.text('Open'));
          final expectedUrl = File(savedPath!).uri.toString();
          final deadline = DateTime.now().add(const Duration(seconds: 3));
          while (openedUrl != expectedUrl &&
              DateTime.now().isBefore(deadline)) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
          expect(openedUrl, expectedUrl);
        });
        await tester.pumpAndSettle();
      }

      final spreadsheet = File('${directory.path}/Office list.xlsx');
      messenger.setMockMethodCallHandler(
        picker,
        (call) async => spreadsheet.path,
      );
      await tester.runAsync(() async {
        expect(
          await LocalFileService.saveExport(
            filename: 'Office list.xlsx',
            bytes: SpreadsheetService.exportXlsx([
              Room(
                code: 'ቢሮ A-101',
                block: 'A',
                floor: '1',
                area: 24,
                rent: 5000,
              ),
            ]),
            mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            title: 'Export Excel',
            cancelLabel: 'Cancel',
            saveLabel: 'Save',
          ),
          spreadsheet.uri,
        );
        final imported = await LocalFileService.pickSpreadsheet(
          title: 'Choose spreadsheet',
          cancelLabel: 'Cancel',
          openLabel: 'Open',
        );
        final rooms = await SpreadsheetService.readFile(
          imported!.filename,
          imported.bytes,
        );
        expect(rooms.single.name, 'ቢሮ A-101');
      });
    } finally {
      debugDefaultTargetPlatformOverride = previousPlatform;
      messenger.setMockMethodCallHandler(printing, null);
      messenger.setMockMethodCallHandler(picker, null);
      messenger.setMockMethodCallHandler(launcher, null);
      messenger.setMockDecodedMessageHandler(linuxLauncher, null);
    }
  });

  testWidgets('general report preview and actions fit a narrow window', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({});
    const printing = MethodChannel('net.nfet.printing');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      printing,
      (_) async => {'canRaster': false},
    );
    addTearDown(() => messenger.setMockMethodCallHandler(printing, null));

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ReportPreviewSheet())),
    );
    await tester.pump();

    expect(find.text('General building report'), findsOneWidget);
    expect(find.text('Payment period'), findsOneWidget);
    expect(find.text('Export CSV').hitTestable(), findsOneWidget);
    expect(find.text('Save PDF').hitTestable(), findsOneWidget);
    expect(find.text('Print').hitTestable(), findsOneWidget);

    final preview = tester.widget<PdfPreview>(find.byType(PdfPreview));
    expect(preview.initialPageFormat, PdfPageFormat.a4);
    await tester.runAsync(() async {
      final first = await preview.build(PdfPageFormat.a4);
      final second = await preview.build(PdfPageFormat.a4);
      expect(String.fromCharCodes(first.take(4)), '%PDF');
      expect(second, same(first));
    });
    expect(tester.takeException(), isNull);
  });
}
