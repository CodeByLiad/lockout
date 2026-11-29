import 'dart:async';
import 'package:flutter/material.dart';
import 'dart:ui' as ui;
import 'package:intl/intl.dart' show NumberFormat;
import '../services/display_units.dart';

import 'progress_tab.dart' show ProgressSegment;
import '../theme/lockout_shapes.dart';
import '../theme/lockout_theme.dart';
import '../models/models.dart';
import '../services/burn_service.dart';
import '../services/database_service.dart';
import '../services/energy_estimator.dart';
import '../services/goal_service.dart';
import '../services/numeric_guard.dart';
import '../services/schedule_service.dart';
import '../widgets/house/nv_exercise_picker.dart';
import '../widgets/house/nv_button.dart';
import '../widgets/house/nv_expressive.dart';
import '../widgets/house/nv_grouped_list.dart';
import '../widgets/house/nv_dialog.dart';
import '../widgets/house/nv_sheet.dart';
import 'exercise_player_screen.dart';
import '../theme/lockout_colors.dart';
import '../widgets/pv/pv.dart';

/// One set inside a running session.
class _LiveSet {
  double weightKg;
  int reps;
  bool completed = false;

  _LiveSet({required this.weightKg, required this.reps});
}

/// One exercise inside a running session, seeded from the routine's target.
class _LiveExercise {
  final String exerciseId; // '' when added ad-hoc mid-session
  final String name;
  final String videoUrl;
  final int restSeconds;
  final String targetLabel;
  final String muscleGroup;
  final int targetSets;
  final int repsMin;
  final int repsMax;
  final List<_LiveSet> sets;

  /// Completed sets from the last time this exercise was trained.
  String lastPerformance = '';

  _LiveExercise({
    required this.exerciseId,
    required this.name,
    required this.videoUrl,
    required this.restSeconds,
    required this.targetLabel,
    required this.sets,
    this.muscleGroup = '',
    this.targetSets = 0,
    this.repsMin = 0,
    this.repsMax = 0,
  });

  int get completedCount => sets.where((s) => s.completed).length;

  double get volumeKg => sets
      .where((s) => s.completed)
      .fold(0.0, (sum, s) => sum + s.weightKg * s.reps);
}

/// Everything Today's "numbers" rows need, resolved by the screen.
///
/// Nulls are meaningful: they mean "not on record", and a row renders a
/// prompt instead of a number. A zero would be a lie.
///
/// Local to this screen rather than `_TodaySummary`: `home_hub.dart` was
/// written for the previous design, and a rebuilt screen composes from
/// `lib/widgets/house/` and the theme only.
class _TodaySummary {
  final int kcalEaten;

  /// The daily calorie target. Nullable so a widget test can exercise the
  /// "no target set" prompt with no database.
  final int? kcalTarget;

  final double? weightKg;
  final double? weightDeltaKg;

  /// Total estimated kcal burned today. Null means no session was logged
  /// today at all. A non-null value of zero or less means a session *was*
  /// logged but no estimate could be made for it, which reads as "estimate
  /// unavailable" rather than denying the session happened.
  final double? burnedTodayKcal;

  /// The goal weight. Null when no goal is configured, in which case the
  /// weight row states the weight without inventing a gap.
  final double? targetWeightKg;

  final double proteinEatenG;

  /// Null until a nutrition plan exists to derive one from.
  final int? proteinTargetG;

  /// Recent weights, oldest first, for the trend line. Fewer than two points
  /// cannot make a line.
  final List<double> weightSeries;

  const _TodaySummary({
    required this.kcalEaten,
    required this.kcalTarget,
    required this.weightKg,
    required this.weightDeltaKg,
    required this.burnedTodayKcal,
    this.targetWeightKg,
    this.proteinEatenG = 0,
    this.proteinTargetG,
    this.weightSeries = const [],
  });
}

/// Each quick action's fixed shape (deviation D13), assigned once here so
/// the same action wears the same shape on every screen.
///
/// No cookie (those are D5's registers, for subject-scale elements only) and
/// no circle (every tile morphs to it when pressed).
@visibleForTesting
const Map<String, LockoutShape> quickActionShapes = {
  'Log food': LockoutShape.bun,
  'Weigh in': LockoutShape.pentagon,
  'Workout': LockoutShape.gem,
  'History': LockoutShape.arch,
  'Custom': LockoutShape.clover4Leaf,
  'Streak': LockoutShape.sunny,
  'Plan': LockoutShape.diamond,
  'Exercises': LockoutShape.slanted,
};

class TodayTab extends StatefulWidget {
  /// Switches tabs by id — 'routines', 'food', 'body', 'log'. Supplied by
  /// MainScreen; null in tests that pump this tab on its own.
  /// Switches tabs by id.
  ///
  /// [segment] is meaningful only for `'progress'`, which hosts both the
  /// weight view and the session history behind one tab id — "Weigh in" and
  /// "History" must not open the same half.
  final void Function(String tabId, {ProgressSegment? segment})? onNavigate;

  /// Whether the Food tab is currently reachable. When false, the hub must
  /// not offer a tap target that silently does nothing.
  final bool foodTabEnabled;
  final VoidCallback? onOpenSettings;
  final ValueChanged<bool>? onSessionChanged;
  final bool presentSessionAsRoute;

  /// The wall clock every live-session reading goes through.
  ///
  /// Injectable for one case the ticker cannot reach on its own: Android
  /// freezes a cached app mid-workout, so the process gets no timer
  /// callbacks for minutes and then resumes with real time having moved.
  /// A test can reproduce that exactly — advance this clock without
  /// advancing the ticker — which is the only way to tell a self-correcting
  /// clock apart from a tick-counted one. `DateTime.now` in production, and
  /// nothing outside `lib/screens/today_tab.dart` passes it.
  final DateTime Function() clock;

  // Non-const constructor: see "Why some constructors in this app are
  // not const" at the top of lib/widgets/day_block.dart.
  // ignore: prefer_const_constructors_in_immutables
  TodayTab({
    super.key,
    this.onNavigate,
    this.foodTabEnabled = true,
    this.onOpenSettings,
    this.onSessionChanged,
    this.presentSessionAsRoute = false,
    this.clock = DateTime.now,
  });

  @override
  State<TodayTab> createState() => TodayTabState();
}

