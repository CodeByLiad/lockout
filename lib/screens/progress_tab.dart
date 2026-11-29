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

  String _weekLabel(DateTime start, DateTime end) {
    final firstPattern = start.year != end.year
        ? 'd MMM y'
        : start.month != end.month
        ? 'd MMM'
        : 'd';
    return 'This week · ${DateFormat(firstPattern).format(start)}–${DateFormat('d MMM y').format(end)}';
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
                      style: text.headlineLarge?.copyWith(
                        color: c.ink,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                if (widget.onOpenSettings != null)
                  PvIconCircle(
                    key: const ValueKey('open-settings'),
                    icon: Icons.settings_outlined,
                    semanticLabel: 'Settings',
                    onPressed: widget.onOpenSettings,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            PvSegmented<String>(
              label: 'Time range',
              options: const [
                ('Week', 'Week'),
                ('Month', 'Month'),
                ('All time', 'All time'),
              ],
              selected: _range,
              onChanged: (v) => setState(() => _range = v),
            ),
            const SizedBox(height: 16),
            PvCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Training volume',
                    style: text.titleMedium?.copyWith(
                      color: c.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (_range == 'Week')
                    Text(
                      _weekLabel(
                        start,
                        DateTime(start.year, start.month, start.day + 6),
                      ),
                      style: text.bodySmall?.copyWith(color: c.muted),
                    ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: c.tilePeach,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          DisplayUnits.format(context, volume, decimals: 0),
                          style: text.titleSmall?.copyWith(
                            color: c.warm,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        '${logs.length} ${logs.length == 1 ? 'workout' : 'workouts'}',
                        style: text.bodyMedium?.copyWith(color: c.muted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (maxKey != null) ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        key: const ValueKey('progress-best-bubble'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: c.ink,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$maxKey · ${DisplayUnits.format(context, maxVol, decimals: 0)}',
                          style: text.labelMedium?.copyWith(color: c.card),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (buckets.isEmpty || logs.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'No workouts in this period',
                        style: text.bodyMedium?.copyWith(color: c.muted),
                      ),
                    ),
                  if (buckets.isNotEmpty)
                    PvCapsuleBars(
                      height: 120,
                      barWidth: buckets.length > 7 ? 22 : 30,
                      semanticLabel:
                          '$caption: ${buckets.entries.map((e) => '${e.key} ${DisplayUnits.format(context, e.value, decimals: 0)}').join(', ')}',
                      bars: [
                        for (final e in buckets.entries)
                          PvBar(
                            label: e.key,
                            fraction: maxVol <= 0 ? 0 : e.value / maxVol,
                            highlight: e.key == maxKey,
                            tooltip: DisplayUnits.format(
                              context,
                              e.value,
                              decimals: 0,
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: 8),
                  Text(caption, style: text.bodySmall?.copyWith(color: c.muted)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            PvTile(
              key: const ValueKey('progress-consistency'),
              tone: PvTileTone.blue,
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Consistency', style: text.titleSmall),
                        Text(
                          planned == 0
                              ? '$doneThisMonth'
                              : '${(doneThisMonth / planned * 100).round()}%',
                          style: text.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          planned == 0
                              ? '$doneThisMonth ${doneThisMonth == 1 ? 'workout' : 'workouts'} this month'
                              : '$doneThisMonth of $planned planned workouts this month',
                          style: text.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  PvRing(
                    fraction: planned == 0 ? 0 : doneThisMonth / planned,
                    size: 72,
                    stroke: 8,
                    child: Text(
                      planned == 0 ? '$doneThisMonth' : '$doneThisMonth/$planned',
                      style: text.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (pb != null) ...[
              const SizedBox(height: 12),
              PvCard(
                key: const ValueKey('progress-pb'),
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: c.tileYellow,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(Icons.emoji_events_outlined, color: c.onTile),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'New best: ${pb.exercise}',
                            style: text.titleSmall?.copyWith(
                              color: c.ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '${DisplayUnits.format(context, pb.weightKg)} × ${pb.reps} — up ${DisplayUnits.format(context, pb.gainKg)}',
                            style: text.bodySmall?.copyWith(color: c.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _StatTile(
                    tone: PvTileTone.yellow,
                    value: burned <= 0 ? '0' : '~${burned.round()}',
                    label: 'kcal burned',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _StatTile(
                    tone: PvTileTone.peach,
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

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.tone,
    required this.value,
    required this.label,
  });

  final PvTileTone tone;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return PvTile(
      tone: tone,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          Text(label, style: text.bodySmall),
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
