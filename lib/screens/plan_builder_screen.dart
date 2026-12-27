import 'package:flutter/material.dart';

import '../data/routine_templates.dart';
import '../models/models.dart';
import '../services/plan_draft.dart';
import '../services/plan_repository.dart';
import '../theme/lockout_colors.dart';
import '../widgets/house/nv_exercise_picker.dart' show showExercisesPicker;
import '../widgets/pv/pv.dart';

const _weekdayNames = {
  'SAT': 'Saturday',
  'SUN': 'Sunday',
  'MON': 'Monday',
  'TUE': 'Tuesday',
  'WED': 'Wednesday',
  'THU': 'Thursday',
  'FRI': 'Friday',
};

String _shortTag(String tag) =>
    tag.length == 3 ? '${tag[0]}${tag.substring(1).toLowerCase()}' : tag;

/// One-screen plan builder: name, starting template, schedule, every day and
/// its exercises. Nothing is written until "Save plan". Pops with the saved
/// routine id, or `null` when discarded.
class PlanBuilderScreen extends StatefulWidget {
  const PlanBuilderScreen({super.key, this.routineId, this.repository});

  final String? routineId;
  final PlanRepository? repository;

  @override
  State<PlanBuilderScreen> createState() => _PlanBuilderScreenState();
}

class _PlanBuilderScreenState extends State<PlanBuilderScreen> {
  late final PlanRepository _repo = widget.repository ?? PlanRepository();
  final _nameCtrl = TextEditingController();
  /// Per-day state is keyed by [DraftDay.key], never by tag: old plans can
  /// hold several days with the same tag.
  final Map<String, TextEditingController> _dayCtrls = {};
  PlanDraft _draft = const PlanDraft();
  PlanDraft _initial = const PlanDraft();
  final Set<String> _open = {};
  bool _loading = true;
  bool _saving = false;

  /// The "Start from" chip shown selected; a new plan starts blank.
  late String? _templateKey = widget.routineId == null ? 'blank' : null;

