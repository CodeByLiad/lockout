import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/data/exercise_media.dart';
import 'package:lockout/data/muscle_polygons.dart';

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
}
