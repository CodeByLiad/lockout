import 'package:flutter/material.dart';

import '../../data/exercise_media.dart';
import '../../theme/lockout_colors.dart';
import 'pv_muscle_map.dart';

/// Square exercise thumbnail: the first frame of the 3D clip when there is
/// one, else the Everkinetic start-pose drawing, else the muscle map.
///
/// Drawings are black line art, so the tile always uses the light-theme
/// pastel, even in dark theme. Excluded from semantics: the row that holds
/// the cover carries the exercise name.
class PvExerciseCover extends StatelessWidget {
  const PvExerciseCover({
    super.key,
    required this.exerciseName,
    this.size = 72,
    this.radius = 20,
    this.showPlay = false,
    this.toneIndex = 0,
  });

  final String exerciseName;
  final double size;
  final double radius;
  final bool showPlay;
  final int toneIndex;

  @override
  Widget build(BuildContext context) {
    const t = LockoutColors.light;
    final tile = [
      t.tileBlue,
      t.tileLilac,
      t.tileYellow,
      t.tilePeach,
    ][toneIndex.abs() % 4];
    final media = ExerciseMedia.forName(exerciseName);

    final dpr = MediaQuery.devicePixelRatioOf(context);
    final Widget art = media.animationAsset != null
        // The 3D clip's first frame: TickerMode stops the animated WebP.
        ? TickerMode(
            enabled: false,
            child: Image.asset(
              media.animationAsset!,
              fit: BoxFit.cover,
              cacheWidth: (size * dpr).round(),
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          )
        : media.hasDrawing
        ? Padding(
            padding: EdgeInsets.all(size * .06),
            child: Image.asset(
              media.startAsset!,
              fit: BoxFit.contain,

              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          )
        : Center(
            child: PvMuscleMap(
              colors: LockoutColors.light,
              primary: media.primary,
              secondary: media.secondary,
              view: media.showsBack ? MuscleView.back : MuscleView.front,
              width: size * .45,
              semanticLabel: '',
            ),
          );

    return ExcludeSemantics(
      child: SizedBox(
        width: size,
        height: size,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: DecoratedBox(
            decoration: BoxDecoration(color: tile),
            child: Stack(
              fit: StackFit.expand,
              children: [
                art,
                if (showPlay)
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: t.ink,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.play_arrow_rounded,
                        size: 16,
                        color: t.card,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
