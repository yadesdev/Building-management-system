import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:building_management_system/widgets/right_side_sheet.dart';

void main() {
  testWidgets('replacing a right-side sheet keeps only one sheet open', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (homeContext) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showRightSideSheet<void>(
                  context: homeContext,
                  builder: (sheetContext) => Scaffold(
                    body: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('Office details'),
                          ElevatedButton(
                            onPressed: () => showRightSideSheet<void>(
                              context: sheetContext,
                              replaceCurrent: true,
                              builder: (replacementContext) => Scaffold(
                                body: Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Text('Edit office'),
                                      ElevatedButton(
                                        onPressed: () =>
                                            Navigator.pop(replacementContext),
                                        child: const Text('Close'),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            child: const Text('Edit'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                child: const Text('Open office'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open office'));
    await tester.pumpAndSettle();
    expect(find.text('Office details'), findsOneWidget);

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Edit office'), findsOneWidget);
    expect(find.text('Office details'), findsNothing);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Open office'), findsOneWidget);
    expect(find.text('Edit office'), findsNothing);
  });
}
