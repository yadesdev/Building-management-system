import 'package:building_management_system/widgets/report_preview_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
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
