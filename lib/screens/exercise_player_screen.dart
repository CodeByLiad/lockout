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
  return [
    names.first,
    ...names.skip(1).map((n) => n.toLowerCase()),
  ].join(', ');
}

/// The URL the YouTube button opens: the pinned link when it is usable,
/// otherwise the catalog search on the full YouTube site.
Uri playerVideoUri(String exerciseName, {String videoUrl = ''}) {
  final pinned = videoUrl.trim().isEmpty ? null : pinnedVideoUri(videoUrl);
  return pinned ?? searchVideoUri(exerciseName).replace(host: 'www.youtube.com');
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

  late final ExerciseMediaInfo _media =
      ExerciseMedia.forName(widget.exerciseName);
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
    final shouldRun = _media.hasDrawing && _playing && !_reduced;
    if (shouldRun && _timer == null) {
      _timer = Timer.periodic(_frame, (_) {
        if (mounted) setState(() => _showEnd = !_showEnd);
      });
    } else if (!shouldRun) {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _togglePlay() {
    setState(() => _playing = !_playing);
    _syncTimer();
  }

  Future<void> _openYouTube() async {
    final uri = playerVideoUri(widget.exerciseName, videoUrl: widget.videoUrl);
    var opened = false;
    try {
      opened = await (widget.externalLauncher?.call(uri) ??
          launchUrl(uri, mode: LaunchMode.externalApplication));
    } catch (_) {
      opened = false;
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't open YouTube.")),
      );
    }
  }

  String get _caption {
    final lib = ExerciseLibrary.findByName(widget.exerciseName);
    if (lib == null) return '';
    return [lib.muscleGroup, lib.equipment]
        .where((s) => s.trim().isNotEmpty)
        .join(' · ');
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
                    style: text.labelLarge?.copyWith(color: c.muted),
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
            const SizedBox(height: 16),
            PvPillButton(
              label: 'Watch a real video on YouTube',
              icon: Icons.smart_display_outlined,
              tone: PvPillTone.outline,
              expand: true,
              height: 48,
              onPressed: _openYouTube,
            ),
            const SizedBox(height: 12),
            Text(
              [
                if (_media.hasDrawing) 'Illustrations: Everkinetic, CC BY-SA 4.0',
                'Muscle map: react-body-highlighter, MIT',
              ].join(' · '),
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: c.muted),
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
          color: tile.tileLilac,
          colorBlendMode: BlendMode.multiply,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        );

    final Widget art;
    if (!hasDrawing) {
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

    final animated = hasDrawing && !_reduced;
    return SizedBox(
      height: 300,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(30),
        child: DecoratedBox(
          decoration: BoxDecoration(color: tile.tileLilac),
          child: Stack(
            children: [
              Positioned.fill(
                child: Align(
                  alignment: const Alignment(0, 0.1),
                  child: Container(
                    width: 260,
                    height: 200,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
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
                left: 30,
                right: 30,
                top: 18,
                bottom: 78,
                child: art,
              ),
              Positioned(
                left: 18,
                right: 18,
                bottom: 14,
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
                            background: tile.ink,
                            foreground: tile.card,
                            onPressed: _togglePlay,
                            ),
                          ),
                      ],
                    ),
                    if (animated) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          _bar(active: !_showEnd, on: tile.ink, off: tile.card),
                          const SizedBox(width: 6),
                          _bar(active: _showEnd, on: tile.ink, off: tile.card),
                          const SizedBox(width: 8),
                          Text(
                            _showEnd ? 'End pose' : 'Start pose',
                            style: text.labelSmall?.copyWith(color: tile.muted),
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
    );
  }

  Widget _bar({required bool active, required Color on, required Color off}) =>
      Expanded(
        child: Container(
          height: 5,
          decoration: BoxDecoration(
            color: active ? on : off.withValues(alpha: .7),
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
            Text(label, style: text.labelMedium?.copyWith(color: c.muted)),
            const SizedBox(height: 2),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration:
                        BoxDecoration(color: dot, shape: BoxShape.circle),
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    value,
                    style: text.titleSmall
                        ?.copyWith(color: c.ink, fontWeight: weight),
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
                  legend('Also works', also,
                      Color.lerp(c.warm, c.card, .55)!, FontWeight.w700),
                ],
                if (targets.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    targets,
                    style: text.labelLarge?.copyWith(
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
                    style: text.bodyMedium?.copyWith(color: c.ink),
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
