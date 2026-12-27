import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/exercise_library.dart';
import '../data/exercise_media.dart';
import '../theme/lockout_colors.dart';
import '../widgets/pv/pv.dart';
import 'exercise_video_screen.dart' show pinnedVideoUri, searchVideoUri;

/// Display name for a muscle region, sentence case.
String muscleRegionLabel(MuscleRegion r) => switch (r) {
  MuscleRegion.chest => 'Chest',
  MuscleRegion.frontDeltoids => 'Front delts',
  MuscleRegion.backDeltoids => 'Rear delts',
  MuscleRegion.upperBack => 'Upper back',
  MuscleRegion.lowerBack => 'Lower back',
  MuscleRegion.gluteal => 'Glutes',
  MuscleRegion.hamstring => 'Hamstrings',
  MuscleRegion.quadriceps => 'Quads',
  _ => '${r.name[0].toUpperCase()}${r.name.substring(1)}',
};

/// "Chest, front delts" — first word capitalised, the rest lower case.
String _regionList(Iterable<MuscleRegion> regions) {
  final names = regions.map(muscleRegionLabel).toList();
  if (names.isEmpty) return '';
  return [names.first, ...names.skip(1).map((n) => n.toLowerCase())].join(', ');
}

/// The URL the YouTube button opens: the pinned link when it is usable,
/// otherwise the catalog search on the full YouTube site.
Uri playerVideoUri(String exerciseName, {String videoUrl = ''}) {
  final pinned = videoUrl.trim().isEmpty ? null : pinnedVideoUri(videoUrl);
  return pinned ??
      searchVideoUri(exerciseName).replace(host: 'www.youtube.com');
}

/// In-app exercise demo: Everkinetic start/end drawings looping, the worked
/// muscles on a line-art map, targets and steps. Fully offline; YouTube only
/// opens when the user taps the button.
class ExercisePlayerScreen extends StatefulWidget {
  const ExercisePlayerScreen({
    super.key,
    required this.exerciseName,
    this.sets,
    this.repsMin,
    this.repsMax,
    this.restS,
    this.videoUrl = '',
    this.externalLauncher,
  });

  final String exerciseName;
  final int? sets;
  final int? repsMin;
  final int? repsMax;
  final int? restS;
  final String videoUrl;
  final Future<bool> Function(Uri)? externalLauncher;

  @override
  State<ExercisePlayerScreen> createState() => _ExercisePlayerScreenState();
}

class _ExercisePlayerScreenState extends State<ExercisePlayerScreen> {
  static const _frame = Duration(milliseconds: 1100);

  late final ExerciseMediaInfo _media = ExerciseMedia.forName(
    widget.exerciseName,
  );
  Timer? _timer;
  bool _playing = true;
  bool _showEnd = false;
  bool _reduced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _syncTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _syncTimer() {
    final shouldRun = _media.hasDrawing && !_hasAnimation && _playing && !_reduced;
    if (shouldRun && _timer == null) {
      _timer = Timer.periodic(_frame, (_) {
        if (mounted) setState(() => _showEnd = !_showEnd);
      });
    } else if (!shouldRun) {
      _timer?.cancel();
      _timer = null;
    }
  }

  /// True when the looping 3D clip is shown instead of the two drawings.
  bool get _hasAnimation => _media.animationAsset != null && !_reduced;

  void _togglePlay() {
    setState(() => _playing = !_playing);
    _syncTimer();
  }

