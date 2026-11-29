import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/models/models.dart';
import 'package:lockout/screens/log_tab.dart';
import 'package:lockout/screens/progress_tab.dart';
import 'package:lockout/screens/body_tab.dart';
import 'package:lockout/services/database_service.dart';
import 'package:lockout/widgets/pv/pv.dart';
import 'overhaul_test_support.dart';
import 'test_helpers.dart';

String _total(WidgetTester t) =>
    t.widget<Text>(find.byKey(const ValueKey('progress-volume-total'))).data!;

Future<void> _range(WidgetTester t, String label) async {
  await t.tap(find.byKey(const ValueKey('progress-range')));
  await settle(t);
  await press(t, label);
}

void main() {
  useTestDatabase();
  testWidgets('weekly range stays readable at narrow width and enlarged text', (
    t,
  ) async {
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
        home: ProgressTab(clock: () => DateTime(2026, 11, 9)),
      ),
    );
    await settle(t);
    final label = find.text('Sat 7 – Fri 13 Nov');
    expect(label, findsOneWidget);
    expect(t.getSize(label).width, lessThanOrEqualTo(360));
    expect(t.takeException(), isNull);
  });
  for (final now in [
    DateTime(2026, 11, 7),
    DateTime(2026, 11, 9),
    DateTime(2026, 11, 13, 23, 59),
  ]) {
    testWidgets('Saturday week includes weekend and ends Friday on $now', (
      t,
    ) async {
      for (final entry in {
        'previous': '2026-11-06',
        'saturday': '2026-11-07',
        'sunday': '2026-11-08',
        'friday': '2026-11-13',
        'next': '2026-11-14',
      }.entries) {
        await DatabaseService.instance.insertSessionLog(
          SessionLog(
            id: entry.key,
            dayName: entry.key,
            dateStr: entry.value,
            status: 'completed',
            durationSeconds: 60,
            totalVolumeKg: 100,
            totalSets: 1,
          ).toMap(),
        );
      }
      await pumpPage(t, ProgressTab(clock: () => now));
      expect(_total(t), '300 kg');
      final chart = t.widget<ProgressVolumeBars>(find.byType(ProgressVolumeBars));
      expect(chart.bars.map((b) => b.label), [
        'Sat',
        'Sun',
        'Mon',
        'Tue',
        'Wed',
        'Thu',
        'Fri',
      ]);
      expect(chart.bars.map((b) => b.fraction), [1, 1, 0, 0, 0, 0, 1]);
      expect(find.text('Sat 7 – Fri 13 Nov'), findsOneWidget);
      await _range(t, 'Month');
      expect(_total(t), '500 kg');
    });
  }
  testWidgets('Saturday reset handles a week crossing the year', (t) async {
    await DatabaseService.instance.insertSessionLog(
      SessionLog(
        id: 'last-year',
        dayName: 'Sunday',
        dateStr: '2026-12-27',
        status: 'completed',
        durationSeconds: 60,
        totalVolumeKg: 100,
        totalSets: 1,
      ).toMap(),
    );
    var now = DateTime(2027, 1, 1, 23, 59);
    final key = GlobalKey<ProgressTabState>();
    await pumpPage(t, ProgressTab(key: key, clock: () => now));
    expect(_total(t), '100 kg');
    expect(find.text('Sat 26 Dec 2026 – Fri 1 Jan 2027'), findsOneWidget);
    now = DateTime(2027, 1, 2);
    await key.currentState!.reload();
    await settle(t);
    expect(_total(t), '0 kg');
    expect(find.text('Sat 2 – Fri 8 Jan'), findsOneWidget);
  });
  testWidgets('progress opens an overview with three time ranges', (t) async {
    await pumpPage(t, const ProgressTab());
    for (final s in ['Training volume', 'Measurements', 'Workout history']) {
      expect(find.text(s), findsWidgets);
    }
    expect(_total(t), '0 kg');
    await t.tap(find.byKey(const ValueKey('progress-range')));
    await settle(t);
    for (final s in [
      'Week',
      'Month',
      'All time',
    ]) {
      expect(find.text(s), findsWidgets);
    }
  });
  testWidgets('history and measurements open focused routes and return', (
    t,
  ) async {
    await pumpPage(t, const ProgressTab());
    await press(t, 'Workout history');
    expect(find.byType(LogTab), findsOneWidget);
    await t.pageBack();
    await settle(t);
    await press(t, 'Measurements');
    expect(find.byType(BodyTab), findsOneWidget);
    await t.pageBack();
    await settle(t);
    expect(find.text('Training volume'), findsOneWidget);
  });
  testWidgets('all time includes older workouts while week excludes them', (
    t,
  ) async {
    await DatabaseService.instance.insertSessionLog(
      SessionLog(
        status: 'completed',
        id: 's',
        dayName: 'Old session',
        dateStr: '2020-01-01',
        durationSeconds: 120,
        totalSets: 2,
        totalVolumeKg: 100,
      ).toMap(),
    );
    await pumpPage(t, const ProgressTab());
    expect(_total(t), '0 kg');
    await _range(t, 'All time');
    expect(_total(t), '100 kg');
  });
  testWidgets('external history action opens the history route', (t) async {
    final key = GlobalKey<ProgressTabState>();
    await pumpPage(t, ProgressTab(key: key));
    key.currentState!.showSegment(ProgressSegment.history);
    await settle(t);
    expect(find.byType(LogTab), findsOneWidget);
  });
}
