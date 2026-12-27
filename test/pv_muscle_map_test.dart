import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/data/exercise_media.dart';
import 'package:lockout/data/muscle_polygons.dart';
import 'package:lockout/theme/lockout_theme.dart';
import 'package:lockout/widgets/pv/pv.dart';

Widget host(Widget w, {Brightness b = Brightness.light}) =>
    MaterialApp(theme: LockoutTheme.build(b), home: Scaffold(body: Center(child: w)));

void main() {
  test('front and back polygons cover the regions the app highlights', () {
    for (final r in [MuscleRegion.chest, MuscleRegion.abs, MuscleRegion.biceps,
        MuscleRegion.triceps, MuscleRegion.frontDeltoids, MuscleRegion.quadriceps,
        MuscleRegion.calves, MuscleRegion.forearm, MuscleRegion.obliques]) {
      expect(MusclePolygons.front[r], isNotNull, reason: '$r front');
    }
    for (final r in [MuscleRegion.upperBack, MuscleRegion.lowerBack, MuscleRegion.trapezius,
        MuscleRegion.backDeltoids, MuscleRegion.gluteal, MuscleRegion.hamstring,
        MuscleRegion.calves, MuscleRegion.triceps]) {
      expect(MusclePolygons.back[r], isNotNull, reason: '$r back');
    }
    for (final p in MusclePolygons.front.values.expand((x) => x)) {
      expect(p.length.isEven && p.length >= 6, isTrue);
    }
  });

  testWidgets('muscle map exposes its label', (t) async {
    await t.pumpWidget(host(const PvMuscleMap(primary: {MuscleRegion.chest},
        semanticLabel: 'Chest highlighted')));
    expect(find.bySemanticsLabel('Chest highlighted'), findsOneWidget);
  });

  testWidgets('cover shows the 3D clip first frame when there is one', (t) async {
    await t.pumpWidget(host(const PvExerciseCover(exerciseName: 'Incline Dumbbell Press')));
    final img = t.widget<Image>(find.byType(Image));
    expect(
      (img.image as ResizeImage).imageProvider,
      isA<AssetImage>().having((a) => a.assetName, 'assetName',
          'assets/exercises/3d/dumbbell-incline-bench-press.webp'),
    );
    expect(
      find.ancestor(of: find.byType(Image), matching: find.byType(TickerMode)),
      findsWidgets,
    );
  });

  testWidgets('cover falls back to the muscle map', (t) async {
    await t.pumpWidget(host(const PvExerciseCover(exerciseName: 'Made Up Move')));
    expect(find.byType(Image), findsNothing);
    expect(find.byType(PvMuscleMap), findsOneWidget);
  });

  testWidgets('dark theme keeps a light cover tile', (t) async {
    await t.pumpWidget(host(const PvExerciseCover(exerciseName: 'T-Bar Row'),
        b: Brightness.dark));
    final box = t.widget<DecoratedBox>(find.descendant(
        of: find.byType(PvExerciseCover), matching: find.byType(DecoratedBox)).first);
    expect(((box.decoration as BoxDecoration).color!).computeLuminance(), greaterThan(0.5));
  });
}