  Future<void> _openYouTube() async {
    final uri = playerVideoUri(widget.exerciseName, videoUrl: widget.videoUrl);
    var opened = false;
    try {
      opened =
          await (widget.externalLauncher?.call(uri) ??
              launchUrl(uri, mode: LaunchMode.externalApplication));
    } catch (_) {
      opened = false;
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("Couldn't open YouTube.")));
    }
  }

  String get _caption {
    final lib = ExerciseLibrary.findByName(widget.exerciseName);
    if (lib == null) return '';
    return [
      lib.muscleGroup,
      lib.equipment,
    ].where((s) => s.trim().isNotEmpty).join(' · ');
  }

  String get _targets {
    final parts = <String>[];
    final s = widget.sets;
    final lo = widget.repsMin;
    final hi = widget.repsMax;
    final reps = lo != null && hi != null
        ? (lo == hi ? '$lo' : '$lo–$hi')
        : (lo ?? hi)?.toString();
    if (s != null && reps != null) {
      parts.add('$s ${s == 1 ? 'set' : 'sets'} × $reps');
    } else if (s != null) {
      parts.add('$s ${s == 1 ? 'set' : 'sets'}');
    } else if (reps != null) {
      parts.add('$reps reps');
    }
    if (widget.restS != null) parts.add('rest ${widget.restS}s');
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final caption = _caption;

    return Scaffold(
      backgroundColor: c.canvas,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            Row(
              children: [
                PvIconCircle(
                  icon: Icons.arrow_back_rounded,
                  semanticLabel: 'Back',
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                Expanded(
                  child: Text(
                    caption,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelMedium?.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: c.muted,
                    ),
                  ),
                ),
                const SizedBox(width: 48),
              ],
            ),
            const SizedBox(height: 14),
            _mediaCard(c, text),
            const SizedBox(height: 14),
            _muscleCard(c, text),
            if (_media.steps.isNotEmpty) ...[
              const SizedBox(height: 14),
              _stepsCard(c, text),
            ],
            const SizedBox(height: 14),
            _youTubeButton(c, text),
            const SizedBox(height: 14),
            Text(
              [
                if (_hasAnimation)
                  '3D animation: TalktoFit 3D Exercises, MIT',
                if (_media.hasDrawing && !_hasAnimation)
                  'Illustrations: Everkinetic, CC BY-SA 4.0',
                'Muscle map: react-body-highlighter, MIT',
              ].join(' · '),
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w400,
                color: c.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mediaCard(LockoutColors c, TextTheme text) {
    const tile = LockoutColors.light;
    final hasDrawing = _media.hasDrawing;

    Widget pose(String asset, Key key) => Image.asset(
      asset,
      key: key,
      fit: BoxFit.contain,

      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );

    final Widget art;
    if (_hasAnimation) {
      // The clip is an animated WebP; pausing the ticker freezes it.
      art = Semantics(
        container: true,
        image: true,
        label: '3D demonstration of ${widget.exerciseName}',
        child: TickerMode(
          enabled: _playing,
          child: Image.asset(
            _media.animationAsset!,
            key: const Key('player-animation'),
            fit: BoxFit.contain,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
      );
    } else if (!hasDrawing) {
      art = Center(
        child: PvMuscleMap(
          colors: LockoutColors.light,
          primary: _media.primary,
          secondary: _media.secondary,
          view: _media.showsBack ? MuscleView.back : MuscleView.front,
          width: 100,
          semanticLabel: _mapLabel,
        ),
      );
    } else if (_reduced) {
      art = Row(
        children: [
          Expanded(
            child: Semantics(
              container: true,
              image: true,
              label: 'Start pose',
              child: pose(_media.startAsset!, const Key('player-pose-start')),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              container: true,
              image: true,
              label: 'End pose',
              child: pose(_media.endAsset!, const Key('player-pose-end')),
            ),
          ),
        ],
      );
    } else {
      art = Semantics(
        container: true,
        image: true,
        label: _showEnd ? 'End pose' : 'Start pose',
        child: pose(
          _showEnd ? _media.endAsset! : _media.startAsset!,
          const Key('player-pose'),
        ),
      );
    }

    final animated = _hasAnimation || (hasDrawing && !_reduced);
    return DecoratedBox(
      // Player.dc.html media card: radius 30, lilac, the card shadow.
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        boxShadow: c.shadow,
      ),
      child: SizedBox(
        height: 300,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(30),
          child: DecoratedBox(
            decoration: BoxDecoration(color: tile.tileLilac),
            child: Stack(
              children: [
                Positioned.fill(
                  // `left:50%; top:55%` of the 300dp card, a 260x200 ellipse
                  // with `radial-gradient(circle, ...)` sized to the farthest
                  // corner (164dp = .82 of the 200dp short side).
                  child: Align(
                    alignment: const Alignment(0, 0.3),
                    child: Container(
                      width: 260,
                      height: 200,
                      decoration: ShapeDecoration(
                        shape: const OvalBorder(),
                        gradient: RadialGradient(
                          radius: .82,
                          colors: [
                            tile.card.withValues(alpha: .9),
                            tile.card.withValues(alpha: 0),
                          ],
                          stops: const [0, .7],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: _hasAnimation ? 8 : 30,
                  right: _hasAnimation ? 8 : 30,
                  top: _hasAnimation ? 8 : 18,
                  bottom: _hasAnimation ? 64 : 70,
                  child: art,
                ),
                Positioned(
                  left: 18,
                  right: 18,
                  bottom: 16,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              widget.exerciseName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: text.titleLarge?.copyWith(
                                color: tile.ink,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if (animated)
                            Semantics(
                              container: true,
                              child: PvIconCircle(
                                icon: _playing
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                semanticLabel: _playing ? 'Pause' : 'Play',
                                size: 46,
                                background: c.primary,
                                foreground: c.onPrimary,
                                onPressed: _togglePlay,
                              ),
                            ),
                        ],
                      ),
                      if (animated && !_hasAnimation) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            // Start bar stays filled; the end bar fills on
                            // the end pose (Player.dc.html barA / barB).
                            _bar(active: true, on: tile.primary),
                            const SizedBox(width: 6),
                            _bar(active: _showEnd, on: tile.primary),
                            const SizedBox(width: 12),
                            Text(
                              _showEnd ? 'End pose' : 'Start pose',
                              style: text.labelSmall?.copyWith(
                                color: tile.muted,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Player.dc.html: 46dp pill, 1.5dp soft border, 18dp icon, 14 w700.
  Widget _youTubeButton(LockoutColors c, TextTheme text) {
    final shape = StadiumBorder(
      side: BorderSide(color: Color.lerp(c.primary, c.card, .7)!, width: 1.5),
    );
    return Semantics(
      container: true,
      button: true,
      label: 'Watch a real video on YouTube',
      excludeSemantics: true,
      child: PvPressScale(
        child: Material(
          color: c.card.withValues(alpha: 0),
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _openYouTube,
            customBorder: shape,
            child: SizedBox(
              height: 48,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.smart_display_outlined, size: 18, color: c.ink),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Watch a real video on YouTube',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.labelLarge?.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: c.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bar({required bool active, required Color on}) => Expanded(
    child: Container(
      height: 5,
      decoration: BoxDecoration(
        color: active ? on : on.withValues(alpha: .25),
        borderRadius: BorderRadius.circular(3),
      ),
    ),
  );

  String get _mapLabel {
    final view = _media.showsBack ? 'Back' : 'Front';
    final main = _regionList(_media.primary);
    final also = _regionList(_media.secondary);
    if (main.isEmpty) return '$view body map';
    return '$view body map: ${main.toLowerCase()} highlighted'
        '${also.isEmpty ? '' : ', ${also.toLowerCase()} secondary'}';
  }

  Widget _muscleCard(LockoutColors c, TextTheme text) {
    final main = _regionList(_media.primary);
    final also = _regionList(_media.secondary);
    final targets = _targets;

    Widget legend(String label, String value, Color dot, FontWeight weight) =>
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: text.labelMedium?.copyWith(fontSize: 12, color: c.muted),
            ),
            const SizedBox(height: 2),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: dot,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    value,
                    style: text.titleSmall?.copyWith(
                      color: c.ink,
                      fontWeight: weight,
                      fontSize: weight == FontWeight.w800 ? 15 : 14,
                    ),
                  ),
                ),
              ],
            ),
          ],
        );

    return PvCard(
      radius: 24,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          PvMuscleMap(
            primary: _media.primary,
            secondary: _media.secondary,
            view: _media.showsBack ? MuscleView.back : MuscleView.front,
            width: 76,
            semanticLabel: _mapLabel,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (main.isNotEmpty)
                  legend('Main muscle', main, c.warm, FontWeight.w800),
                if (also.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  legend(
                    'Also works',
                    also,
                    Color.lerp(c.warm, c.card, .55)!,
                    FontWeight.w700,
                  ),
                ],
                if (targets.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    targets,
                    style: text.labelLarge?.copyWith(
                      fontSize: 13,
                      color: c.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepsCard(LockoutColors c, TextTheme text) {
    return PvCard(
      radius: 24,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < _media.steps.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.primarySoft,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${i + 1}',
                    style: text.labelSmall?.copyWith(
                      color: c.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _media.steps[i],
                    style: text.bodyMedium?.copyWith(
                      fontSize: 13,
                      height: 1.45,
                      fontWeight: FontWeight.w500,
                      color: c.ink,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