  bool get _isEdit => widget.routineId != null;
  bool get _dirty => _draft != _initial;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_isEdit) {
      try {
        final d = await _repo.load(widget.routineId!);
        _draft = d;
        _initial = d;
        _nameCtrl.text = d.name;
        if (d.days.isNotEmpty) _open.add(d.days.first.key);
      } catch (_) {
        // Missing plan: fall through to an empty builder.
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    for (final c in _dayCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _dayCtrl(DraftDay day) => _dayCtrls.putIfAbsent(
    day.key,
    () => TextEditingController(text: day.name),
  );

  void _syncDayControllers() {
    for (final d in _draft.days) {
      final c = _dayCtrl(d);
      if (c.text != d.name) c.text = d.name;
    }
  }

  void _update(PlanDraft next) => setState(() => _draft = next);

  Future<void> _applyTemplate(RoutineTemplate template) async {
    if (template.key == 'blank') {
      if (_draft.days.isEmpty) {
        setState(() => _templateKey = 'blank');
        return;
      }
      final ok = await _confirmReplace('Blank');
      if (ok != true) return;
      setState(() {
        _draft = PlanDraft(
          routineId: _draft.routineId,
          name: _draft.name,
          mode: _draft.mode,
        );
        _open.clear();
        _templateKey = 'blank';
      });
      return;
    }
    final hasExercises = _draft.days.any((d) => d.exercises.isNotEmpty);
    if (hasExercises) {
      final ok = await _confirmReplace(template.name);
      if (ok != true) return;
    }
    setState(() {
      _draft = _draft.applyTemplate(template);
      _templateKey = template.key;
      if (_nameCtrl.text.trim().isEmpty) _nameCtrl.text = _draft.name;
      for (final c in _dayCtrls.values) {
        c.dispose();
      }
      _dayCtrls.clear();
      _open
        ..clear()
        ..addAll(_draft.days.isEmpty ? const [] : [_draft.days.first.key]);
    });
  }

  Future<bool?> _confirmReplace(String name) => showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Replace your days with $name?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Keep mine'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Replace'),
        ),
      ],
    ),
  );

  Future<void> _setMode(SchedulingMode mode) async {
    if (mode == _draft.mode) return;
    // Days carry weekday or cycle tags; switching starts the days over, so
    // ask first: saving afterwards would delete the old days.
    if (_draft.days.isNotEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Change schedule?'),
          content: const Text(
            'Your days will be cleared. You can still close without saving '
            'to keep your plan.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep days'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Change'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() {
      _draft = PlanDraft(
        routineId: _draft.routineId,
        name: _draft.name,
        mode: mode,
      );
      _open.clear();
      for (final c in _dayCtrls.values) {
        c.dispose();
      }
      _dayCtrls.clear();
    });
  }

  Future<void> _toggleWeekday(String tag) async {
    // Off removes only the last day with this tag; ask when it has exercises.
    final last = _draft.days.lastIndexWhere((d) => d.tag == tag);
    if (last < 0) {
      setState(() {
        _draft = _draft.toggleWeekday(tag);
        _open
          ..clear()
          ..add(_draft.days.firstWhere((d) => d.tag == tag).key);
      });
      return;
    }
    final day = _draft.days[last];
    final count = day.exercises.length;
    if (count > 0) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Remove ${_weekdayNames[tag]}?'),
          content: Text(
            'Its $count ${count == 1 ? 'exercise' : 'exercises'} will be '
            'removed when you save.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Remove'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      // The draft may have changed while the dialog was open.
      if (!identical(_draft.days.elementAtOrNull(last), day)) return;
    }
    setState(() {
      _draft = _draft.removeDay(last);
      _open.remove(day.key);
      _dayCtrls.remove(day.key)?.dispose();
    });
  }

  void _addRotatingDay() {
    setState(() {
      _draft = _draft.addRotatingDay();
      _open
        ..clear()
        ..add(_draft.days.last.key);
    });
  }

  Future<void> _addExercises(int dayIndex) async {
    final picked = await showExercisesPicker(context);
    if (picked == null || picked.isEmpty || !mounted) return;
    _update(_draft.addExercises(dayIndex, picked));
  }

  Future<void> _close() async {
    if (!_dirty) {
      Navigator.pop(context);
      return;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard this plan?'),
        content: const Text('Your changes will not be saved.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) Navigator.pop(context);
  }

  Future<void> _save() async {
    if (!_draft.isValid || _saving) return;
    setState(() => _saving = true);
    try {
      final id = await _repo.save(_draft);
      if (mounted) Navigator.pop(context, id);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Plan not saved. Please try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    _syncDayControllers();
    final n = _draft.days.length;
    // Artboard .lbl: 13px w700 muted.
    final lbl = text.labelMedium!.copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      color: c.muted,
    );
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        backgroundColor: c.canvas,
        body: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : Stack(
                  children: [
                    Positioned.fill(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(20, 24, 20, 140),
                        children: [
                          Row(
                            children: [
                              Stack(
                                alignment: Alignment.center,
                                children: [
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      boxShadow: c.shadow,
                                    ),
                                    child: const SizedBox(
                                      width: 44,
                                      height: 44,
                                    ),
                                  ),
                                  PvIconCircle(
                                    icon: Icons.close_rounded,
                                    semanticLabel: 'Close without saving',
                                    onPressed: _close,
                                  ),
                                ],
                              ),
                              Expanded(
                                child: Semantics(
                                  header: true,
                                  child: Text(
                                    _isEdit ? 'Edit plan' : 'New plan',
                                    textAlign: TextAlign.center,
                                    style: text.titleMedium!.copyWith(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                      color: c.ink,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 48),
                            ],
                          ),
                          const SizedBox(height: 16),
                          PvField(
                            label: 'Plan name',
                            controller: _nameCtrl,
                            textInputAction: TextInputAction.done,
                            onChanged: (v) => _update(_draft.rename(v)),
                          ),
                          const SizedBox(height: 16),
                          // One horizontally scrolling row (artboard).
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            clipBehavior: Clip.none,
                            child: Row(
                              children: [
                                Text('Start from', style: lbl),
                                for (final t in RoutineTemplate.all) ...[
                                  const SizedBox(width: 8),
                                  _Chip(
                                    label: t.key == 'blank' ? 'Blank' : t.name,
                                    selected: _templateKey == t.key,
                                    onTap: () => _applyTemplate(t),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (_draft.mode == SchedulingMode.weekday) ...[
                            Text('Training days · tap to add', style: lbl),
                            const SizedBox(height: 10),
                            // One row for the whole week, spread edge to edge.
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                for (final tag in kWeekTags)
                                  _DayToggle(
                                    label: _shortTag(tag),
                                    semanticLabel: _weekdayNames[tag]!,
                                    on: _draft.days.any((d) => d.tag == tag),
                                    onTap: () => _toggleWeekday(tag),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                          ] else ...[
                            Text('Days in any order', style: lbl),
                            const SizedBox(height: 4),
                          ],
                          // Compact order switch under the day row.
                          Semantics(
                            container: true,
                            label: 'Schedule',
                            child: Wrap(
                              spacing: 4,
                              children: [
                                _OrderChip(
                                  label: 'Weekdays',
                                  selected:
                                      _draft.mode == SchedulingMode.weekday,
                                  onTap: () => _setMode(SchedulingMode.weekday),
                                ),
                                _OrderChip(
                                  label: 'Any order',
                                  selected:
                                      _draft.mode == SchedulingMode.rotating,
                                  onTap: () =>
                                      _setMode(SchedulingMode.rotating),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          for (var i = 0; i < n; i++) ...[
                            _dayCard(i),
                            const SizedBox(height: 16),
                          ],
                          if (_draft.mode == SchedulingMode.rotating)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: PvPillButton(
                                label: '+ Add day',
                                tone: PvPillTone.soft,
                                height: 48,
                                onPressed: _addRotatingDay,
                              ),
                            ),
                        ],
                      ),
                    ),
                    // Sticky save over a fade to the canvas (artboard).
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [c.canvas.withValues(alpha: 0), c.canvas],
                            stops: const [0, 0.35],
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!_draft.isValid)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Text(
                                  'Add a name and at least one day',
                                  style: text.bodySmall!.copyWith(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: c.muted,
                                  ),
                                ),
                              ),
                            _SaveButton(
                              label: _saving
                                  ? 'Saving…'
                                  : 'Save plan · $n ${n == 1 ? 'day' : 'days'}',
                              onPressed: _draft.isValid && !_saving
                                  ? _save
                                  : null,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _dayCard(int i) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final day = _draft.days[i];
    final open = _open.contains(day.key);
    final sets = day.exercises.fold(0, (s, e) => s + e.sets);
    final count = day.exercises.length;
    void toggle() =>
        setState(() => open ? _open.remove(day.key) : _open.add(day.key));
    final tagPill = Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: open ? c.primary : c.primarySoft,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Text(
        _shortTag(day.tag),
        style: text.labelSmall!.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: open ? c.onPrimary : c.primary,
        ),
      ),
    );
    final chevron = IconButton(
      tooltip: open ? 'Collapse day' : 'Expand day',
      icon: Icon(
        open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
        size: 22,
        color: c.muted,
      ),
      onPressed: toggle,
    );
    final nameField = TextField(
      controller: _dayCtrl(day),
      style: text.titleMedium!.copyWith(
        fontSize: open ? 17 : 15,
        fontWeight: FontWeight.w800,
        color: c.ink,
      ),
      onChanged: (v) => _update(_draft.renameDay(i, v)),
      decoration: InputDecoration(
        hintText: 'Name this day',
        isDense: true,
        filled: false,
        contentPadding: EdgeInsets.zero,
        hintStyle: TextStyle(color: c.muted),
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
      ),
    );
    if (!open) {
      return PvCard(
        radius: 22,
        padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
        child: Row(
          children: [
            tagPill,
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  nameField,
                  Text(
                    '$count ${count == 1 ? 'exercise' : 'exercises'} · $sets sets',
                    style: text.bodySmall!.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: c.muted,
                    ),
                  ),
                ],
              ),
            ),
            chevron,
          ],
        ),
      );
    }
    return PvCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              tagPill,
              const SizedBox(width: 10),
              Expanded(child: nameField),
              chevron,
            ],
          ),
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            onReorderItem: (from, to) =>
                _update(_draft.moveExercise(i, from, to)),
            children: [
              for (var j = 0; j < day.exercises.length; j++)
                _exerciseRow(
                  i,
                  j,
                  key: ValueKey('ex-${day.key}-$j-${day.exercises[j].name}'),
                ),
            ],
          ),
          const SizedBox(height: 10),
          _DashedButton(
            label: '+ Add exercises',
            onTap: () => _addExercises(i),
          ),
        ],
      ),
    );
  }

  Widget _exerciseRow(int i, int j, {required Key key}) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final e = _draft.days[i].exercises[j];
    return Padding(
      key: key,
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          ReorderableDragStartListener(
            index: j,
            child: Semantics(
              label: 'Reorder ${e.name}',
              child: Icon(
                Icons.drag_indicator_rounded,
                size: 18,
                color: c.muted.withValues(alpha: 0.6),
              ),
            ),
          ),
          const SizedBox(width: 4),
          PvExerciseCover(
            exerciseName: e.name,
            size: 46,
            radius: 14,
            toneIndex: j,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.name,
                  style: text.titleSmall!.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: c.ink,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${e.repsMin}–${e.repsMax} reps',
                  style: text.bodySmall!.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: c.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          _SetStepper(
            value: e.sets,
            onChanged: (v) => _update(_draft.setSets(i, j, v)),
          ),
          SizedBox(
            width: 32,
            child: PopupMenuButton<String>(
              tooltip: 'Options for ${e.name}',
              padding: EdgeInsets.zero,
              icon: Icon(Icons.more_vert_rounded, size: 20, color: c.muted),
              onSelected: (_) => _update(_draft.removeExercise(i, j)),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'remove', child: Text('Remove')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Artboard .chip: 36dp stadium, 1.5dp hairline, 13px w700. Selected is
/// ink-filled. The tap target is 48dp tall.
class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final shape = StadiumBorder(
      side: BorderSide(
        color: selected ? c.primary : c.primary.withValues(alpha: 0.25),
        width: 1.5,
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Center(
            child: Material(
              color: selected ? c.primary : c.card.withValues(alpha: 0),
              shape: shape,
              child: InkWell(
                customBorder: shape,
                onTap: onTap,
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: text.labelMedium!.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: selected ? c.onPrimary : c.ink,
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

/// Small text chip for the Weekdays / Any order switch.
class _OrderChip extends StatelessWidget {
  const _OrderChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(selected ? 14 : 10),
    );
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 48,
          // widthFactor 1: hug the chip; a bare Center fills the Wrap's
          // full width and stacks the two chips as full-width bars.
          child: Center(
            widthFactor: 1,
            child: Material(
              color: selected ? c.primarySoft : c.card.withValues(alpha: 0),
              shape: shape,
              child: InkWell(
                customBorder: shape,
                onTap: onTap,
                // No Container alignment: that fills the parent's width too.
                child: Container(
                  height: 28,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Center(
                    widthFactor: 1,
                    child: Text(
                      label,
                      style: text.labelSmall!.copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: selected ? c.primary : c.muted,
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

/// Artboard .wd: 42dp circle, 3-letter label 12px w800. On = primary fill,
/// white text; off = card fill, muted text, soft shadow.
class _DayToggle extends StatelessWidget {
  const _DayToggle({
    required this.label,
    required this.semanticLabel,
    required this.on,
    required this.onTap,
  });
  final String label, semanticLabel;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      toggled: on,
      label: semanticLabel,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 48,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: on ? c.primary : c.card,
                shape: BoxShape.circle,
                boxShadow: on ? null : c.shadow,
              ),
              alignment: Alignment.center,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: text.labelSmall!.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: on ? c.onPrimary : c.muted,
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

/// Artboard .step: track pill, radius 14, 34dp tall, primary − / + glyphs.
class _SetStepper extends StatelessWidget {
  const _SetStepper({required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;

  static const _min = 1, _max = 20;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    Widget btn(String glyph, String label, VoidCallback? onTap) => Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 30,
          height: 34,
          child: Center(
            child: Text(
              glyph,
              style: text.titleMedium!.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: onTap == null
                    ? c.primary.withValues(alpha: 0.35)
                    : c.primary,
              ),
            ),
          ),
        ),
      ),
    );
    return SizedBox(
      height: 48,
      child: Center(
        child: Container(
          height: 34,
          decoration: BoxDecoration(
            color: c.track,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              btn(
                '−',
                'Fewer sets',
                value > _min ? () => onChanged(value - 1) : null,
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 26),
                child: Semantics(
                  liveRegion: true,
                  label: '$value sets',
                  excludeSemantics: true,
                  child: Text(
                    '$value',
                    textAlign: TextAlign.center,
                    style: text.labelMedium!.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: c.ink,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
              btn(
                '+',
                'More sets',
                value < _max ? () => onChanged(value + 1) : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Artboard sticky save: 56dp ink stadium, 16px w800 card-coloured label.
/// Disabled stays ink at 40% opacity.
class _SaveButton extends StatelessWidget {
  const _SaveButton({required this.label, required this.onPressed});
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final enabled = onPressed != null;
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: PvPressScale(
        enabled: enabled,
        child: Opacity(
          opacity: enabled ? 1 : 0.4,
          child: Material(
            color: c.primary,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              child: SizedBox(
                height: 56,
                width: double.infinity,
                child: Center(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelLarge!.copyWith(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: c.onPrimary,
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

/// Artboard "+ Add exercises": 44dp, radius 16, dashed primary hairline on
/// the track fill, 14px w800 primary.
class _DashedButton extends StatelessWidget {
  const _DashedButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final radius = BorderRadius.circular(16);
    return CustomPaint(
      foregroundPainter: _DashPainter(c.primary.withValues(alpha: 0.45)),
      child: Material(
        color: c.track,
        shape: RoundedRectangleBorder(borderRadius: radius),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: SizedBox(
            height: 48,
            width: double.infinity,
            child: Center(
              child: Text(
                label,
                style: text.labelLarge!.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: c.primary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.75),
          const Radius.circular(16),
        ),
      );
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 6), paint);
        d += 10;
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}
