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

String _shortTag(String tag) => tag.length == 3
    ? '${tag[0]}${tag.substring(1).toLowerCase()}'
    : tag;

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
  final Map<String, TextEditingController> _dayCtrls = {};
  PlanDraft _draft = const PlanDraft();
  PlanDraft _initial = const PlanDraft();
  final Set<String> _open = {};
  bool _loading = true;
  bool _saving = false;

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
        if (d.days.isNotEmpty) _open.add(d.days.first.tag);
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
        day.tag,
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
      if (_draft.days.isEmpty) return;
      final ok = await _confirmReplace('Blank');
      if (ok != true) return;
      setState(() {
        _draft = PlanDraft(
          routineId: _draft.routineId,
          name: _draft.name,
          mode: _draft.mode,
        );
        _open.clear();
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
      if (_nameCtrl.text.trim().isEmpty) _nameCtrl.text = _draft.name;
      for (final c in _dayCtrls.values) {
        c.dispose();
      }
      _dayCtrls.clear();
      _open
        ..clear()
        ..addAll(_draft.days.isEmpty ? const [] : [_draft.days.first.tag]);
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

  void _setMode(SchedulingMode mode) {
    if (mode == _draft.mode) return;
    // Days carry weekday or cycle tags; switching starts the days over.
    setState(() {
      _draft = PlanDraft(
        routineId: _draft.routineId,
        name: _draft.name,
        mode: mode,
      );
      _open.clear();
    });
  }

  void _toggleWeekday(String tag) {
    final adding = !_draft.days.any((d) => d.tag == tag);
    setState(() {
      _draft = _draft.toggleWeekday(tag);
      if (adding) {
        _open
          ..clear()
          ..add(tag);
      } else {
        _open.remove(tag);
        _dayCtrls.remove(tag)?.dispose();
      }
    });
  }

  void _addRotatingDay() {
    setState(() {
      _draft = _draft.addRotatingDay();
      _open
        ..clear()
        ..add(_draft.days.last.tag);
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
              : Column(
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                        children: [
                          Row(
                            children: [
                              PvIconCircle(
                                icon: Icons.close_rounded,
                                semanticLabel: 'Close without saving',
                                onPressed: _close,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Semantics(
                                  header: true,
                                  child: Text(
                                    _isEdit ? 'Edit plan' : 'New plan',
                                    style: text.headlineSmall,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          PvField(
                            label: 'Plan name',
                            controller: _nameCtrl,
                            textInputAction: TextInputAction.done,
                            onChanged: (v) => _update(_draft.rename(v)),
                          ),
                          const SizedBox(height: 20),
                          Text('Start from', style: text.labelMedium),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final t in RoutineTemplate.all)
                                _Chip(
                                  label: t.key == 'blank' ? 'Blank' : t.name,
                                  onTap: () => _applyTemplate(t),
                                ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          Text('Schedule', style: text.labelMedium),
                          const SizedBox(height: 8),
                          PvSegmented<SchedulingMode>(
                            label: 'Schedule',
                            options: const [
                              (SchedulingMode.weekday, 'Weekdays'),
                              (SchedulingMode.rotating, 'Any order'),
                            ],
                            selected: _draft.mode,
                            onChanged: _setMode,
                          ),
                          const SizedBox(height: 16),
                          if (_draft.mode == SchedulingMode.weekday) ...[
                            Text('Training days · tap to add',
                                style: text.bodySmall!.copyWith(color: c.muted)),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 8,
                              children: [
                                for (final tag in kWeekTags)
                                  _DayToggle(
                                    label: _shortTag(tag).substring(0, 1),
                                    semanticLabel: _weekdayNames[tag]!,
                                    on: _draft.days.any((d) => d.tag == tag),
                                    onTap: () => _toggleWeekday(tag),
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 16),
                          for (var i = 0; i < n; i++) ...[
                            _dayCard(i),
                            const SizedBox(height: 12),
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
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!_draft.isValid)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(
                                'Add a name and at least one day',
                                style: text.bodySmall!.copyWith(color: c.muted),
                              ),
                            ),
                          PvPillButton(
                            label: _saving
                                ? 'Saving…'
                                : 'Save plan · $n ${n == 1 ? 'day' : 'days'}',
                            expand: true,
                            onPressed: _draft.isValid && !_saving ? _save : null,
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

  Widget _dayCard(int i) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final day = _draft.days[i];
    final open = _open.contains(day.tag);
    final sets = day.exercises.fold(0, (s, e) => s + e.sets);
    final count = day.exercises.length;
    return PvCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: c.primarySoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(_shortTag(day.tag),
                    style: text.labelMedium!.copyWith(color: c.ink)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _dayCtrl(day),
                  style: text.titleSmall,
                  onChanged: (v) => _update(_draft.renameDay(i, v)),
                  decoration: const InputDecoration(
                    hintText: 'Name this day',
                    isDense: true,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                ),
              ),
              IconButton(
                tooltip: open ? 'Collapse day' : 'Expand day',
                icon: Icon(open
                    ? Icons.expand_less_rounded
                    : Icons.expand_more_rounded),
                onPressed: () => setState(
                    () => open ? _open.remove(day.tag) : _open.add(day.tag)),
              ),
            ],
          ),
          if (!open)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 4),
              child: Text(
                '$count ${count == 1 ? 'exercise' : 'exercises'} · $sets sets',
                style: text.bodySmall!.copyWith(color: c.muted),
              ),
            )
          else ...[
            ReorderableListView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              onReorderItem: (from, to) =>
                  _update(_draft.moveExercise(i, from, to)),
              children: [
                for (var j = 0; j < day.exercises.length; j++)
                  _exerciseRow(i, j, key: ValueKey('ex-${day.tag}-$j-${day.exercises[j].name}')),
              ],
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _DashedButton(
                label: '+ Add exercises',
                onTap: () => _addExercises(i),
              ),
            ),
          ],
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
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          ReorderableDragStartListener(
            index: j,
            child: Semantics(
              label: 'Reorder ${e.name}',
              child: Icon(Icons.drag_indicator_rounded, color: c.muted),
            ),
          ),
          const SizedBox(width: 6),
          PvExerciseCover(exerciseName: e.name, size: 46, radius: 14, toneIndex: j),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.name,
                    style: text.titleSmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis),
                Text('${e.repsMin}–${e.repsMax} reps',
                    style: text.bodySmall!.copyWith(color: c.muted)),
              ],
            ),
          ),
          PvStepper(
            value: e.sets,
            semanticNoun: 'sets',
            onChanged: (v) => _update(_draft.setSets(i, j, v)),
          ),
          PopupMenuButton<String>(
            tooltip: 'Options for ${e.name}',
            onSelected: (_) => _update(_draft.removeExercise(i, j)),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'remove', child: Text('Remove')),
            ],
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    return Material(
      color: c.card,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Text(label, style: text.labelMedium!.copyWith(color: c.ink)),
          ),
        ),
      ),
    );
  }
}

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
      child: SizedBox(
        width: 48,
        height: 48,
        child: Center(
          child: Material(
            color: on ? c.primary : c.card,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: 42,
                height: 42,
                child: Center(
                  child: Text(label,
                      style: text.labelLarge!
                          .copyWith(color: on ? c.onPrimary : c.ink)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedButton extends StatelessWidget {
  const _DashedButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    return CustomPaint(
      painter: _DashPainter(c.primary),
      child: Material(
        color: c.card.withValues(alpha: 0),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: SizedBox(
            height: 48,
            width: double.infinity,
            child: Center(
              child: Text(label,
                  style: text.labelLarge!.copyWith(color: c.primary)),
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
      ..addRRect(RRect.fromRectAndRadius(
          Offset.zero & size, const Radius.circular(18)));
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 6), paint);
        d += 11;
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}
