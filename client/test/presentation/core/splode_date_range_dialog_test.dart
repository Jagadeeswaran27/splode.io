import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/presentation/core/widgets/splode_date_range_dialog.dart';

void main() {
  testWidgets('selects a date range and returns it on APPLY', (tester) async {
    DateTimeRange? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showSplodeDateRangeDialog(
                  context: context,
                  firstDate: DateTime(2026, 1, 1),
                  lastDate: DateTime(2026, 12, 29),
                  initialRange: DateTimeRange(
                    start: DateTime(2026, 12, 23),
                    end: DateTime(2026, 12, 29),
                  ),
                );
              },
              child: const Text('OPEN'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('OPEN'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('DATE RANGE'), findsOneWidget);
    expect(find.text('December 2026'), findsOneWidget);
    expect(find.text('Dec 23'), findsOneWidget);
    expect(find.text('Dec 29'), findsOneWidget);

    await tester.tap(find.text('10'));
    await tester.pump();
    await tester.tap(find.text('15'));
    await tester.pump();
    expect(find.text('Dec 10'), findsOneWidget);
    expect(find.text('Dec 15'), findsOneWidget);

    await tester.tap(find.text('APPLY'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(result, isNotNull);
    expect(result!.start, DateTime(2026, 12, 10));
    expect(result!.end, DateTime(2026, 12, 15));
    expect(tester.takeException(), isNull);
  });

  testWidgets('supports single-day selection and blocks future dates', (
    tester,
  ) async {
    DateTimeRange? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showSplodeDateRangeDialog(
                  context: context,
                  firstDate: DateTime(2026, 1, 1),
                  lastDate: DateTime(2026, 12, 29),
                );
              },
              child: const Text('OPEN'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('OPEN'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    // Future day 31 should be ignored.
    await tester.tap(find.text('31'));
    await tester.pump();
    expect(find.text('Dec 31'), findsNothing);

    await tester.tap(find.text('18'));
    await tester.pump();
    await tester.tap(find.text('APPLY'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(result, isNotNull);
    expect(result!.start, DateTime(2026, 12, 18));
    expect(result!.end, DateTime(2026, 12, 18));
  });
}
