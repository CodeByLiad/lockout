import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/models.dart';
import '../services/database_service.dart';
import '../services/display_units.dart';
import '../services/goal_service.dart';
import '../theme/lockout_colors.dart';
import '../widgets/pv/pv.dart';
import 'body_tab.dart';
import 'log_tab.dart';
import 'profile_setup_screen.dart';

enum ProgressSegment { weight, history }

/// A lift whose best weight in the selected range beats every earlier one.
class _PersonalBest {
  const _PersonalBest(this.exercise, this.weightKg, this.reps, this.gainKg);
  final String exercise;
  final double weightKg;
  final int reps;
  final double gainKg;
}

class ProgressTab extends StatefulWidget {
  final ProgressSegment initialSegment;
  final VoidCallback? onOpenSettings;
  final DateTime Function()? clock;
  const ProgressTab({
    super.key,
    this.initialSegment = ProgressSegment.weight,
    this.onOpenSettings,
    this.clock,
  });
  @override
  State<ProgressTab> createState() => ProgressTabState();
}

class ProgressTabState extends State<ProgressTab> {
  static const _weekNames = ['Sat', 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri'];
  static const _weekdayTags = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];

  List<SessionLog> _logs = [];
  List<Map<String, Object?>> _sets = [];
  List<TrainingDay> _planDays = [];
  bool _weekdayPlan = true;
  GoalSnapshot? _goal;
  String _range = 'Week';
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    final db = DatabaseService.instance;
    final logs = await db.getSessionLogs();
    final goal = await GoalService.instance.snapshot();
    final raw = await db.database;
    final sets = await raw.rawQuery('''
      SELECT sl.exercise_name AS name, sl.weight_kg AS weight, sl.reps AS reps,
             s.date_str AS date
      FROM set_logs sl JOIN session_logs s ON s.id = sl.session_id
      WHERE sl.is_completed = 1 AND s.status = 'completed'
    ''');
    final active = await db.getActiveRoutine();
    var days = <TrainingDay>[];
    var weekdayPlan = true;
    if (active != null) {
      final routine = Routine.fromMap(active);
      weekdayPlan = routine.schedulingMode == SchedulingMode.weekday;
      days = (await db.getDaysForRoutine(routine.id))
          .map(TrainingDay.fromMap)
          .toList();
    }
    if (!mounted) return;
    setState(() {
      _logs = logs.map(SessionLog.fromMap).toList();
      _sets = sets;
      _planDays = days;
      _weekdayPlan = weekdayPlan;
      _goal = goal;
      _loaded = true;
    });
  }

  Future<void> showSegment(ProgressSegment segment) async {
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => switch (segment) {
          ProgressSegment.weight => BodyTab(logOnOpen: true),
          ProgressSegment.history => LogTab(),
        },
      ),
    );
    if (mounted) await reload();
  }

  Future<void> _measurements() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => BodyTab()));
    if (mounted) await reload();
  }

  Future<void> _profile() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (pageContext) => ProfileSetupScreen(
          editing: true,
          onCompleted: () => Navigator.of(pageContext).pop(),
        ),
      ),
    );
    if (mounted) await reload();
  }

  static double _vol(SessionLog l) =>
      l.totalVolumeKg.isFinite ? l.totalVolumeKg : 0;

  /// Volume per bucket, in display order. Week is always Saturday to Friday.
  Map<String, double> _volumeBuckets(
    List<SessionLog> logs,
    DateTime start,
    DateTime today,
  ) {
    final dated = [
      for (final l in logs)
        if (DateTime.tryParse(l.dateStr) case final d?) (d, _vol(l)),
    ];
    if (_range == 'Week') {
      return {
        for (var i = 0; i < 7; i++)
          _weekNames[i]: dated
              .where((e) {
                final day = DateTime(start.year, start.month, start.day + i);
                return e.$1.year == day.year &&
                    e.$1.month == day.month &&
                    e.$1.day == day.day;
              })
              .fold(0.0, (s, e) => s + e.$2),
      };
    }
    if (_range == 'Month') {
      final last = DateTime(today.year, today.month + 1, 0).day;
      return {
        for (var day = 1; day <= last; day += 7)
          '$day–${day + 6 > last ? last : day + 6}': dated
              .where((e) => e.$1.day >= day && e.$1.day < day + 7)
              .fold(0.0, (s, e) => s + e.$2),
      };
    }
    if (dated.isEmpty) return {};
    final earliest = dated.map((e) => e.$1.year).reduce((a, b) => a < b ? a : b);
    return {
      for (var year = earliest; year <= today.year; year++)
        '$year': dated
            .where((e) => e.$1.year == year)
            .fold(0.0, (s, e) => s + e.$2),
    };
  }

  /// "Sat 7 – Fri 13 Nov", with the month on both ends when it changes and
  /// the year on both ends when that changes too.
  String _weekLabel(DateTime start, DateTime end) {
    final firstPattern = start.year != end.year
        ? 'EEE d MMM y'
        : start.month != end.month
        ? 'EEE d MMM'
        : 'EEE d';
    final lastPattern = start.year != end.year ? 'EEE d MMM y' : 'EEE d MMM';
    return '${DateFormat(firstPattern).format(start)} – ${DateFormat(lastPattern).format(end)}';
  }

  Future<void> _pickRange() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final c = LockoutColors.of(sheetContext);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: Text(
                    'Time range',
                    style: _style(sheetContext, 18, FontWeight.w800, c.ink),
                  ),
                ),
                for (final r in const ['Week', 'Month', 'All time'])
                  ListTile(
                    key: ValueKey('progress-range-$r'),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    selected: r == _range,
                    title: Text(r),
                    trailing: r == _range
                        ? Icon(Icons.check_rounded, color: c.primary)
                        : null,
                    onTap: () => Navigator.of(sheetContext).pop(r),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (picked != null && mounted) setState(() => _range = picked);
  }

  /// Planned training days in [today]'s calendar month from the active plan.
  int _plannedThisMonth(DateTime today) {
    final training = _planDays.where((d) => !d.isRestDay).toList();
    if (training.isEmpty) return 0;
    final last = DateTime(today.year, today.month + 1, 0).day;
    if (!_weekdayPlan) {
      return (last * training.length / _planDays.length).round();
    }
    final weekdays = {
      for (final d in training) _weekdayTags.indexOf(d.tag.trim().toLowerCase()) + 1,
    }..remove(0);
    var count = 0;
    for (var day = 1; day <= last; day++) {
      if (weekdays.contains(DateTime(today.year, today.month, day).weekday)) {
        count++;
      }
    }
    return count;
  }

  _PersonalBest? _personalBest(DateTime start, DateTime? end) {
    final before = <String, double>{};
    final inRange = <String, (double, int)>{};
    for (final row in _sets) {
      final date = DateTime.tryParse('${row['date']}');
      final name = '${row['name']}';
      final w = (row['weight'] as num?)?.toDouble() ?? 0;
      final reps = (row['reps'] as num?)?.toInt() ?? 0;
      if (date == null || name.isEmpty || !w.isFinite || w <= 0) continue;
      if (date.isBefore(start)) {
        if (w > (before[name] ?? 0)) before[name] = w;
      } else if (end == null || date.isBefore(end)) {
        final cur = inRange[name];
        if (cur == null || w > cur.$1 || (w == cur.$1 && reps > cur.$2)) {
          inRange[name] = (w, reps);
        }
      }
    }
    _PersonalBest? best;
    inRange.forEach((name, v) {
      final prior = before[name];
      if (prior == null || v.$1 <= prior) return;
      final gain = v.$1 - prior;
      if (best == null || gain > best!.gainKg) {
        best = _PersonalBest(name, v.$1, v.$2, gain);
      }
    });
    return best;
  }

  static String _kg(BuildContext context, double kg) {
    context.dependOnInheritedWidgetOfExactType<DisplayUnitsScope>();
    final v = DisplayUnits.value(kg);
    return '${NumberFormat('#,##0').format(v.isFinite ? v.round() : 0)} ${DisplayUnits.unit}';
  }

  static String _duration(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return h == 0 ? '${m}m' : '${h}h ${m}m';
  }

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    if (!_loaded) {
      return Material(
        color: c.canvas,
        child: const Center(child: CircularProgressIndicator()),
      );
    }
    final text = Theme.of(context).textTheme;
    final today = widget.clock?.call() ?? DateTime.now();
    final start = _range == 'Week'
        ? DateTime(
            today.year,
            today.month,
            today.day - (today.weekday - DateTime.saturday + 7) % 7,
          )
        : _range == 'Month'
        ? DateTime(today.year, today.month, 1)
        : DateTime(1900);
    final weekEnd = DateTime(start.year, start.month, start.day + 7);
    final completed = _logs.where((l) => l.status == 'completed').toList();
    final logs = completed.where((l) {
      final date = DateTime.tryParse(l.dateStr);
      return date != null &&
          !date.isBefore(start) &&
          (_range != 'Week' || date.isBefore(weekEnd));
    }).toList();
    final volume = logs.fold<double>(0, (sum, l) => sum + _vol(l));
    final minutes =
        logs.fold<int>(0, (sum, l) => sum + l.durationSeconds) ~/ 60;
    final burned = logs.fold<double>(
      0,
      (sum, l) => sum + (l.kcalBurned.isFinite ? l.kcalBurned : 0),
    );
    final buckets = _volumeBuckets(logs, start, today);
    final maxVol = buckets.values.fold<double>(0, (a, b) => b > a ? b : a);
    final maxKey = maxVol <= 0
        ? null
        : buckets.entries.firstWhere((e) => e.value == maxVol).key;
    final monthStart = DateTime(today.year, today.month, 1);
    final monthEnd = DateTime(today.year, today.month + 1, 1);
    final doneThisMonth = completed.where((l) {
      final d = DateTime.tryParse(l.dateStr);
      return d != null && !d.isBefore(monthStart) && d.isBefore(monthEnd);
    }).length;
    final planned = _plannedThisMonth(today);
    final pb = _personalBest(start, _range == 'Week' ? weekEnd : null);
    final weight = _goal?.currentWeightKg;
    final caption = _range == 'Week'
        ? 'Volume by day'
        : _range == 'Month'
        ? 'Volume by week'
        : 'Volume by year';
    final subtitle = _range == 'Week'
        ? _weekLabel(start, DateTime(start.year, start.month, start.day + 6))
        : _range == 'Month'
        ? DateFormat('MMMM y').format(today)
        : 'All time';
    final empty = _range == 'Week'
        ? 'No workouts yet this week'
        : _range == 'Month'
        ? 'No workouts yet this month'
        : 'No workouts yet';
    final consistencyFraction = planned == 0 ? 0.0 : doneThisMonth / planned;

    return Material(
      color: c.canvas,
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            20,
            12,
            20,
            PvNavBar.reservedHeight + 16,
          ),
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Progress',
                      style: _style(context, 30, FontWeight.w800, c.ink,
                          letterSpacing: -0.9),
                    ),
                  ),
                ),
                _ShadowCircle(
                  child: PvIconCircle(
                    key: const ValueKey('progress-range'),
                    icon: Icons.calendar_today_outlined,
                    semanticLabel: 'Pick date range, $_range',
                    onPressed: _pickRange,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            PvCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Training volume',
                              style: _style(
                                context,
                                18,
                                FontWeight.w800,
                                c.ink,
                              ),
                            ),
                            Text(
                              subtitle,
                              style: _style(
                                context,
                                12,
                                FontWeight.w600,
                                c.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Color.alphaBlend(
                            c.warm.withValues(alpha: .15),
                            c.card,
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          _kg(context, volume),
                          key: const ValueKey('progress-volume-total'),
                          style: _style(context, 12, FontWeight.w800, c.warm),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: maxKey != null ? 12 + 18 : 12),
                  if (buckets.isNotEmpty)
                    ProgressVolumeBars(
                      semanticLabel:
                          '$caption: ${buckets.entries.map((e) => '${e.key} ${_kg(context, e.value)}').join(', ')}',
                      bubble: maxKey == null ? null : _kg(context, maxVol),
                      bars: [
                        for (final e in buckets.entries)
                          PvBar(
                            label: e.key,
                            fraction: maxVol <= 0 ? 0 : e.value / maxVol,
                            highlight: e.key == maxKey,
                            tooltip: _kg(context, e.value),
                          ),
                      ],
                    ),
                  if (buckets.isEmpty || logs.isEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      empty,
                      textAlign: TextAlign.center,
                      style: _style(context, 12, FontWeight.w600, c.muted),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            DecoratedBox(
              key: const ValueKey('progress-consistency'),
              decoration: BoxDecoration(
                color: c.tileBlue,
                borderRadius: BorderRadius.circular(28),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 16,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Consistency',
                            style: _style(
                              context,
                              13,
                              FontWeight.w700,
                              c.onTile,
                            ),
                          ),
                          Text(
                            planned == 0
                                ? '$doneThisMonth'
                                : '${(consistencyFraction * 100).round()}%',
                            style: _style(
                              context,
                              34,
                              FontWeight.w800,
                              c.onTile,
                              letterSpacing: -1.02,
                            ),
                          ),
                          Text(
                            planned == 0
                                ? '$doneThisMonth ${doneThisMonth == 1 ? 'workout' : 'workouts'} this month'
                                : '$doneThisMonth of $planned planned workouts this month',
                            style: _style(
                              context,
                              12,
                              FontWeight.w600,
                              Color.lerp(c.onTile, c.muted, .5)!,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 92,
                      height: 92,
                      child: Padding(
                        // The artboard ring is r=38 with a 10dp stroke in a
                        // 92dp box, so the stroke's outer edge sits 3dp in.
                        padding: const EdgeInsets.all(3),
                        child: PvRing(
                          fraction: consistencyFraction,
                          size: 86,
                          stroke: 10,
                          color: c.primary,
                          track: c.card,
                          child: Text(
                            planned == 0
                                ? '$doneThisMonth'
                                : '$doneThisMonth/$planned',
                            style: _style(
                              context,
                              14,
                              FontWeight.w800,
                              c.ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (pb != null) ...[
              const SizedBox(height: 14),
              PvCard(
                key: const ValueKey('progress-pb'),
                radius: 24,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: c.tileYellow,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.emoji_events_rounded,
                        size: 20,
                        color: c.onTile,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'New best: ${pb.exercise}',
                            style: _style(
                              context,
                              15,
                              FontWeight.w800,
                              c.ink,
                            ),
                          ),
                          Text(
                            '${DisplayUnits.format(context, pb.weightKg)} × ${pb.reps} — up ${DisplayUnits.format(context, pb.gainKg)} on your previous best',
                            style: _style(
                              context,
                              12,
                              FontWeight.w600,
                              c.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _StatTile(
                    tone: PvTileTone.yellow,
                    icon: Icons.local_fire_department_rounded,
                    iconColor: c.warm,
                    value: NumberFormat('#,##0').format(burned.round()),
                    label: 'kcal burned',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _StatTile(
                    tone: PvTileTone.peach,
                    icon: Icons.schedule_rounded,
                    iconColor: c.ink,
                    value: _duration(minutes),
                    label: 'time training',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const PvSectionHeader(title: 'Body weight'),
            const SizedBox(height: 8),
            PvCard(
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      weight == null
                          ? 'Your first measurement'
                          : DisplayUnits.format(context, weight),
                      style: text.titleLarge?.copyWith(
                        color: c.ink,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  PvPillButton(
                    label: 'Weigh in',
                    icon: Icons.add_rounded,
                    height: 48,
                    onPressed: () => showSegment(ProgressSegment.weight),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const PvSectionHeader(title: 'Explore your progress'),
            const SizedBox(height: 8),
            _LinkRow(
              icon: Icons.history_rounded,
              tint: c.tileBlue,
              title: 'Workout history',
              supporting: 'Your completed sessions and sets',
              onTap: () => showSegment(ProgressSegment.history),
            ),
            _LinkRow(
              icon: Icons.monitor_weight_outlined,
              tint: c.tilePeach,
              title: 'Measurements',
              supporting: 'Body weight and waist history',
              onTap: _measurements,
            ),
            _LinkRow(
              icon: Icons.flag_outlined,
              tint: c.tileLilac,
              title: 'Profile & goals',
              supporting: 'Your targets and personal plan',
              onTap: _profile,
            ),
          ],
        ),
      ),
    );
  }
}

/// Artboard type: a fixed px size and weight on the body font.
TextStyle _style(
  BuildContext context,
  double size,
  FontWeight weight,
  Color color, {
  double letterSpacing = 0,
}) =>
    (Theme.of(context).textTheme.bodyMedium ?? const TextStyle()).copyWith(
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: letterSpacing,
      height: 1.25,
    );

/// The artboard's 44dp header circle carries the card shadow.
class _ShadowCircle extends StatelessWidget {
  const _ShadowCircle({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    return Stack(
      alignment: Alignment.center,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: c.shadow),
          child: const SizedBox(width: 44, height: 44),
        ),
        child,
      ],
    );
  }
}

/// Training volume bars from the Progress artboard: 120dp tracks, 30dp wide,
/// a small dot at the top of each track, and an ink bubble with the value
/// above the highlighted (highest) bar.
class ProgressVolumeBars extends StatelessWidget {
  const ProgressVolumeBars({
    super.key,
    required this.bars,
    required this.semanticLabel,
    this.bubble,
    this.height = 120,
    this.barWidth = 30,
  });

  final List<PvBar> bars;
  final String semanticLabel;
  final String? bubble;
  final double height;
  final double barWidth;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    return Semantics(
      label: semanticLabel,
      container: true,
      child: ExcludeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < bars.length; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(child: _barColumn(context, c, bars[i])),
            ],
          ],
        ),
      ),
    );
  }

  Widget _barColumn(BuildContext context, LockoutColors c, PvBar bar) {
    return LayoutBuilder(
      builder: (context, box) {
        final width = barWidth < box.maxWidth
            ? barWidth
            : box.maxWidth.clamp(4.0, barWidth);
        final f = bar.fraction.isFinite ? bar.fraction.clamp(0.0, 1.0) : 0.0;
        final fill = bar.highlight ? c.warm : c.primary;
        final radius = BorderRadius.circular(width / 2);
        Widget track = ClipRRect(
          borderRadius: radius,
          child: Container(
            width: width,
            height: height,
            color: c.track,
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: (height - 6) * f,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: bar.faded ? fill.withValues(alpha: .3) : fill,
                      borderRadius: radius,
                    ),
                  ),
                ),
                Positioned(
                  top: 6,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: bar.highlight
                            ? c.card
                            : Color.alphaBlend(
                                c.primary.withValues(alpha: .2),
                                c.track,
                              ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        if (bar.tooltip != null) {
          track = Tooltip(message: bar.tooltip!, child: track);
        }
        return Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                track,
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    bar.label,
                    maxLines: 1,
                    style: _style(
                      context,
                      11,
                      FontWeight.w700,
                      bar.highlight ? c.warm : c.muted,
                    ),
                  ),
                ),
              ],
            ),
            if (bar.highlight && bubble != null)
              Positioned(
                top: -30,
                child: Container(
                  key: const ValueKey('progress-best-bubble'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: c.ink,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    bubble!,
                    maxLines: 1,
                    softWrap: false,
                    style: _style(context, 11, FontWeight.w800, c.card),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.tone,
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.label,
  });

  final PvTileTone tone;
  final IconData icon;
  final Color iconColor;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    return PvTile(
      tone: tone,
      radius: 24,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: c.card, shape: BoxShape.circle),
              child: Icon(icon, size: 16, color: iconColor),
            ),
          ),
          Text(value, style: _style(context, 22, FontWeight.w800, c.onTile)),
          Text(
            label,
            style: _style(
              context,
              12,
              FontWeight.w600,
              c.onTile.withValues(alpha: .8),
            ),
          ),
        ],
      ),
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.icon,
    required this.tint,
    required this.title,
    required this.supporting,
    required this.onTap,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String supporting;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PvCard(
        radius: 22,
        padding: const EdgeInsets.all(12),
        onTap: onTap,
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: tint,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, color: c.onTile),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: text.titleSmall?.copyWith(
                      color: c.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    supporting,
                    style: text.bodySmall?.copyWith(color: c.muted),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: c.muted),
          ],
        ),
      ),
    );
  }
}
