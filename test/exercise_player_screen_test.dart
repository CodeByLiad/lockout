import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/screens/exercise_player_screen.dart';
import 'overhaul_test_support.dart';

void main() {
  testWidgets('loops between poses and pauses', (t) async {
    await pumpPage(t, const ExercisePlayerScreen(exerciseName: 'Cable Crossover'));
    String asset() => ((t.widget<Image>(find.byKey(const Key('player-pose'))).image)
        as AssetImage).assetName;
    expect(asset(), endsWith('0048-start.png'));
    await t.pump(const Duration(milliseconds: 1150));
    expect(asset(), endsWith('0048-end.png'));
    await t.tap(find.bySemanticsLabel('Pause'));
    await t.pump(const Duration(milliseconds: 2500));
    expect(asset(), endsWith('0048-end.png'));
    expect(find.bySemanticsLabel('Play'), findsOneWidget);
  });

  testWidgets('reduced motion shows both poses and no timer', (t) async {
    await pumpPage(t, const MediaQuery(data: MediaQueryData(disableAnimations: true),
        child: ExercisePlayerScreen(exerciseName: 'Cable Crossover')));
    expect(find.byType(Image), findsNWidgets(2));
    expect(find.bySemanticsLabel('Pause'), findsNothing);
  });

  testWidgets('shows muscles, targets and steps', (t) async {
    await pumpPage(t, const ExercisePlayerScreen(exerciseName: 'Incline Dumbbell Press',
        sets: 2, repsMin: 8, repsMax: 12, restS: 120));
    expect(find.text('Chest'), findsOneWidget);
    expect(find.text('2 sets × 8–12 · rest 120s'), findsOneWidget);
    expect(find.text('1'), findsWidgets);
  });

  testWidgets('YouTube opens only on tap, through the launcher', (t) async {
    final opened = <Uri>[];
    await pumpPage(t, ExercisePlayerScreen(exerciseName: 'Leg Press',
        externalLauncher: (u) async { opened.add(u); return true; }));
    expect(opened, isEmpty);
    await t.tap(find.text('Watch a real video on YouTube'));
    await t.pump();
    expect(opened.single.host, 'www.youtube.com');
  });

  testWidgets('plays the 3D clip and pauses it', (t) async {
    await pumpPage(t, const ExercisePlayerScreen(exerciseName: 'Barbell Bench Press'));
    expect(find.byKey(const Key('player-animation')), findsOneWidget);
    expect(find.byKey(const Key('player-pose')), findsNothing);
    await t.tap(find.bySemanticsLabel('Pause'));
    await t.pump();
    expect(find.bySemanticsLabel('Play'), findsOneWidget);
    expect(find.textContaining('3D animation: TalktoFit 3D Exercises, MIT'), findsOneWidget);
  });

  testWidgets('reduced motion skips the 3D clip', (t) async {
    await pumpPage(t, const MediaQuery(data: MediaQueryData(disableAnimations: true),
        child: ExercisePlayerScreen(exerciseName: 'Barbell Bench Press')));
    expect(find.byKey(const Key('player-animation')), findsNothing);
  });

  testWidgets('custom exercise without drawing shows a muscle map card', (t) async {
    await pumpPage(t, const ExercisePlayerScreen(exerciseName: 'My own move'));
    expect(find.byKey(const Key('player-pose')), findsNothing);
    expect(t.takeException(), isNull);
  });
}
