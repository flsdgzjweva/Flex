import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flex/measurement_units.dart';
import 'package:flex/database/database.dart';
import 'package:flex/database/categories.dart';
import 'package:flex/database/exercise_analytics.dart';
import 'package:flex/graph/flex_line_chart_interaction.dart';
import 'package:flex/graph/global_progress_chart.dart';
import 'package:flex/home_page.dart';
import 'package:flex/main.dart';
import 'package:flex/plan/set_chip.dart';
import 'package:flex/timer/timer_state.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../integration_test/support/fixtures.dart';
import 'support/test_app.dart';

class _RecordingTimer extends TimerState {
  String? target;

  @override
  Future<void> startTimer(
    String title,
    Duration rest,
    String alarmSound,
    bool vibrate,
    bool enableSound, [
    String target = 'timer',
    bool keepRinging = false,
  ]) async {
    this.target = target;
  }
}

void main() {
  testWidgets(
    'swipe workout overlays aligned strength metrics and advances from the rest alert',
    (tester) async {
      final timer = _RecordingTimer();
      final harness = await FlexTestHarness.create(timerState: timer);
      final database = harness.database;
      await database.settings.update().write(
        const SettingsCompanion(
          tabs: Value('PlansPage,GraphsPage'),
          swipeWorkoutView: Value(true),
          workoutDayStartMinutes: Value(180),
          maxSets: Value(1),
          restTimers: Value(true),
          explainedPermissions: Value(true),
          notifications: Value(false),
          showNotes: Value(false),
        ),
      );
      final planId = await database.plans.insertOne(
        planFixture(title: 'Upper day'),
      );
      await insertPlanExerciseFixture(
        database,
        planId: planId,
        exercise: 'Cable row',
        sequence: 0,
      );
      final press = await insertPlanExerciseFixture(
        database,
        planId: planId,
        exercise: 'Overlay press',
        sequence: 1,
      );
      for (final (date, weight, reps) in [
        (DateTime(2026, 1, 1, 20), 41.0, 11.0),
        (DateTime(2026, 1, 2, 2), 45.0, 5.0),
        (DateTime(2026, 1, 2, 16), 53.0, 5.0),
        (DateTime(2026, 1, 2, 18), 50.0, 5.0),
        (DateTime(2026, 1, 3, 2), 48.0, 5.0),
      ]) {
        await insertExerciseSetFixture(
          database,
          'Cable row',
          weight: weight,
          reps: reps,
          created: date,
          category: 'Back',
        );
      }
      await insertExerciseSetFixture(
        database,
        'Overlay press',
        weight: 20,
        reps: 8,
      );

      await harness.pump(
        tester,
        const HomePage(),
        surfaceSize: const Size(390, 820),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Upper day'));
      await tester.pumpAndSettle();

      final swipe = find.byKey(const Key('workout-swipe-area'));
      expect(find.byIcon(Icons.navigate_next), findsNothing);
      final overviewSave = find.descendant(
        of: swipe,
        matching: find.byType(FloatingActionButton),
      );
      final overviewCard = find
          .descendant(
            of: find.byKey(const Key('previous-set-scroll')),
            matching: find.byType(SetChip),
          )
          .first;
      double summaryFontSize(Finder card) => tester
          .widget<Text>(
            find.descendant(of: card, matching: find.byType(Text)).last,
          )
          .style!
          .fontSize!;
      final overviewHeight = tester.getSize(overviewCard).height;
      final overviewFontSize = summaryFontSize(overviewCard);

      addTearDown(tester.view.resetViewInsets);
      tester.view.viewInsets = FakeViewPadding(
        bottom: 220 * tester.view.devicePixelRatio,
      );
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(overviewSave).dy,
        closeTo(tester.getBottomLeft(swipe).dy - 220 - 16, 1),
      );
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();

      final saveX = tester.getTopLeft(overviewSave).dx;
      final cardX = tester.getTopLeft(overviewCard).dx;
      final gesture = await tester.startGesture(tester.getCenter(swipe));
      await gesture.moveBy(const Offset(-30, 0));
      await gesture.moveBy(const Offset(-120, 0));
      await tester.pump();
      final saveDelta = tester.getTopLeft(overviewSave).dx - saveX;
      expect(saveDelta, lessThan(-60));
      expect(tester.getTopLeft(overviewCard).dx - cardX, closeTo(saveDelta, 1));
      await gesture.moveBy(const Offset(-100, 0));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(overviewSave, findsNothing);

      final chartFinder = find.descendant(
        of: find.byKey(const Key('workout-exercise-progress')),
        matching: find.byType(FlexLineChartInteraction),
      );
      final chart = tester.widget<FlexLineChartInteraction>(chartFinder);
      final series = chart.renderer.series;
      expect(series.map((line) => line.name), [
        'Volume',
        'One rep max (estimate)',
      ]);
      expect(series.first.points.map((p) => p.y), [676, 755]);
      expect(series.last.points.map((p) => p.y), [
        estimateOneRepMax(41, 11),
        estimateOneRepMax(53, 5),
      ]);
      final marks = chart.renderer.buildScene(const Size(320, 184)).marks;
      expect(marks[0].center.dx, marks[2].center.dx);
      expect(marks[1].center.dx, marks[3].center.dx);
      expect(chart.renderer.rightAxis!.$2, lessThan(chart.renderer.minY));
      final categories = await graphCategories(database).get();
      final categoryIndex = categories.indexWhere(
        (category) => category.name == 'Back',
      );
      final categoryColor = graphCategoryColor(
        tester.element(chartFinder),
        categoryIndex,
        categories,
      );
      expect(series.first.color, categoryColor);
      final shade = HSLColor.fromColor(categoryColor);
      expect(
        series.last.color,
        shade.withLightness(shade.lightness * 0.62).toColor(),
      );
      const customColor = Color(0xFF5C9CE6);
      await setCategoryColor(
        categories[categoryIndex].id,
        customColor.toARGB32(),
      );
      await tester.pumpAndSettle();
      final recolored = tester
          .widget<FlexLineChartInteraction>(chartFinder)
          .renderer
          .series;
      final customShade = HSLColor.fromColor(customColor);
      expect(recolored.first.color, customColor);
      expect(
        recolored.last.color,
        customShade.withLightness(customShade.lightness * 0.62).toColor(),
      );
      expect(find.byIcon(Icons.navigate_before), findsNothing);
      expect(find.byIcon(Icons.navigate_next), findsNothing);

      final cards = find.byType(SetChip);
      expect(cards, findsNWidgets(3));
      expect(tester.getSize(cards.first).height, lessThan(overviewHeight));
      expect(summaryFontSize(cards.first), lessThan(overviewFontSize));
      expect(
        tester.getTopLeft(cards.at(0)).dy,
        tester.getTopLeft(cards.at(2)).dy,
      );

      final save = find.widgetWithText(FilledButton, 'Save');
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(timer.target, 'plan:$planId:${press.exerciseId}');
      final appBar = find.byType(AppBar);
      Finder title(String name) =>
          find.descendant(of: appBar, matching: find.text(name));
      expect(title('Cable row'), findsOneWidget);
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        androidChannel.name,
        androidChannel.codec.encodeMethodCall(
          MethodCall('notificationTap', timer.target),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();
      expect(title('Overlay press'), findsOneWidget);
      final fallbackChart = tester.widget<FlexLineChartInteraction>(
        chartFinder,
      );
      final fallback = Theme.of(
        tester.element(chartFinder),
      ).colorScheme.primary;
      expect(fallbackChart.renderer.series.first.color, fallback);
      expect(find.byIcon(Icons.navigate_before), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
