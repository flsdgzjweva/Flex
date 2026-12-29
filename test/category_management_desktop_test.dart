import 'package:drift/drift.dart' hide isNull;
import 'package:flex/database/categories.dart';
import 'package:flex/settings/category_management_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_app.dart';

void main() {
  testWidgets('desktop category rows expose actions without overflow menu', (
    tester,
  ) async {
    final harness = await FlexTestHarness.create();
    await createCategory('Legs');
    await createCategory('Arms');
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await harness.pump(
      tester,
      const CategoryManagementPage(),
      surfaceSize: const Size(1200, 800),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.more_vert), findsNothing);
    expect(find.byIcon(Icons.edit_outlined), findsWidgets);
    expect(find.byIcon(Icons.merge_outlined), findsWidgets);
    expect(find.byIcon(Icons.delete_outline), findsWidgets);

    await tester.tap(find.byIcon(Icons.edit_outlined).first);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('mobile categories retain compact action menu', (tester) async {
    final harness = await FlexTestHarness.create();
    await createCategory('Legs');
    await harness.pump(
      tester,
      const CategoryManagementPage(),
      surfaceSize: const Size(390, 800),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.more_vert), findsWidgets);
  });

  testWidgets('category menu saves preset and custom colors', (tester) async {
    final harness = await FlexTestHarness.create();
    final categories = harness.database.categories;
    await createCategory('Legs');
    await harness.pump(
      tester,
      const CategoryManagementPage(),
      surfaceSize: const Size(390, 800),
    );
    await tester.pumpAndSettle();

    final legs = (categories.select()..where((row) => row.name.equals('Legs')));
    Future<void> openColorPicker() async {
      final row = find.widgetWithText(ListTile, 'Legs');
      await tester.tap(
        find.descendant(of: row, matching: find.byIcon(Icons.more_vert)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Change color'));
      await tester.pumpAndSettle();
    }

    await openColorPicker();
    final preset = Colors.deepPurple.toARGB32();
    await tester.tap(find.byKey(ValueKey('category-color-$preset')));
    await tester.pumpAndSettle();
    expect((await legs.getSingle()).colorArgb, preset);

    await openColorPicker();
    await tester.tap(find.text('Custom colour'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('theme-hex-field')), '#2563AB');
    await tester.tap(find.byKey(const Key('theme-color-save')));
    await tester.pumpAndSettle();
    expect((await legs.getSingle()).colorArgb, 0xFF2563AB);

    await openColorPicker();
    await tester.tap(find.text('Automatic color'));
    await tester.pumpAndSettle();
    expect((await legs.getSingle()).colorArgb, isNull);
  });
}
