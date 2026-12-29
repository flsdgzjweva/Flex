import 'package:drift/drift.dart';
import 'package:flex/bottom_nav.dart';
import 'package:flex/database/database.dart';
import 'package:flex/sets/history_list.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../integration_test/support/fixtures.dart';
import 'support/test_app.dart';

void main() {
  testWidgets('HistoryList', (WidgetTester tester) async {
    final harness = await FlexTestHarness.create();
    final scroll = ScrollController();
    addTearDown(scroll.dispose);

    await harness.pump(
      tester,
      Scaffold(
        body: HistoryList(
          scroll: scroll,
          sets: [
            exerciseSetModelFixture(
              id: 1,
              bodyWeight: 54,
              duration: 8,
              distance: 9,
            ),
          ],
          onNext: () {},
          onSelect: (value) {},
          selected: const {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bench press'), findsOne);
    expect(find.text('2 × 3 kg'), findsOne);
    final list = tester.widget<ListView>(find.byType(ListView));
    expect((list.padding! as EdgeInsets).top, 0);
    expect((list.padding! as EdgeInsets).bottom, fabListPadding);
  });

  for (final startMinutes in [0, 180]) {
    testWidgets('dates precede each workout day with cutoff $startMinutes', (
      tester,
    ) async {
      final harness = await FlexTestHarness.create();
      await harness.database.settings.update().write(
        SettingsCompanion(workoutDayStartMinutes: Value(startMinutes)),
      );
      final scroll = ScrollController();
      addTearDown(scroll.dispose);

      await harness.pump(
        tester,
        Scaffold(
          body: HistoryList(
            scroll: scroll,
            sets: [
              exerciseSetModelFixture(id: 1, created: DateTime(2026, 1, 3, 18)),
              exerciseSetModelFixture(
                id: 2,
                name: 'Overnight set',
                created: DateTime(2026, 1, 3, 2),
              ),
              exerciseSetModelFixture(
                id: 3,
                name: 'Previous evening',
                created: DateTime(2026, 1, 2, 20),
              ),
            ],
            onNext: () {},
            onSelect: (_) {},
            selected: const {},
          ),
        ),
        surfaceSize: const Size(390, 780),
      );
      await tester.pumpAndSettle();

      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(find.text('3/1/26'), findsOneWidget);
      expect(find.text('2/1/26'), findsOneWidget);
      expect(top('3/1/26'), lessThan(top('Bench press')));
      expect(top('Bench press'), lessThan(top('2/1/26')));
      expect(top('2/1/26'), lessThan(top('Previous evening')));
      expect(
        top('Overnight set'),
        startMinutes == 0
            ? lessThan(top('2/1/26'))
            : greaterThan(top('2/1/26')),
      );
    });
  }

  testWidgets('keeps leading avatar visible while selected', (
    WidgetTester tester,
  ) async {
    final harness = await FlexTestHarness.create();
    await harness.database.settings.update().write(
      testSettings(showImages: true),
    );
    final scroll = ScrollController();
    addTearDown(scroll.dispose);

    await harness.pump(
      tester,
      Scaffold(
        body: HistoryList(
          scroll: scroll,
          sets: [exerciseSetModelFixture(id: 1)],
          onNext: () {},
          onSelect: (value) {},
          selected: const {1},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('B'), findsOne);
  });
}
