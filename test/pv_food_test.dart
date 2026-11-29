import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/models/models.dart';
import 'package:lockout/screens/food_tab.dart';
import 'package:lockout/services/burn_service.dart';
import 'package:lockout/services/database_service.dart';
import 'package:lockout/widgets/house/nv_food_picker.dart';
import 'overhaul_test_support.dart';
import 'test_helpers.dart';

String get _today => DateTime.now().toIso8601String().split('T').first;

Future<void> _seed({double burn = 0}) async {
  final db = DatabaseService.instance;
  await db.saveSetting('calorie_target', '2000');
  await db.insertFoodLog(
    FoodEntry(
      id: 'oats',
      dateStr: _today,
      mealSlot: 'Breakfast',
      name: 'Oats',
      kcal: 572,
      proteinG: 20,
    ).toMap(),
  );
  if (burn > 0) {
    await db.insertSessionLog(
      SessionLog(
        id: 's1',
        dayName: 'Push',
        dateStr: _today,
        status: 'completed',
        durationSeconds: 1800,
        totalVolumeKg: 100,
        totalSets: 3,
        kcalBurned: burn,
      ).toMap(),
    );
  }
}

void main() {
  useTestDatabase();

  testWidgets('kcal left is target minus eaten', (t) async {
    await _seed();
    await pumpPage(t, FoodTab());
    expect(find.text('1,428'), findsOneWidget);
    expect(find.text('kcal left'), findsOneWidget);
    expect(find.text('Oats · 572 kcal'), findsOneWidget);
  });

  testWidgets('workout burn widens the budget when counted', (t) async {
    await _seed(burn: 332);
    await pumpPage(t, FoodTab());
    expect(find.text('1,760'), findsOneWidget);
    expect(find.text('+332'), findsOneWidget);
    expect(find.text('Workout'), findsOneWidget);
  });

  testWidgets('burn is hidden when the switch is off', (t) async {
    await _seed(burn: 332);
    await BurnService.setCountsInBudget(false);
    await pumpPage(t, FoodTab());
    expect(find.text('1,428'), findsOneWidget);
    expect(find.text('+332'), findsNothing);
    expect(find.text('Workout'), findsNothing);
  });

  testWidgets('the plus opens the picker for that meal', (t) async {
    await pumpPage(t, FoodTab());
    expect(find.text('Nothing logged yet'), findsNWidgets(4));
    expect(find.bySemanticsLabel('Add to Lunch'), findsOneWidget);
    await t.ensureVisible(find.byKey(const ValueKey('add-Lunch')));
    await t.tap(find.byKey(const ValueKey('add-Lunch')));
    await settle(t);
    expect(find.byType(NvFoodCatalog), findsOneWidget);
    await t.enterText(field('Search foods'), 'Lunch thing');
    await t.pump();
    await t.tap(find.text('Add custom: Lunch thing'));
    await settle(t);
    await t.enterText(field('Calories (kcal)'), '100');
    await t.ensureVisible(find.text('Save food'));
    await settle(t);
    await t.tap(find.text('Save food'));
    await settle(t);
    final rows = await DatabaseService.instance.getFoodLogsForDate(_today);
    expect(rows.single['meal_slot'], 'Lunch');
  });

  testWidgets('no overflow at 360dp with 1.5x text', (t) async {
    await _seed(burn: 332);
    await t.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        theme: lockoutTestTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
        home: FoodTab(),
      ),
    );
    await settle(t);
    expect(t.takeException(), isNull);
    await t.drag(find.byType(Scrollable).first, const Offset(0, -2000));
    await settle(t);
    expect(t.takeException(), isNull);
  });
}
