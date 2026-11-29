import 'package:flutter/material.dart';

import '../../data/exercise_library.dart';
import '../../data/food_search.dart';
import '../../theme/lockout_colors.dart';
import '../../theme/lockout_motion.dart';
import '../pv/pv.dart';

class PickedExercise {
  final String name;
  final String muscleGroup;
  final int sets;
  final int repsMin;
  final int repsMax;
  const PickedExercise({
    required this.name,
    required this.muscleGroup,
    required this.sets,
    required this.repsMin,
    required this.repsMax,
  });
  factory PickedExercise.fromLibrary(LibraryExercise e) => PickedExercise(
    name: e.name,
    muscleGroup: e.muscleGroup,
    sets: e.defaultSets,
    repsMin: e.defaultRepsMin,
    repsMax: e.defaultRepsMax,
  );
  factory PickedExercise.custom(String name) => PickedExercise(
    name: name,
    muscleGroup: '',
    sets: 3,
    repsMin: 10,
    repsMax: 12,
  );
}

Future<PickedExercise?> showExercisePicker(BuildContext context) =>
    Navigator.of(context).push<PickedExercise>(
      MaterialPageRoute(builder: (_) => const NvExerciseCatalog()),
    );

Future<List<PickedExercise>?> showExercisesPicker(BuildContext context) =>
    Navigator.of(context).push<List<PickedExercise>>(
      MaterialPageRoute(
        builder: (_) => const NvExerciseCatalog(multiSelect: true),
      ),
    );

/// Soft Periwinkle exercise catalog: back circle and title, search field,
/// muscle-group pills, exercise cards with covers, and (multi-select) a
/// sticky ink confirm pill.
class NvExerciseCatalog extends StatefulWidget {
  final bool multiSelect;
  const NvExerciseCatalog({super.key, this.multiSelect = false});
  @override
  State<NvExerciseCatalog> createState() => _NvExerciseCatalogState();
}

class _NvExerciseCatalogState extends State<NvExerciseCatalog> {
  final _search = TextEditingController();
  String _query = '';
  String _group = 'All';
  final Map<String, PickedExercise> _selected = {};
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _toggle(LibraryExercise e) {
    if (!widget.multiSelect) {
      Navigator.of(context).pop(PickedExercise.fromLibrary(e));
      return;
    }
    setState(() {
      if (_selected.containsKey(e.name)) {
        _selected.remove(e.name);
      } else {
        _selected[e.name] = PickedExercise.fromLibrary(e);
      }
    });
  }

  void _addCustom() {
    final picked = PickedExercise.custom(_query.trim());
    if (!widget.multiSelect) {
      Navigator.of(context).pop(picked);
      return;
    }
    setState(() {
      _selected[picked.name] = picked;
      _search.clear();
      _query = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final source = _group == 'All'
        ? ExerciseLibrary.all
        : ExerciseLibrary.byGroup(_group);
    final results = _query.trim().isEmpty
        ? source
        : searchExercises(_query, source: source).map((h) => h.item).toList();
    final showCustom =
        _query.trim().isNotEmpty && ExerciseLibrary.findByName(_query) == null;
    final showConfirm = widget.multiSelect && _selected.isNotEmpty;

    return Scaffold(
      backgroundColor: c.canvas,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header: back circle, centred title (the builder header).
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
              child: Row(
                children: [
                  PvIconCircle(
                    icon: Icons.arrow_back_rounded,
                    semanticLabel: 'Back',
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        'Add exercises',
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
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
              child: _SearchField(
                controller: _search,
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  for (final group in ['All', ...ExerciseLibrary.muscleGroups])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _GroupChip(
                        key: ValueKey('exercise-group-$group'),
                        label: group,
                        selected: group == _group,
                        onTap: () => setState(() => _group = group),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 10),
              child: Text(
                '${results.length} exercises',
                style: text.labelMedium!.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: c.muted,
                ),
              ),
            ),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: results.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                'No matching exercises. Create your own below.',
                                textAlign: TextAlign.center,
                                style: text.bodyMedium!.copyWith(
                                  color: c.muted,
                                ),
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                            itemCount: results.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (_, i) {
                              final e = results[i];
                              return _ExerciseRow(
                                exercise: e,
                                index: i,
                                multiSelect: widget.multiSelect,
                                selected: _selected.containsKey(e.name),
                                onTap: () => _toggle(e),
                              );
                            },
                          ),
                  ),
                  // Canvas fade over the list's bottom edge.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 24,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [c.canvas.withValues(alpha: 0), c.canvas],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (showCustom)
              Padding(
                padding: EdgeInsets.fromLTRB(20, 4, 20, showConfirm ? 4 : 16),
                child: PvPillButton(
                  tone: PvPillTone.soft,
                  expand: true,
                  height: 52,
                  icon: Icons.add_rounded,
                  label: 'Create custom: ${_query.trim()}',
                  onPressed: _addCustom,
                ),
              ),
            if (showConfirm)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
                child: PvPillButton(
                  tone: PvPillTone.ink,
                  expand: true,
                  height: 56,
                  label:
                      'Add ${_selected.length} ${_selected.length == 1 ? 'exercise' : 'exercises'}',
                  onPressed: () =>
                      Navigator.of(context).pop(_selected.values.toList()),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// White 54dp search field, radius 18, card shadow, leading search icon.
class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.onChanged});
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(18),
        boxShadow: c.shadow,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
        child: Center(
          child: Semantics(
            label: 'Search exercises',
            textField: true,
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              style: text.titleSmall!.copyWith(color: c.ink),
              cursorColor: c.primary,
              decoration: InputDecoration(
                isDense: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: 'Name, muscle or equipment',
                hintStyle: text.titleSmall!.copyWith(color: c.muted),
                prefixIcon: Icon(Icons.search_rounded, color: c.muted),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 16,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 36dp hairline pill inside a 48dp tap target; selected is an ink fill.
class _GroupChip extends StatelessWidget {
  const _GroupChip({
    super.key,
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
        color: selected ? c.ink : c.primary.withValues(alpha: 0.25),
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
              color: selected ? c.ink : c.card.withValues(alpha: 0),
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
                      color: selected ? c.card : c.ink,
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

/// White radius-22 card: cover, name, "group · equipment", trailing circle.
class _ExerciseRow extends StatelessWidget {
  const _ExerciseRow({
    required this.exercise,
    required this.index,
    required this.multiSelect,
    required this.selected,
    required this.onTap,
  });
  final LibraryExercise exercise;
  final int index;
  final bool multiSelect;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final on = multiSelect && selected;
    return Semantics(
      button: true,
      selected: multiSelect ? selected : null,
      child: PvCard(
        radius: 22,
        padding: const EdgeInsets.all(10),
        onTap: onTap,
        child: Row(
          children: [
            PvExerciseCover(
              exerciseName: exercise.name,
              size: 56,
              radius: 18,
              toneIndex: index,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    exercise.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleSmall!.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: c.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${exercise.muscleGroup} · ${exercise.equipment}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelSmall!.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: c.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            ExcludeSemantics(
              child: AnimatedContainer(
                duration: LockoutMotion.effects.durationFor(context),
                curve: LockoutMotion.effects.curve,
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: on ? c.primary : c.ink,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  on ? Icons.check_rounded : Icons.add_rounded,
                  size: 20,
                  color: on ? c.onPrimary : c.card,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
