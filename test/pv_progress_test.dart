import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/models/models.dart';
import 'package:lockout/screens/progress_tab.dart';
import 'package:lockout/services/database_service.dart';
import 'package:lockout/widgets/pv/pv.dart';
import 'overhaul_test_support.dart';
import 'test_helpers.dart';

Future<void> _log(String id, String date, double volume) =>
    DatabaseService.instance.insertSessionLog(
      SessionLog(
        id: id,
        dayName: id,
        dateStr: date,
        status: 'completed',
        durationSeconds: 600,
        totalVolumeKg: volume,
        totalSets: 3,
      ).toMap(),
    );

void main() {
  useTestDatabase();
  final now = DateTime(2026, 11, 9);

  testWidgets('volume bars run Saturday to Friday', (t) async {
    await pumpPage(t, ProgressTab(clock: () => now));
    final bars = t.widget<ProgressVolumeBars>(find.byType(ProgressVolumeBars)).bars;
    expect(bars.map((b) => b.label), [
      'Sat',
      'Sun',
      'Mon',
      'Tue',
      'Wed',
      'Thu',
      'Fri',
    ]);
    expect(find.text('Sat 7 – Fri 13 Nov'), findsOneWidget);
  });

  testWidgets('the highlight lands on the highest-volume day', (t) async {
    await _log('a', '2026-11-07', 500);
    await _log('b', '2026-11-10', 3120);
    await _log('c', '2026-11-12', 900);
    await pumpPage(t, ProgressTab(clock: () => now));
    final bars = t.widget<ProgressVolumeBars>(find.byType(ProgressVolumeBars)).bars;
    expect([for (final b in bars) if (b.highlight) b.label], ['Tue']);
    expect(bars[3].fraction, 1);
    expect(find.byKey(const ValueKey('progress-best-bubble')), findsOneWidget);
  });

  testWidgets('consistency uses real done and planned counts', (t) async {
    await clearAllRoutines();
    // One Sunday training day: 1, 8, 15, 22 and 29 Nov 2026.
    await seedPlanWithTwoExercises();
    await _log('a', '2026-11-01', 100);
    await _log('b', '2026-11-08', 100);
    await _log('old', '2026-10-25', 100);
    await pumpPage(t, ProgressTab(clock: () => now));
    expect(find.text('2 of 5 planned workouts this month'), findsOneWidget);
    expect(find.text('40%'), findsOneWidget);
    expect(find.text('2/5'), findsOneWidget);
  });

  testWidgets('no overflow at 360dp with 1.5x text', (t) async {
    await _log('a', '2026-11-10', 3120);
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
        home: ProgressTab(clock: () => now),
      ),
    );
    await settle(t);
    expect(t.takeException(), isNull);
    await t.drag(find.byType(Scrollable).first, const Offset(0, -2000));
    await settle(t);
    expect(t.takeException(), isNull);
  });
}