class TodayTabState extends State<TodayTab> {
  final _sessionRevision = ValueNotifier<int>(0);
  Route<void>? _workoutRoute;
  bool _openingSession = false;

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    if (_workoutRoute != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _sessionRevision.value++;
      });
    }
  }

  Future<void> resumeSession() async {
    if (!_sessionActive || !mounted || _workoutRoute != null) return;
    final route = MaterialPageRoute<void>(
      builder: (routeContext) => ValueListenableBuilder<int>(
        valueListenable: _sessionRevision,
        builder: (_, revision, child) => Scaffold(
          backgroundColor: LockoutColors.of(routeContext).canvas,
          body: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: _buildActiveSession(),
            ),
          ),
          bottomNavigationBar: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(LockoutTheme.cardPadding),
                  child: _workoutActions(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    _workoutRoute = route;
    await Navigator.of(context).push(route);
    _workoutRoute = null;
    if (mounted) setState(() {});
  }

  ScheduledDay? _scheduled;
  Routine? _activeRoutine;
  bool _planHasDays = false;
  List<TrainingDay> _days = const [];

  /// The 'profile_name' setting; empty greets with "Hi there".
  String _profileName = '';
  ScheduledDay? _sessionScheduled;
  List<SessionLog> _recentSessions = [];
  bool _sessionSaving = false;
  bool _confirmingFinish = false;

  /// Up-next exercises the user opened to log out of order.
  final Set<int> _openUpNext = {};
  bool _isLoading = true;

  /// Settings > Nutrition: whether workout burn widens today's food budget.
  bool _countBurn = true;
  _TodaySummary _summary = const _TodaySummary(
    kcalEaten: 0,
    kcalTarget: null,
    weightKg: null,
    weightDeltaKg: null,
    burnedTodayKcal: null,
  );

  bool _sessionActive = false;
  DateTime? _startedAt;
  String _sessionTitle = '';
  List<_LiveExercise> _liveExercises = [];

  int _elapsedSeconds = 0;

  /// Seconds still to rest. Derived from [_restEndsAt] by `_syncRest`, never
  /// counted down; it is a field only because the label and the bar both
  /// read it on every build.
  int _restSeconds = 0;

  /// When the running rest ends, in wall-clock time.
  ///
  /// The countdown's single source of truth, the way `_startedAt` is the
  /// elapsed clock's. The +/-15s controls move this, not the counter.
  DateTime? _restEndsAt;

  /// The rest duration `_beginRest` was called with, kept so `_buildRestBar`
  /// can paint a remaining-time progress bar. Moves with the +/-15s controls
  /// so the bar's denominator never goes stale.
  int _restTotalSeconds = 0;
  bool _restRunning = false;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _sessionRevision.dispose();
    super.dispose();
  }

  /// The session's wall clock. See `TodayTab.clock`.
  DateTime _now() => widget.clock();

  /// Called by MainScreen when the user returns to this tab, so a routine
  /// edited on the Routines tab, or a log entered on another tab, shows up
  /// here without an app restart.
  ///
  /// `_isLoading` only clears once both loads resolve. Clearing it after
  /// just the schedule load let the hub render its "not on record" prompts
  /// — `SET A GOAL`, `LOG A WEIGHT`, `NO SESSION YET` — for a frame or more
  /// even when the summary data exists but simply hasn't arrived yet, which
  /// reads as a lie rather than a loading state.
  Future<void> reload() async {
    await _loadSchedule();
    await _loadSummary();
    if (!mounted) return;
    setState(() => _isLoading = false);
  }

  Future<void> _loadSchedule() async {
    final resolved = await ScheduleService.resolveToday();
    final db = DatabaseService.instance;
    final active = await db.getActiveRoutine();
    final days = active == null
        ? const []
        : await db.getDaysForRoutine(active['id'] as String);
    final profileName = await db.getSetting('profile_name');
    if (!mounted) return;
    setState(() {
      _profileName = profileName;
      _days = days.map((d) => TrainingDay.fromMap(d)).toList();
      _scheduled = resolved;
      _activeRoutine = active == null ? null : Routine.fromMap(active);
      _planHasDays = days.isNotEmpty;
    });
  }

  /// Resolves everything the hub shows. Every value can legitimately be
  /// unknown, and the hub renders a prompt for a null rather than a zero.
  Future<void> _loadSummary() async {
    final today = ScheduleService.dateKey(DateTime.now());
    final db = DatabaseService.instance;

    final foodRows = await db.getFoodLogsForDate(today);
    final eaten = foodRows.fold<int>(
      0,
      (sum, row) => sum + (NumericGuard.readInt(row['kcal']) ?? 0),
    );
    // Guarded like the kcal sum above: a hand-edited backup can put a
    // non-numeric protein_g in the table, and an unguarded fold would put a
    // NaN straight into a progress bar.
    final proteinEaten = foodRows.fold<double>(
      0.0,
      (sum, row) => sum + (NumericGuard.read(row['protein_g']) ?? 0.0),
    );

    // snapshot() already fetches body logs for currentWeightKg and resolves
    // the shared calorie target (Ruling A); reuse both instead of a second
    // getBodyLogs() call or re-deriving the target here.
    final snapshot = await GoalService.instance.snapshot();
    final delta = GoalService.weightDeltaKg(snapshot.bodyLogs);

    final sessionRows = await db.getSessionLogsForDate(today);
    final recentRows = await db.getSessionLogs();
    // Null means "no session logged today" — the honest NO SESSION YET case.
    // A session that *was* logged but couldn't be estimated (no bodyweight
    // on record) sums to 0.0, which is a real, different state: the row
    // must not claim there was no session at all. See `HomeHub._burnValue`.
    final countBurn = await BurnService.countsInBudget();
    final burnedToday = sessionRows.isEmpty
        ? null
        : sessionRows.fold<double>(
            0.0,
            (sum, r) => sum + (NumericGuard.read(r['kcal_burned']) ?? 0.0),
          );

    if (!mounted) return;
    setState(() {
      _countBurn = countBurn;
      _recentSessions = recentRows
          .map(SessionLog.fromMap)
          .where((s) => s.status == 'completed')
          .toList();
      _summary = _TodaySummary(
        kcalEaten: eaten,
        kcalTarget: snapshot.calorieTarget,
        weightKg: snapshot.currentWeightKg,
        weightDeltaKg: delta,
        burnedTodayKcal: burnedToday,
        // A target weight of 0 means "not configured" in the stored profile,
        // so it maps to null rather than a goal of zero kilos.
        targetWeightKg: snapshot.profile.targetWeightKg > 0
            ? snapshot.profile.targetWeightKg
            : null,
        proteinEatenG: proteinEaten,
        proteinTargetG: snapshot.nutrition?.proteinG,
        weightSeries: _weightSeries(snapshot.bodyLogs),
      );
    });
  }

  /// The last few weigh-ins, oldest first, for the trend line.
  ///
  /// Capped because the card draws a fixed-width sparkline: past a couple of
  /// dozen points the line stops reading as a direction and starts reading as
  /// noise. Unreadable rows are dropped rather than defaulted — a 0.0 would
  /// put a false cliff in the trend.
  static List<double> _weightSeries(List<Map<String, dynamic>> bodyLogs) {
    final weights = <double>[];
    for (final row in bodyLogs) {
      final w = NumericGuard.read(row['weight_kg']);
      if (w != null && w > 0) weights.add(w);
    }
    final recent = weights.length > 30 ? weights.sublist(0, 30) : weights;
    // getBodyLogs returns newest first; a trend line reads oldest to newest.
    return recent.reversed.toList();
  }

  // --- SESSION LIFECYCLE ---

  /// Starts today's scheduled session.
  ///
  /// Public so the Workout tab's featured-day card can start the session the
  /// user is looking at, rather than sending them to Home to press a second
  /// button. `MainScreen` owns the wiring; this stays the only implementation.
  Future<void> startScheduledSession() => _startScheduledSession();
  Future<void> startDay(ScheduledDay day) async {
    if (_sessionActive) {
      await resumeSession();
      return;
    }
    _scheduled = day;
    await _startScheduledSession();
  }

  Future<void> _startScheduledSession() async {
    if (_sessionActive) {
      await resumeSession();
      return;
    }
    final sched = _scheduled;
    if (sched == null || sched.day.isRestDay || sched.exercises.isEmpty) return;

    final live = <_LiveExercise>[];
    for (final ex in sched.exercises) {
      live.add(
        _LiveExercise(
          exerciseId: ex.id,
          name: ex.name,
          videoUrl: ex.videoUrl,
          restSeconds: ex.restDefaultS,
          targetLabel: ex.targetLabel,
          muscleGroup: ex.muscleGroup,
          targetSets: ex.targetSets,
          repsMin: ex.targetRepsMin,
          repsMax: ex.targetRepsMax,
          sets: List.generate(
            ex.targetSets,
            (_) =>
                _LiveSet(weightKg: ex.targetWeightKg, reps: ex.targetRepsMax),
          ),
        ),
      );
    }

    await _beginSession(sched.day.name, live, origin: sched);
  }

  Future<void> _startCustomSession() async {
    if (_sessionActive || _openingSession) {
      await resumeSession();
      return;
    }
    await _beginSession('Custom session', []);
  }

  Future<void> _beginSession(
    String title,
    List<_LiveExercise> exercises, {
    ScheduledDay? origin,
  }) async {
    if (_openingSession || _sessionActive) return;
    _openingSession = true;
    try {
      for (final e in exercises) {
        e.lastPerformance = await _fetchLastPerformance(e.name);
      }
    } catch (_) {
      // A missing history read must not prevent an offline workout.
      for (final e in exercises) {
        e.lastPerformance = 'Previous performance unavailable';
      }
    } finally {
      _openingSession = false;
    }
    if (!mounted) return;

    setState(() {
      _sessionActive = true;
      _sessionScheduled = origin;
      _sessionTitle = title;
      _liveExercises = exercises;
      _startedAt = _now();
      _elapsedSeconds = 0;
      _restSeconds = 0;
      _restEndsAt = null;
      _restTotalSeconds = 0;
      _restRunning = false;
    });
    _startTicker();
    widget.onSessionChanged?.call(true);
    if (widget.presentSessionAsRoute) {
      unawaited(resumeSession());
    }
  }

  Future<String> _fetchLastPerformance(String exerciseName) async {
    final rows = await DatabaseService.instance.getLastPerformance(
      exerciseName,
    );
    if (rows.isEmpty) return '';
    final sets = rows.map(SetLog.fromMap).toList();
    final reps = sets.map((s) => s.reps).join(',');
    final weight = sets.first.weightKg;
    return '${weight.toStringAsFixed(weight % 1 == 0 ? 0 : 1)}kg x $reps';
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        if (_startedAt != null) {
          _elapsedSeconds = _now().difference(_startedAt!).inSeconds;
        }
        if (_restRunning) _syncRest();
      });
    });
  }

  /// Recomputes the rest countdown from [_restEndsAt], exactly the way the
  /// line above recomputes elapsed time from `_startedAt`.
  ///
  /// Decrementing a counter once per tick instead made the two clocks on
  /// this screen disagree the moment the ticker missed a beat — and the case
  /// where it misses is not an edge case, it is Android freezing a cached
  /// app mid-workout. On resume elapsed snapped back to the truth and rest
  /// did not: a 90s rest still read 60s after three real minutes.
  ///
  /// Call inside `setState`.
  void _syncRest() {
    final endsAt = _restEndsAt;
    if (endsAt == null) {
      _restSeconds = 0;
      _restRunning = false;
      return;
    }
    final msLeft = endsAt.difference(_now()).inMilliseconds;
    if (msLeft <= 0) {
      _restSeconds = 0;
      _restRunning = false;
      _restEndsAt = null;
      return;
    }
    // Rounded up: a tick arriving a few milliseconds late still reads the
    // second it is in. Truncating would skip a number on a slow frame.
    _restSeconds = (msLeft / 1000).ceil();
  }

  void _beginRest(int seconds) {
    setState(() {
      _restEndsAt = _now().add(Duration(seconds: seconds));
      _restTotalSeconds = seconds;
      _restRunning = true;
      _syncRest();
    });
  }

  double get _sessionVolumeKg =>
      _liveExercises.fold(0.0, (sum, e) => sum + e.volumeKg);

  int get _sessionCompletedSets =>
      _liveExercises.fold(0, (sum, e) => sum + e.completedCount);

  int get _sessionTotalSets =>
      _liveExercises.fold(0, (sum, e) => sum + e.sets.length);

  String get _elapsedLabel => _clockLabel(_elapsedSeconds);

  String _clockLabel(int seconds) {
    final elapsed = seconds < 0 ? 0 : seconds;
    final m = (elapsed ~/ 60).toString().padLeft(2, '0');
    final s = (elapsed % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _addExerciseMidSession() async {
    final picked = await showExercisePicker(context);
    if (picked == null || !mounted) return;

    final live = _LiveExercise(
      exerciseId: '',
      name: picked.name,
      videoUrl: '',
      restSeconds: 60,
      targetSets: picked.sets,
      repsMin: picked.repsMin,
      repsMax: picked.repsMax,
      targetLabel: picked.repsMin == picked.repsMax
          ? '${picked.sets}x${picked.repsMin}'
          : '${picked.sets}x${picked.repsMin}-${picked.repsMax}',
      sets: List.generate(
        picked.sets,
        (_) => _LiveSet(weightKg: 0, reps: picked.repsMax),
      ),
    );
    live.lastPerformance = await _fetchLastPerformance(picked.name);

    if (!mounted) return;
    setState(() => _liveExercises.add(live));
  }

  Future<void> _finishSession({DateTime? completedAt}) async {
    if (_sessionSaving) return;
    setState(() => _sessionSaving = true);
    try {
      await _saveSession(completedAt: completedAt);
    } finally {
      if (mounted) setState(() => _sessionSaving = false);
    }
  }

  Future<void> _saveSession({DateTime? completedAt}) async {
    if (_sessionCompletedSets == 0) {
      final discard = await _confirmDiscard();
      if (discard != true) return;
      _endSessionState();
      return;
    }

    final sessionId = DateTime.now().millisecondsSinceEpoch.toString();
    final ended = completedAt ?? _now();
    final started = _startedAt ?? ended;
    final elapsed = ended.difference(started).inSeconds;
    final duration = elapsed < 0 ? 0 : elapsed;
    final sched = _sessionScheduled;

    // Only completed sets are archived — an untouched set is not a data point.
    final sessionSets = <SetLog>[];
    final setRows = <Map<String, dynamic>>[];
    var seq = 0;
    for (final ex in _liveExercises) {
      for (var i = 0; i < ex.sets.length; i++) {
        final s = ex.sets[i];
        if (!s.completed) continue;
        final setLog = SetLog(
          id: '$sessionId-${seq++}',
          sessionExerciseId: ex.exerciseId,
          sessionId: sessionId,
          exerciseName: ex.name,
          setIndex: i + 1,
          weightKg: s.weightKg,
          reps: s.reps,
          isCompleted: true,
        );
        sessionSets.add(setLog);
        setRows.add(setLog.toMap());
      }
    }

    // Bodyweight for the estimate: what the user last logged, else their
    // stated target, else no estimate at all.
    final snapshot = await GoalService.instance.snapshot();
    final bodyweightKg =
        snapshot.currentWeightKg ??
        (snapshot.profile.isConfigured
            ? snapshot.profile.targetWeightKg
            : null);

    final burn = EnergyEstimator.estimate(
      sets: sessionSets,
      dayName: _sessionTitle,
      bodyweightKg: bodyweightKg,
      durationSeconds: duration,
    );

    final session = SessionLog(
      id: sessionId,
      dayName: _sessionTitle,
      dateStr: ScheduleService.dateKey(ended),
      durationSeconds: duration,
      totalVolumeKg: _sessionVolumeKg,
      status: 'completed',
      routineId: sched?.routine.id ?? '',
      dayId: sched?.day.id ?? '',
      totalSets: _sessionCompletedSets,
      kcalBurned: burn ?? 0.0,
    );

    // One transaction, not two writes: a kill between a header insert and
    // its sets leaves a session claiming `totalSets: N` with nothing behind
    // it, which nothing downstream can tell apart from a legitimately
    // detail-free entry. Same argument `deleteSessionLog` and
    // `restoreSessionLog` were given transactions for.
    try {
      await DatabaseService.instance.insertSessionWithSets(
        session.toMap(),
        setRows,
      );
    } catch (_) {
      // Nothing is cleared and the session stays live. This is the one
      // moment the whole workout exists only in this widget's state, so
      // ending the session on a failed write would destroy exactly the data
      // the write failed to keep. Unguarded, the throw escaped this async
      // callback: `_endSessionState` never ran, no snackbar appeared, and in
      // release the user tapped Save and nothing happened at all.
      //
      // `ThemeController.load` guards a write whose loss costs nothing; this
      // one costs a workout, so it is the one that has to say so out loud.
      if (!mounted) return;
      showNvSnackbar(
        context: context,
        message:
            'Session not saved — the write failed. Your sets are still '
            'here; tap Finish to try again.',
      );
      return;
    }

    if (!mounted) return;
    // Refresh BURNED TODAY (and the rest of the summary) so the hub the user
    // lands back on reflects the session just saved, rather than reporting
    // "not on record" about data that was just recorded.
    await _loadSummary();
    if (!mounted) return;
    _endSessionState();
    showNvSnackbar(
      context: context,
      message:
          'Session saved — ${setRows.length} ${setRows.length == 1 ? 'set' : 'sets'}, '
          '${_fmtWeight(session.totalVolumeKg)} kg volume',
    );
    if (widget.presentSessionAsRoute) await _showSavedWorkout(session);
  }

  Future<void> _showSavedWorkout(SessionLog session) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) {
          final c = LockoutColors.of(ctx);
          final text = Theme.of(ctx).textTheme;
          Widget stat(PvTileTone tone, String label, String value) => PvTile(
            tone: tone,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: text.labelLarge),
                const SizedBox(height: 4),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleLarge,
                ),
              ],
            ),
          );
          final kcal = SessionLog.formatKcal(session.kcalBurned);
          return Scaffold(
            backgroundColor: c.canvas,
            body: Stack(
              children: [
                const Positioned.fill(
                  child: PvSunsetGlow(
                    size: Size(320, 240),
                    alignment: Alignment.topCenter,
                    offset: Offset(0, -80),
                  ),
                ),
                SafeArea(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 32, 20, 24),
                    children: [
                      Center(
                        child: Container(
                          width: 112,
                          height: 112,
                          decoration: BoxDecoration(
                            color: c.success,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.check_rounded,
                            size: 56,
                            color: c.card,
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Workout saved',
                        textAlign: TextAlign.center,
                        style: text.headlineMedium?.copyWith(color: c.ink),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        session.dayName,
                        textAlign: TextAlign.center,
                        style: text.titleMedium?.copyWith(color: c.muted),
                      ),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Expanded(
                            child: stat(
                              PvTileTone.blue,
                              'Duration',
                              session.durationLabel,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: stat(
                              PvTileTone.lilac,
                              'Sets',
                              '${session.totalSets}',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: stat(
                              PvTileTone.yellow,
                              'Volume',
                              DisplayUnits.format(
                                ctx,
                                session.totalVolumeKg,
                                decimals: 0,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: stat(
                              PvTileTone.peach,
                              'Burned',
                              kcal.isEmpty ? 'No estimate' : kcal,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _SavedBurnCard(
                        sessionId: session.id,
                        initialKcal: session.kcalBurned,
                        onChanged: _loadSummary,
                      ),
                      const SizedBox(height: 24),
                      PvPillButton(
                        label: 'Done',
                        expand: true,
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                      if (widget.onNavigate != null) ...[
                        const SizedBox(height: 8),
                        TextButton(
                          style: TextButton.styleFrom(foregroundColor: c.ink),
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            widget.onNavigate?.call(
                              'progress',
                              segment: ProgressSegment.history,
                            );
                          },
                          child: const Text('View workout history'),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Section 8 allows a dialog for exactly this: a destructive
  /// confirmation. The danger ink lives inside `showNvDestructiveDialog`,
  /// which resolves `false` on a dismissal rather than null, so a caller
  /// cannot read "dismissed" as "confirmed".
  Future<bool?> _confirmDiscard() {
    return showNvDestructiveDialog(
      context: context,
      title: 'Discard session?',
      body: _sessionCompletedSets > 0
          ? '$_sessionCompletedSets logged '
                '${_sessionCompletedSets == 1 ? 'set' : 'sets'} will be lost. '
                'Discard ${_sessionCompletedSets == 1 ? 'it' : 'them'}?'
          : 'No sets were logged, so there is nothing to archive. End the '
                'session?',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep going',
    );
  }

  /// The close button and system back. An empty session just ends; one with
  /// logged sets goes through the same "Discard session?" gate as Finish.
  Future<void> _leaveSession() async {
    if (_sessionCompletedSets > 0) {
      final confirmed = await _confirmDiscard();
      if (confirmed != true || !mounted) return;
    }
    _endSessionState();
  }

  void _endSessionState() {
    final route = _workoutRoute;
    if (route != null && route.isCurrent) Navigator.of(context).pop();
    widget.onSessionChanged?.call(false);
    _ticker?.cancel();
    setState(() {
      _sessionActive = false;
      _sessionScheduled = null;
      _liveExercises = [];
      _startedAt = null;
      _restRunning = false;
      _restSeconds = 0;
      _restEndsAt = null;
      _restTotalSeconds = 0;
      _elapsedSeconds = 0;
    });
  }

  static String _fmtWeight(double v) =>
      v % 1 == 0 ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  void _openVideo(_LiveExercise ex) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ExercisePlayerScreen(
          exerciseName: ex.name,
          sets: ex.targetSets > 0 ? ex.targetSets : ex.sets.length,
          repsMin: ex.repsMin > 0 ? ex.repsMin : null,
          repsMax: ex.repsMax > 0 ? ex.repsMax : null,
          restS: ex.restSeconds,
          videoUrl: ex.videoUrl,
        ),
      ),
    );
  }

  // --- BUILD ---

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (widget.presentSessionAsRoute || !_sessionActive) {
      return _buildPreSession(context);
    }
    return Scaffold(
      backgroundColor: LockoutColors.of(context).canvas,
      body: PopScope(
        canPop: !_sessionActive,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _leaveSession();
        },
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(LockoutTheme.screenPadding),
            child: _buildActiveSession(),
          ),
        ),
      ),
    );
  }

  // --- PRE-SESSION (Today's landing surface) ---
  //
  // Soft Periwinkle composition (Main.dc.html / TodayDark.dc.html): header,
  // hero, two tiles, the Saturday-to-Friday week and the latest session.

  static const _weekdayNames = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  static const _monthNames = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// The Saturday that starts the reporting week holding [now].
  static DateTime _weekStart(DateTime now) {
    final d = _dateOnly(now);
    return d.subtract(Duration(days: (d.weekday - DateTime.saturday) % 7));
  }

  bool get _weekdayPlan =>
      _activeRoutine?.schedulingMode == SchedulingMode.weekday;

  /// The non-rest day planned for [date] in a weekday plan, if any.
  TrainingDay? _plannedOn(DateTime date) {
    if (!_weekdayPlan) return null;
    final code = ScheduleService.weekdayCode(date);
    for (final d in _days) {
      if (d.tag == code && !d.isRestDay) return d;
    }
    return null;
  }

  String get _greetingName {
    final name = _profileName.trim();
    if (name.isEmpty) return 'Hi there';
    return 'Hi, ${name.split(RegExp(r'\s+')).first}';
  }

  // Main.dc.html / TodayDark.dc.html: one column, 20dp gutters, 18dp gaps.
  static const double _gap = 18;

  Widget _buildPreSession(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final now = _now();
    final dateLabel =
        '${_weekdayNames[now.weekday - 1]}, ${now.day} ${_monthNames[now.month - 1]}';
    final initial = _profileName.trim().isEmpty
        ? null
        : _profileName.trim().characters.first.toUpperCase();
    final openSettings =
        widget.onOpenSettings ?? () => widget.onNavigate?.call('settings');

    return Material(
      type: MaterialType.canvas,
      color: c.canvas,
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            20,
            28,
            20,
            PvNavBar.reservedHeight,
          ),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        dateLabel,
                        style: text.labelMedium?.copyWith(
                          color: c.muted,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _greetingName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.headlineLarge?.copyWith(
                          color: c.ink,
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 32 * -0.03,
                        ),
                      ),
                    ],
                  ),
                ),
                // The 44dp circles sit in 48dp tap targets: 2 + 2 + 2 = the
                // artboard's 10dp gap between the drawn circles.
                DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: Theme.of(context).brightness == Brightness.light
                        ? c.shadow
                        : null,
                  ),
                  child: PvIconCircle(
                    icon: Icons.notifications_none_rounded,
                    semanticLabel: 'Reminders',
                    onPressed: openSettings,
                  ),
                ),
                const SizedBox(width: 2),
                _ProfileCircle(
                  key: const ValueKey('open-settings'),
                  initial: initial,
                  onPressed: openSettings,
                ),
              ],
            ),
            const SizedBox(height: _gap),
            _buildHero(context),
            // The custom workout lives just under the hero as a quiet text
            // action; the 48dp tap target eats most of the 18dp gap.
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('start-custom-workout'),
                style: TextButton.styleFrom(
                  foregroundColor: c.primary,
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  shape: const StadiumBorder(),
                  textStyle: text.labelMedium?.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onPressed: _sessionActive ? resumeSession : _startCustomSession,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Start a custom workout'),
              ),
            ),
            _buildTiles(context),
            const SizedBox(height: _gap),
            _buildWeekCard(context),
            const SizedBox(height: _gap - 12),
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Recent',
                      style: text.titleMedium?.copyWith(
                        color: c.ink,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => widget.onNavigate?.call(
                    'progress',
                    segment: ProgressSegment.history,
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: c.primary,
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    shape: const StadiumBorder(),
                  ),
                  child: Text(
                    'See all',
                    style: text.labelMedium?.copyWith(
                      color: c.primary,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: _gap - 12),
            _buildRecent(context),
          ],
        ),
      ),
    );
  }

  Widget _buildHero(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final sched = _scheduled;
    final hasPlan = sched != null && !sched.day.isRestDay;
    final recovery =
        _activeRoutine != null &&
        _planHasDays &&
        (sched == null || sched.day.isRestDay);
    final emptyPlan = _activeRoutine != null && !_planHasDays;
    final startable = hasPlan && sched.exercises.isNotEmpty;

    final String title;
    final String body;
    if (_sessionActive) {
      title = _sessionTitle;
      body = 'Workout in progress · $_elapsedLabel';
    } else if (recovery) {
      title = 'Rest day';
      body = _restDayLine();
    } else if (emptyPlan) {
      title = 'Build your training week';
      body = 'Add your first training or rest day to ${_activeRoutine!.name}.';
    } else if (hasPlan) {
      final sets = sched.exercises.fold<int>(0, (n, e) => n + e.targetSets);
      final seconds = sched.exercises.fold<int>(
        0,
        (n, e) => n + e.targetSets * (e.restDefaultS + 40),
      );
      final minutes = (seconds / 60).round().clamp(1, 600);
      body = sched.exercises.isEmpty
          ? 'No exercises yet. Add some to start.'
          : '${sched.exercises.length} '
                '${sched.exercises.length == 1 ? 'exercise' : 'exercises'} · '
                '$sets ${sets == 1 ? 'set' : 'sets'} · about $minutes min';
      title = sched.day.name;
    } else {
      title = 'No plan yet';
      body = 'Build a plan or start a custom workout.';
    }

    String? chip;
    if (hasPlan && !_sessionActive) {
      final training = _days.where((d) => !d.isRestDay).toList()
        ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
      final i = training.indexWhere((d) => d.id == sched.day.id);
      if (i >= 0) chip = 'Day ${i + 1} of ${training.length}';
    }

    final Widget primary;
    if (_sessionActive) {
      primary = PvPillButton(
        label: 'Resume workout',
        icon: Icons.play_arrow_rounded,
        leadingDisc: true,
        height: 50,
        onPressed: resumeSession,
      );
    } else if (startable) {
      primary = PvPillButton(
        label: 'Start workout',
        icon: Icons.play_arrow_rounded,
        leadingDisc: true,
        height: 50,
        onPressed: _startScheduledSession,
      );
    } else if (recovery) {
      primary = const SizedBox.shrink();
    } else {
      primary = PvPillButton(
        label: emptyPlan
            ? 'Open plan'
            : hasPlan
            ? 'Add exercises'
            : 'Build a plan',
        icon: Icons.add_rounded,
        height: 50,
        onPressed: () => widget.onNavigate?.call('workout'),
      );
    }

    const radius = BorderRadius.all(Radius.circular(28));
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: radius,
        boxShadow: c.shadow,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 196),
          child: Stack(
            children: [
              // left:-60 bottom:-110, 280x240, blur 8.
              Positioned(
                left: -60,
                bottom: -110,
                width: 280,
                height: 240,
                child: _HeroGlow(dark: dark),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            "Today's workout",
                            style: text.labelMedium?.copyWith(
                              color: c.muted,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (chip != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: c.primarySoft,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              chip,
                              style: text.labelMedium?.copyWith(
                                color: c.primary,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                height: 1.3,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      title,
                      style: text.headlineSmall?.copyWith(
                        color: c.ink,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 26 * -0.02,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      body,
                      style: text.bodyMedium?.copyWith(
                        color: c.muted,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        // Only the pill flexes, so it keeps its full label and
                        // shrinks only when the preview circle needs room.
                        Flexible(child: primary),
                        if (hasPlan || recovery) ...[
                          const SizedBox(width: 10),
                          PvIconCircle(
                            icon: Icons.north_east_rounded,
                            semanticLabel: 'Preview in training',
                            size: 50,
                            background: dark
                                ? c.canvas.withValues(alpha: .6)
                                : c.card.withValues(alpha: .85),
                            foreground: c.ink,
                            onPressed: () => widget.onNavigate?.call('workout'),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// "Recover today. Next: {day} on {weekday}." for a weekday plan.
  String _restDayLine() {
    final today = _dateOnly(_now());
    for (var i = 1; i <= 7; i++) {
      final date = today.add(Duration(days: i));
      final next = _plannedOn(date);
      if (next != null) {
        return 'Recover today. Next: ${next.name} on '
            '${_weekdayNames[date.weekday - 1]}.';
      }
    }
    return 'Recover today.';
  }

  Widget _buildTiles(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final burnedToday = _summary.burnedTodayKcal ?? 0;
    final kcalLeft = BurnService.remainingKcal(
      target: _summary.kcalTarget,
      eaten: _summary.kcalEaten,
      burned: burnedToday,
      countBurn: _countBurn,
    );
    final burnLabel = SessionLog.formatKcal(burnedToday);
    final thousands = NumberFormat.decimalPattern();

    final valueStyle = text.headlineSmall?.copyWith(
      color: c.onTile,
      fontSize: 26,
      fontWeight: FontWeight.w800,
      letterSpacing: 26 * -0.02,
    );
    final unitStyle = text.labelMedium?.copyWith(
      color: c.muted,
      fontSize: 13,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
    );

    Widget tile({
      required PvTileTone tone,
      required IconData icon,
      required Color iconColor,
      required String label,
      required String value,
      String unit = '',
      required String caption,
      required VoidCallback onTap,
    }) => PvTile(
      tone: tone,
      onTap: onTap,
      child: Semantics(
        button: true,
        label: '$label, $value${unit.isEmpty ? '' : ' $unit'}',
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelMedium?.copyWith(
                      color: c.onTile,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: c.card,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 16, color: iconColor),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text.rich(
              TextSpan(
                text: value,
                children: [
                  if (unit.isNotEmpty) TextSpan(text: ' $unit', style: unitStyle),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: valueStyle,
            ),
            if (caption.isNotEmpty)
              Text(
                caption,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: text.bodySmall?.copyWith(color: c.muted),
              ),
          ],
        ),
      ),
    );

    final weightKg = _summary.weightKg;
    final weight = tile(
      tone: PvTileTone.blue,
      icon: Icons.monitor_weight_outlined,
      iconColor: c.primary,
      label: 'Weight',
      value: weightKg == null || !weightKg.isFinite
          ? 'Add one'
          : DisplayUnits.value(weightKg).toStringAsFixed(1),
      unit: weightKg == null || !weightKg.isFinite ? '' : DisplayUnits.unit,
      caption: _summary.weightDeltaKg == null || _summary.weightDeltaKg == 0
          ? ''
          : '${_summary.weightDeltaKg! > 0 ? '+' : ''}'
                '${DisplayUnits.format(context, _summary.weightDeltaKg!)}',
      onTap: () => widget.onNavigate?.call(
        'progress',
        segment: ProgressSegment.weight,
      ),
    );
    // Rebuild when the user switches kg/lb.
    context.dependOnInheritedWidgetOfExactType<DisplayUnitsScope>();
    if (!widget.foodTabEnabled) return weight;
    final calories = tile(
      tone: PvTileTone.yellow,
      icon: Icons.local_fire_department_rounded,
      iconColor: c.warm,
      label: 'Calories left',
      value: kcalLeft == null
          ? 'Set a target'
          : thousands.format(kcalLeft < 0 ? 0 : kcalLeft),
      unit: kcalLeft == null ? '' : 'kcal',
      caption: burnLabel.isEmpty ? '' : '$burnLabel burned',
      onTap: () => widget.onNavigate?.call('food'),
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: calories),
          const SizedBox(width: 12),
          Expanded(child: weight),
        ],
      ),
    );
  }

  Widget _buildWeekCard(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final today = _dateOnly(_now());
    final start = _weekStart(today);
    final end = start.add(const Duration(days: 6));
    final doneDates = _recentSessions.map((s) => s.dateStr).toSet();
    const letters = ['S', 'S', 'M', 'T', 'W', 'T', 'F'];
    var done = 0;
    var planned = 0;
    final bars = <PvBar>[];
    final spoken = <String>[];
    for (var i = 0; i < 7; i++) {
      final date = start.add(Duration(days: i));
      final key = ScheduleService.dateKey(date);
      final isDone = doneDates.contains(key);
      final plan = _plannedOn(date);
      final isToday = date == today;
      if (isDone) done++;
      if (plan != null) planned++;
      final name = _weekdayNames[date.weekday - 1];
      if (isDone) {
        bars.add(PvBar(label: letters[i], fraction: 1, tooltip: '$name, done'));
        spoken.add('$name done');
      } else if (isToday && plan != null) {
        bars.add(
          PvBar(
            label: letters[i],
            fraction: 1,
            highlight: true,
            tooltip: '$name, today',
          ),
        );
        spoken.add('$name today');
      } else if (plan != null && date.isAfter(today)) {
        // Artboard: planned days show a 30% stub at low opacity.
        bars.add(
          PvBar(
            label: letters[i],
            fraction: .3,
            faded: true,
            tooltip: '$name, planned',
          ),
        );
        spoken.add('$name planned');
      } else {
        bars.add(PvBar(label: letters[i], fraction: 0));
      }
    }
    if (planned < done) planned = done;
    String short(DateTime d) =>
        '${_weekdayNames[d.weekday - 1].substring(0, 3)} ${d.day} '
        '${_monthNames[d.month - 1].substring(0, 3)}';

    return PvCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      child: LayoutBuilder(
        builder: (context, box) {
          // 7 x 22dp bars + 6 x 6dp gaps = 190dp; narrower on tiny screens.
          final barsWidth = box.maxWidth * .6 < 190 ? box.maxWidth * .6 : 190.0;
          return Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'This week',
                      style: text.labelMedium?.copyWith(
                        color: c.muted,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text.rich(
                        TextSpan(
                          text: '$done / $planned ',
                          children: [
                            TextSpan(
                              text: 'workouts',
                              style: text.labelMedium?.copyWith(
                                color: c.muted,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        maxLines: 1,
                        style: text.headlineSmall?.copyWith(
                          color: c.ink,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${short(start)} – ${short(end)}',
                        maxLines: 1,
                        style: text.labelMedium?.copyWith(
                          color: c.success,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: barsWidth,
                child: PvCapsuleBars(
                  bars: bars,
                  height: 56,
                  barWidth: 22,
                  semanticLabel:
                      'This week, Saturday to Friday: $done of $planned workouts done'
                      '${spoken.isEmpty ? '' : '. ${spoken.join(', ')}'}',
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildRecent(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    if (_recentSessions.isEmpty) {
      return PvCard(
        radius: 24,
        padding: const EdgeInsets.all(16),
        child: Text(
          'Finished workouts show up here.',
          style: text.bodyMedium?.copyWith(color: c.muted),
        ),
      );
    }
    final s = _recentSessions.first;
    final date = DateTime.tryParse(s.dateStr);
    final dateLabel = date == null
        ? s.dateStr
        : '${_weekdayNames[date.weekday - 1].substring(0, 3)} ${date.day} '
              '${_monthNames[date.month - 1].substring(0, 3)}';
    final parts = [
      dateLabel,
      s.durationLabel,
      if (s.kcalBurned > 0) '${s.kcalBurned.round()} kcal',
    ];
    return PvCard(
      radius: 24,
      padding: const EdgeInsets.all(12),
      onTap: () => widget.onNavigate?.call(
        'progress',
        segment: ProgressSegment.history,
      ),
      semanticLabel: '${s.dayName}, ${parts.join(', ')}, done',
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: c.tilePeach,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(Icons.fitness_center_rounded, size: 24, color: c.warm),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.dayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleSmall?.copyWith(
                    color: c.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  parts.join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(
                    color: c.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: c.successSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'Done',
              style: text.labelMedium?.copyWith(
                color: c.success,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // --- ACTIVE SESSION ---
  //
  // Workout.dc.html: header with position, elapsed clock and Finish; the
  // rest card while resting; one card per exercise with its set table.

  /// The first exercise with a set still to do, else the last one.
  int get _currentExerciseIndex {
    final i = _liveExercises.indexWhere((e) => e.completedCount < e.sets.length);
    return i < 0 ? _liveExercises.length - 1 : i;
  }

  Widget _buildActiveSession() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSessionHeader(),
        if (_restRunning) ...[
          const SizedBox(height: 12),
          _buildRestCard(),
        ],
        const SizedBox(height: 12),
        Expanded(child: _buildExerciseList()),
      ],
    );
  }

  Widget _buildExerciseList() {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final hasExercises = _liveExercises.isNotEmpty;
    final showInlineAdd = !widget.presentSessionAsRoute;
    final current = _currentExerciseIndex;
    final upNext = hasExercises
        ? [
            for (var i = 0; i < _liveExercises.length; i++)
              if (i != current && _liveExercises[i].completedCount <
                  _liveExercises[i].sets.length)
                i,
          ]
        : const <int>[];

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _buildLegSafetyNotice(),
        const SizedBox(height: 12),
        if (!hasExercises)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              'No exercises yet. Add one to begin.',
              textAlign: TextAlign.center,
              style: text.bodyMedium?.copyWith(color: c.muted),
            ),
          )
        else ...[
          _buildExerciseCard(_liveExercises[current], current),
          if (upNext.isNotEmpty) ...[
            const SizedBox(height: 2),
            Semantics(
              header: true,
              child: Text(
                'Up next',
                style: text.bodyMedium?.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0,
                  color: c.ink,
                ),
              ),
            ),
            const SizedBox(height: 14),
            for (final i in upNext)
              _openUpNext.contains(i)
                  ? _buildExerciseCard(_liveExercises[i], i)
                  : _buildUpNextCard(_liveExercises[i], i),
          ],
          for (var i = 0; i < _liveExercises.length; i++)
            if (i != current && !upNext.contains(i))
              _buildExerciseCard(_liveExercises[i], i),
        ],
        if (showInlineAdd)
          PvPillButton(
            label: 'Add exercise',
            icon: Icons.add_rounded,
            tone: PvPillTone.outline,
            expand: true,
            onPressed: _addExerciseMidSession,
          ),
      ],
    );
  }

  Widget _buildSessionHeader() {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final n = _liveExercises.length;
    final position = n == 0
        ? _sessionTitle
        : '$_sessionTitle · ${_currentExerciseIndex + 1} of $n';
    final base = text.bodyMedium!.copyWith(letterSpacing: 0, color: c.ink);
    return Semantics(
      // The artboard has no visible set counter; screen readers still get it.
      value:
          '$_sessionCompletedSets of $_sessionTotalSets sets · ${DisplayUnits.format(context, _sessionVolumeKg, decimals: 0)}',
      child: Row(
        children: [
          if (widget.presentSessionAsRoute)
            PvIconCircle(
              key: const ValueKey('minimize-workout'),
              icon: Icons.keyboard_arrow_down_rounded,
              semanticLabel: 'Minimize workout',
              onPressed: () => Navigator.of(context).pop(),
            )
          else
            PvIconCircle(
              icon: Icons.close_rounded,
              semanticLabel: 'Leave session',
              onPressed: _leaveSession,
            ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  position,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: base.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: c.muted,
                  ),
                ),
                Semantics(
                  label: 'Elapsed $_elapsedLabel',
                  excludeSemantics: true,
                  child: Text(
                    _elapsedLabel,
                    style: base.copyWith(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.56,
                      height: 1.2,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Workout options',
            onSelected: (v) {
              if (v == 'discard') _leaveSession();
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'discard',
                child: Text('Discard workout'),
              ),
            ],
          ),
          if (!widget.presentSessionAsRoute)
            PvPillButton(
              label: 'Finish',
              height: 44,
              labelSize: 14,
              onPressed: _confirmFinishSession,
            ),
        ],
      ),
    );
  }

  /// Opens the finish summary — the same Duration/Volume/Sets triple the
  /// header shows, so the numbers the log will carry are confirmed before
  /// the write rather than discovered after it. Save preserves the reviewed
  /// completion time; discard ends the session with no write.
  Future<void> _confirmFinishSession() async {
    if (_confirmingFinish || _sessionSaving) return;
    _confirmingFinish = true;
    final reviewedAt = _now();
    final reviewedDuration = reviewedAt
        .difference(_startedAt ?? reviewedAt)
        .inSeconds;
    final action = await showNvEditor<String>(
      context: context,
      title: 'Finish workout',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const NvIconBadge(
            icon: Icons.check_rounded,
            shape: LockoutShape.achievement,
            size: 88,
          ),
          const SizedBox(height: 24),
          Text('Ready to save?', style: Theme.of(ctx).textTheme.headlineLarge),
          const SizedBox(height: 12),
          Text(_sessionTitle, style: Theme.of(ctx).textTheme.titleLarge),
          const SizedBox(height: 20),
          NvSurface(
            tone: NvTone.secondary,
            child: Wrap(
              spacing: 24,
              runSpacing: 16,
              children: [
                _SessionStat(
                  label: 'Duration',
                  value: _clockLabel(reviewedDuration),
                ),
                _SessionStat(label: 'Sets', value: '$_sessionCompletedSets'),
                _SessionStat(
                  label: 'Volume',
                  value: '${_fmtWeight(_sessionVolumeKg)} kg',
                ),
              ],
            ),
          ),
          const NvHeading('Your exercises'),
          NvGroupedList(
            children: [
              for (final ex in _liveExercises.where(
                (e) => e.completedCount > 0,
              ))
                NvListItem(
                  title: ex.name,
                  supporting:
                      '${ex.completedCount} completed ${ex.completedCount == 1 ? 'set' : 'sets'} · ${DisplayUnits.format(context, ex.volumeKg, decimals: 0)}',
                ),
            ],
          ),
          if (_sessionCompletedSets == 0)
            const Text(
              'No sets are complete. Keep training or discard this workout.',
            ),
          const SizedBox(height: 24),
          NvButton(
            key: const ValueKey('save-workout'),
            variant: NvButtonVariant.filled,
            label: 'Save workout',
            onPressed: _sessionCompletedSets == 0
                ? null
                : () => Navigator.of(ctx).pop('save'),
          ),
          const SizedBox(height: 12),
          NvButton(
            variant: NvButtonVariant.tonal,
            label: 'Keep training',
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          const SizedBox(height: 12),
          NvButton(
            variant: NvButtonVariant.danger,
            label: 'Discard workout',
            onPressed: () => Navigator.of(ctx).pop('discard'),
          ),
        ],
      ),
    );
    _confirmingFinish = false;
    if (!mounted) return;
    if (action == 'save') await _finishSession(completedAt: reviewedAt);
    if (action == 'discard') await _leaveSession();
  }

  Widget _buildRestCard() {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final progress = _restTotalSeconds <= 0
        ? 0.0
        : (_restSeconds / _restTotalSeconds).clamp(0.0, 1.0);
    final onInk = c.card;
    final base = text.bodyMedium!.copyWith(letterSpacing: 0, color: onInk);
    // Workout.dc.html: ink card, radius 24, 14/16 padding, 170dp glow at
    // right -40 / top -50, 58dp ring (stroke 6, #FF8A4C on white .2).
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: ColoredBox(
        color: c.ink,
        child: Stack(
          children: [
            Positioned(
              right: -40,
              top: -50,
              width: 170,
              height: 170,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        Color.lerp(c.glowStart, c.glowMid, .25)!,
                        c.glowEnd.withValues(alpha: .5),
                        c.glowEnd.withValues(alpha: 0),
                      ],
                      stops: const [0, .45, .7],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  PvRing(
                    fraction: progress,
                    size: 58,
                    stroke: 6,
                    color: Color.lerp(c.glowStart, c.glowMid, .6),
                    track: onInk.withValues(alpha: .2),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      label: 'Rest $_restLabel',
                      excludeSemantics: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Rest',
                            style: base.copyWith(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: onInk.withValues(alpha: .8),
                            ),
                          ),
                          Text(
                            _restLabel,
                            style: base.copyWith(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              height: 1.2,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  _RestButton(
                    label: '+30s',
                    onPressed: () => _adjustRest(30),
                  ),
                  const SizedBox(width: 14),
                  _RestButton(
                    label: 'Skip',
                    solid: true,
                    onPressed: _skipRest,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegSafetyNotice() {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.tileYellow,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.warning_amber_rounded, color: c.onTile),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Pain-free movement only. Use moderate load, avoid forcing '
                'painful reps.',
                style: text.bodyMedium?.copyWith(color: c.onTile),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExerciseCard(_LiveExercise ex, int exerciseIndex) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final target = ex.muscleGroup.isEmpty
        ? 'Target ${ex.targetLabel}'
        : '${ex.muscleGroup} · target ${ex.targetLabel}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PvCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Semantics(
                  button: true,
                  label: 'Watch form, ${ex.name}',
                  excludeSemantics: true,
                  child: Tooltip(
                    message: 'Watch form',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => _openVideo(ex),
                      child: PvExerciseCover(
                        exerciseName: ex.name,
                        size: 56,
                        radius: 18,
                        showPlay: true,
                        toneIndex: exerciseIndex,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ex.name,
                        style: text.bodyMedium?.copyWith(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0,
                          color: c.ink,
                        ),
                      ),
                      Text(
                        target,
                        style: text.bodySmall?.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0,
                          color: c.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            PvSetRow.header(context, unit: DisplayUnits.unit),
            const SizedBox(height: 2),
            for (var i = 0; i < ex.sets.length; i++)
              _buildSetRow(ex, exerciseIndex, i, ex.sets[i]),
            const SizedBox(height: 10),
            // Full-width 40dp track bar, radius 14, primary 13px w800.
            Material(
              color: c.track,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () {
                  final last = ex.sets.lastOrNull;
                  setState(
                    () => ex.sets.add(
                      _LiveSet(
                        weightKg: last?.weightKg ?? 0,
                        reps: last?.reps ?? 10,
                      ),
                    ),
                  );
                },
                child: SizedBox(
                  height: 48,
                  child: Center(
                    child: Text(
                      '+ Add set',
                      style: text.bodyMedium?.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0,
                        color: c.primary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Up next: compact white card (radius 22, padding 10) with a 48dp cover
  /// (radius 16), 14px w700 name and the sets × reps target. Tap to log it.
  Widget _buildUpNextCard(_LiveExercise ex, int exerciseIndex) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: PvCard(
        radius: 22,
        padding: const EdgeInsets.all(10),
        semanticLabel: '${ex.name}, ${ex.sets.length} × ${ex.targetLabel}',
        onTap: () => setState(() => _openUpNext.add(exerciseIndex)),
        child: Row(
          children: [
            PvExerciseCover(
              exerciseName: ex.name,
              size: 48,
              radius: 16,
              toneIndex: exerciseIndex,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ex.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyMedium?.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0,
                      color: c.ink,
                    ),
                  ),
                  Text(
                    '${ex.sets.length} × ${ex.targetLabel}',
                    style: text.bodySmall?.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0,
                      color: c.muted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSetRow(
    _LiveExercise ex,
    int exerciseIndex,
    int setIndex,
    _LiveSet set,
  ) => PvSetRow(
    key: ObjectKey(set),
    index: setIndex + 1,
    weight: set.weightKg,
    reps: set.reps,
    completed: set.completed,
    lastTime: ex.lastPerformance,
    completionKey: ValueKey('set-complete-$exerciseIndex-$setIndex'),
    onWeight: (v) {
      if (set.weightKg != v) setState(() => set.weightKg = v);
    },
    onReps: (v) {
      if (set.reps != v) setState(() => set.reps = v);
    },
    onDelete: ex.sets.length > 1
        ? () => setState(() => ex.sets.removeAt(setIndex))
        : null,
    onToggle: () {
      final wasDone = set.completed;
      setState(() => set.completed = !wasDone);
      if (!wasDone) _beginRest(ex.restSeconds);
    },
  );

  String get _restLabel =>
      '${_restSeconds ~/ 60}:${(_restSeconds % 60).toString().padLeft(2, '0')}';

  void _adjustRest(int delta) {
    final end = _restEndsAt;
    if (end == null) return;
    setState(() {
      final before = _restSeconds;
      _restEndsAt = delta < 0 && before <= -delta
          ? _now()
          : end.add(Duration(seconds: delta));
      _syncRest();
      final total = delta > 0
          ? _restTotalSeconds + delta
          : _restTotalSeconds - (before - _restSeconds);
      _restTotalSeconds = total < 0 ? 0 : total;
    });
  }

  void _skipRest() => setState(() {
    _restRunning = false;
    _restSeconds = 0;
    _restEndsAt = null;
  });

  Widget _workoutActions() {
    final buttons = [
      PvPillButton(
        label: 'Add exercise',
        tone: PvPillTone.soft,
        expand: true,
        onPressed: _addExerciseMidSession,
      ),
      PvPillButton(
        label: _sessionSaving ? 'Saving…' : 'Finish workout',
        expand: true,
        onPressed: _sessionSaving ? null : _confirmFinishSession,
      ),
    ];
    return MediaQuery.textScalerOf(context).scale(16) > 20
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [buttons[0], const SizedBox(height: 8), buttons[1]],
          )
        : Row(
            children: [
              Expanded(child: buttons[0]),
              const SizedBox(width: 12),
              Expanded(child: buttons[1]),
            ],
          );
  }
}

/// 36dp pill inside the rest card: white .16 (`+30s`, w700) or solid white
/// with ink text (`Skip`, w800), 13px, 14dp side padding.
class _RestButton extends StatelessWidget {
  const _RestButton({
    required this.label,
    required this.onPressed,
    this.solid = false,
  });

  final String label;
  final VoidCallback onPressed;
  final bool solid;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    return Semantics(
      button: true,
      label: label == '+30s' ? 'Add 30 seconds' : 'Skip rest',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        // 48dp tap target around the 36dp pill.
        child: SizedBox(
          height: 48,
          child: Center(
            child: Material(
              color: solid ? c.card : c.card.withValues(alpha: .16),
              shape: const StadiumBorder(),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: onPressed,
                child: SizedBox(
                  height: 36,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Center(
                      widthFactor: 1,
                      child: Text(
                        label,
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(
                              fontSize: 13,
                              fontWeight: solid
                                  ? FontWeight.w800
                                  : FontWeight.w700,
                              letterSpacing: 0,
                              color: solid ? c.ink : c.card,
                            ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The profile button: the first initial on a primary disc, or a person
/// icon when no name is on record.
class _ProfileCircle extends StatelessWidget {
  const _ProfileCircle({super.key, required this.initial, required this.onPressed});

  final String? initial;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    return Semantics(
      button: true,
      label: 'Profile and settings',
      excludeSemantics: true,
      child: Tooltip(
        message: 'Settings',
        child: InkResponse(
          onTap: onPressed,
          radius: 24,
          child: SizedBox.square(
            dimension: 48,
            child: Center(
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: c.primary, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: initial == null
                    ? Icon(Icons.person_rounded, color: c.onPrimary)
                    : Text(
                        initial!,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: c.onPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The Finish confirmation sheet: the same Duration/Volume/Sets triple the
/// session header states, plus the two ways to end the session. Pops with
/// `'save'` or `'discard'` for `_confirmFinishSession` to act on.
class _SessionStat extends StatelessWidget {
  final String label;
  final String value;

  const _SessionStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: theme.textTheme.labelSmall),
        const SizedBox(height: LockoutTheme.spaceXs),
        // `maxLines: 1` + ellipsis rather than letting it soft-wrap: a
        // four-digit volume (a routine mid-session figure, e.g. "1234.5 kg")
        // otherwise wraps to a second line at ~390dp and still overflows its
        // `Expanded` column, which clips silently with no exception and no
        // ellipsis. Ellipsis makes that truncation visible instead of mute.
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: LockoutTheme.numeric(context, size: 20),
        ),
      ],
    );
  }
}


/// "Your workout burned ~N kcal" with a way to correct it, after the Cal AI
/// burned-calories screen. The estimate is only as good as its inputs, so the
/// user can overwrite it; the correction is stored on this session alone.
class _SavedBurnCard extends StatefulWidget {
  final String sessionId;
  final double initialKcal;
  final Future<void> Function() onChanged;

  const _SavedBurnCard({
    required this.sessionId,
    required this.initialKcal,
    required this.onChanged,
  });

  @override
  State<_SavedBurnCard> createState() => _SavedBurnCardState();
}

class _SavedBurnCardState extends State<_SavedBurnCard> {
  late double _kcal = widget.initialKcal;

  Future<void> _edit() async {
    final value = await showNvSheet<double>(
      context: context,
      title: 'Workout burn',
      child: _BurnForm(initialKcal: _kcal),
    );
    if (value == null || !mounted) return;
    try {
      await DatabaseService.instance.updateSessionBurn(widget.sessionId, value);
    } catch (_) {
      if (mounted) {
        showNvSnackbar(context: context, message: 'Burn not saved. Try again.');
      }
      return;
    }
    if (!mounted) return;
    setState(() => _kcal = value);
    await widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = SessionLog.formatKcal(_kcal);
    return NvSurface(
      tone: NvTone.tertiary,
      child: Row(
        children: [
          const NvIconBadge(
            icon: Icons.local_fire_department_rounded,
            shape: LockoutShape.verySunny,
            tone: NvTone.surface,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Your workout burned', style: theme.textTheme.titleMedium),
                Text(
                  label.isEmpty ? 'No estimate yet' : label,
                  style: theme.textTheme.headlineMedium,
                ),
              ],
            ),
          ),
          NvShapeButton(
            key: const ValueKey('edit-burn'),
            icon: Icons.edit_outlined,
            label: 'Edit burn',
            onPressed: _edit,
          ),
        ],
      ),
    );
  }
}

/// Owns its controller so the field is disposed with the sheet.
class _BurnForm extends StatefulWidget {
  const _BurnForm({required this.initialKcal});

  final double initialKcal;

  @override
  State<_BurnForm> createState() => _BurnFormState();
}

class _BurnFormState extends State<_BurnForm> {
  late final _ctrl = TextEditingController(
    text: widget.initialKcal > 0 ? widget.initialKcal.round().toString() : '',
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NvField(
          label: 'Calories burned (kcal)',
          controller: _ctrl,
          keyboardType: TextInputType.number,
          autofocus: true,
        ),
        const SizedBox(height: 16),
        NvButton(
          key: const ValueKey('save-burn'),
          variant: NvButtonVariant.filled,
          label: 'Save burn',
          onPressed: () {
            final parsed = NumericGuard.parse(_ctrl.text, min: 0);
            if (parsed == null || parsed > 5000) {
              showNvSnackbar(
                context: context,
                message: 'Enter a number from 0 to 5000.',
              );
              return;
            }
            Navigator.of(context).pop(parsed);
          },
        ),
      ],
    );
  }
}

/// The hero's sunset glow, as the artboard draws it: a 280x240 ellipse
/// filled with `radial-gradient(circle at 50% 60%, ...)` (farthest-corner,
/// so a ~200dp radius) and blurred by 8.
class _HeroGlow extends StatelessWidget {
  const _HeroGlow({required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
          child: ClipOval(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, .2),
                  // Farthest corner from (140, 144) is ~200.8dp; Flutter's
                  // radius is a fraction of the shortest side (240dp).
                  radius: 200.8 / 240,
                  colors: [
                    c.glowStart,
                    c.glowMid,
                    c.glowEnd.withValues(alpha: dark ? .6 : .75),
                    c.glowEnd.withValues(alpha: 0),
                  ],
                  stops: dark
                      ? const [0, .30, .60, .78]
                      : const [0, .32, .62, .78],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
