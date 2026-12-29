import 'package:flex/settings/settings_category_page.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:flex/database/database.dart';
import 'package:flex/main.dart';
import 'package:flex/timer/timer_state.dart';
import 'package:provider/provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../integration_test/support/fixtures.dart';
import 'support/test_app.dart';

Future<void> _pumpApp(WidgetTester tester, FlexTestHarness harness) async {
  final settings = await (harness.database.settings.select()..limit(1))
      .getSingle();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        StreamProvider<Setting>(
          initialData: settings,
          create: (_) => harness.database.watchSettings(),
        ),
        ChangeNotifierProvider<TimerState>.value(value: harness.timerState),
      ],
      child: const App(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Root theme responds to persisted seed changes', (tester) async {
    final harness = await FlexTestHarness.create();
    await _pumpApp(tester, harness);

    MaterialApp themedApp() =>
        tester.widgetList<MaterialApp>(find.byType(MaterialApp)).last;

    expect(
      themedApp().theme!.colorScheme.primary,
      ColorScheme.fromSeed(seedColor: Colors.deepPurple).primary,
    );

    await harness.database.settings.update().write(
      const SettingsCompanion(seedColor: Value(0xFF12AB34)),
    );
    await tester.pumpAndSettle();

    expect(
      themedApp().theme!.colorScheme.primary,
      ColorScheme.fromSeed(seedColor: const Color(0xFF12AB34)).primary,
    );
    expect(
      themedApp().darkTheme!.colorScheme.primary,
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF12AB34),
        brightness: Brightness.dark,
      ).primary,
    );
    expect(tester.takeException(), isNull);
  });

  for (final tab in ['SettingsPage', 'PlansPage']) {
    testWidgets('AMOLED app bar stays black when scrolling in $tab', (
      tester,
    ) async {
      final harness = await FlexTestHarness.create();
      final database = harness.database;
      await database.settings.update().write(
        SettingsCompanion(
          themeMode: const Value('ThemeMode.amoled'),
          tabs: Value(tab),
          planTrailing: const Value('ratio'),
        ),
      );
      const plan = 'Evening training';
      if (tab == 'PlansPage') {
        final planId = await database.plans.insertOne(planFixture(title: plan));
        for (var index = 0; index < 10; index++) {
          await insertPlanExerciseFixture(
            database,
            planId: planId,
            exercise: 'Exercise ${index + 1}',
            sequence: index,
          );
        }
      }
      await tester.binding.setSurfaceSize(
        Size(390, tab == 'PlansPage' ? 800 : 520),
      );
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await _pumpApp(tester, harness);
      if (tab == 'PlansPage') {
        await tester.tap(find.text(plan));
        await tester.pumpAndSettle();
      }

      final material = find
          .descendant(of: find.byType(AppBar), matching: find.byType(Material))
          .first;
      final list = find.byType(ListView).first;
      final scroll = find.descendant(
        of: list,
        matching: find.byType(Scrollable),
      );
      expect(tester.widget<Material>(material).color, Colors.black);
      final downDrag = await tester.startGesture(tester.getCenter(list));
      await downDrag.moveBy(const Offset(0, -30));
      await downDrag.moveBy(const Offset(0, -80));
      await tester.pump();
      expect(tester.widget<Material>(material).color, Colors.black);
      await downDrag.moveBy(const Offset(0, -110));
      await downDrag.up();
      await tester.pumpAndSettle();
      final position = tester.state<ScrollableState>(scroll).position;
      final scrolled = position.pixels;
      expect(scrolled, greaterThan(0));
      expect(tester.widget<Material>(material).color, Colors.black);
      final returnDrag = await tester.startGesture(tester.getCenter(list));
      await returnDrag.moveBy(const Offset(0, 30));
      await returnDrag.moveBy(const Offset(0, 55));
      await tester.pump();
      expect(position.pixels, lessThan(scrolled));
      expect(tester.widget<Material>(material).color, Colors.black);
      await returnDrag.moveBy(const Offset(0, 650));
      await returnDrag.up();
      await tester.pumpAndSettle();
      expect(position.pixels, closeTo(0, 1));
      expect(tester.widget<Material>(material).color, Colors.black);
    });
  }

  testWidgets('Custom picker fits compact high text-scale screens', (
    tester,
  ) async {
    final harness = await FlexTestHarness.create();
    await harness.pump(
      tester,
      const SettingsCategoryPage(SettingsCategory.appearance),
      surfaceSize: const Size(320, 640),
      textScaler: const TextScaler.linear(1.5),
    );
    await tester.pumpAndSettle();
    final custom = find.byKey(const Key('theme-color-custom'));
    await tester.ensureVisible(custom);
    await tester.pumpAndSettle();
    await tester.tap(custom);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('theme-hex-field')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
