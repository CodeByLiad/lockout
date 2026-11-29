import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/screens/today_tab.dart';
import 'package:lockout/widgets/pv/pv.dart';
import 'overhaul_test_support.dart';
import 'test_helpers.dart';

void main() {
  useTestDatabase();

  testWidgets("greets by name and shows today's workout hero", (t) async {
    await seedProfileName('Liad');
    await seedWeekdayPlanWithToday('Chest & Back', exercises: 7, sets: 15);
    await pumpPage(t, TodayTab(onNavigate: (_, {segment}) {}));
    await settle(t);
    expect(find.text('Hi, Liad'), findsOneWidget);
    expect(find.text('Chest & Back'), findsOneWidget);
    expect(find.textContaining('7 exercises · 15 sets'), findsOneWidget);
    expect(find.text('Day 1 of 1'), findsOneWidget);
    expect(find.bySemanticsLabel('Start workout'), findsOneWidget);
  });

  testWidgets('no name greets with Hi there', (t) async {
    await pumpPage(t, TodayTab());
    expect(find.text('Hi there'), findsOneWidget);
  });

  testWidgets('rest day hides the start button', (t) async {
    await seedWeekdayPlanWithRestToday();
    await pumpPage(t, TodayTab(onNavigate: (_, {segment}) {}));
    await settle(t);
    expect(find.text('Rest day'), findsOneWidget);
    expect(find.textContaining('Next: Legs on'), findsOneWidget);
    expect(find.bySemanticsLabel('Start workout'), findsNothing);
  });

  testWidgets('week bars run Saturday to Friday', (t) async {
    await seedWeekdayPlanWithToday('Chest & Back', exercises: 1, sets: 1);
    await pumpPage(t, TodayTab(onNavigate: (_, {segment}) {}));
    await settle(t);
    final labels = t
        .widgetList<Text>(
          find.descendant(
            of: find.byType(PvCapsuleBars),
            matching: find.byType(Text),
          ),
        )
        .map((w) => w.data)
        .toList();
    expect(labels, ['S', 'S', 'M', 'T', 'W', 'T', 'F']);
    expect(find.text('0 / 1 workouts'), findsOneWidget);
  });

  testWidgets('no overflow at 360dp and 1.5x text', (t) async {
    await seedProfileName('Liad');
    await seedWeekdayPlanWithToday('Chest & Back', exercises: 7, sets: 15);
    await pumpAtNarrowLargeText(t, TodayTab(onNavigate: (_, {segment}) {}));
    expect(t.takeException(), isNull);
  });

  testWidgets('start workout keeps its whole label at phone width', (t) async {
    await seedWeekdayPlanWithToday('Chest & Back', exercises: 7, sets: 15);
    await t.binding.setSurfaceSize(const Size(412, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await pumpPage(t, TodayTab(onNavigate: (_, {segment}) {}));
    await settle(t);
    final label = t.renderObject<RenderParagraph>(find.text('Start workout'));
    expect(label.didExceedMaxLines, isFalse);
  });
}
