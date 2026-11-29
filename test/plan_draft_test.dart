import 'package:flutter_test/flutter_test.dart';
import 'package:lockout/data/routine_templates.dart';
import 'package:lockout/models/models.dart';
import 'package:lockout/services/plan_draft.dart';
import 'package:lockout/widgets/house/nv_exercise_picker.dart';

const _bench = PickedExercise(name: 'Barbell Bench Press', muscleGroup: 'Chest',
    sets: 4, repsMin: 6, repsMax: 10);
const _row = PickedExercise(name: 'T-Bar Row', muscleGroup: 'Back',
    sets: 3, repsMin: 8, repsMax: 12);

void main() {
  test('weekday toggles keep Saturday-first order', () {
    var d = const PlanDraft(name: 'P');
    d = d.toggleWeekday('MON').toggleWeekday('SAT').toggleWeekday('THU');
    expect(d.days.map((x) => x.tag), ['SAT', 'MON', 'THU']);
    d = d.toggleWeekday('MON');
    expect(d.days.map((x) => x.tag), ['SAT', 'THU']);
  });

  test('exercises add, reorder, remove and clamp sets', () {
    var d = const PlanDraft(name: 'P').toggleWeekday('SUN');
    d = d.addExercises(0, [_bench, _row]);
    expect(d.days[0].exercises.map((e) => e.name), ['Barbell Bench Press', 'T-Bar Row']);
    d = d.moveExercise(0, 1, 0);
    expect(d.days[0].exercises.first.name, 'T-Bar Row');
    d = d.setSets(0, 0, 0);
    expect(d.days[0].exercises.first.sets, 1);
    d = d.setSets(0, 0, 99);
    expect(d.days[0].exercises.first.sets, 20);
    d = d.removeExercise(0, 0);
    expect(d.days[0].exercises.single.name, 'Barbell Bench Press');
    expect(d.totalSets, 4);
  });

  test('validity needs a name and a day', () {
    expect(const PlanDraft().isValid, isFalse);
    expect(const PlanDraft(name: ' ').toggleWeekday('SUN').isValid, isFalse);
    expect(const PlanDraft(name: 'P').isValid, isFalse);
    expect(const PlanDraft(name: 'P').toggleWeekday('SUN').isValid, isTrue);
  });

  test('applying the PPL template fills days and keeps the typed name', () {
    final ppl = RoutineTemplate.all.firstWhere((t) => t.key == 'ppl');
    final d = const PlanDraft(name: 'Mine').applyTemplate(ppl);
    expect(d.name, 'Mine');
    expect(d.days.map((x) => x.tag), ['SAT', 'SUN', 'MON']);
    expect(d.days.first.exercises, isNotEmpty);
  });

  test('rotating days are numbered', () {
    final d = const PlanDraft(name: 'R', mode: SchedulingMode.rotating)
        .addRotatingDay().addRotatingDay();
    expect(d.days.map((x) => x.tag), ['D1', 'D2']);
  });

  test('drafts compare by value so unchanged edits are detectable', () {
    PlanDraft build() => const PlanDraft(name: 'P')
        .toggleWeekday('SUN')
        .renameDay(0, 'Chest')
        .addExercises(0, [_bench, _row]);
    final a = build();
    final b = build();
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a.days.first, b.days.first);
    expect(a.days.first.exercises.first, b.days.first.exercises.first);
    expect(a.setSets(0, 0, 5), isNot(a));
    expect(a.rename('Q'), isNot(a));
    expect(a.renameDay(0, 'Back'), isNot(a));
    expect(a.moveExercise(0, 1, 0), isNot(a));
  });

  test('toggling off a shared weekday removes only the last day with it', () {
    const d = PlanDraft(name: 'P', days: [
      DraftDay(id: 'a', tag: 'MON', name: 'Push'),
      DraftDay(id: 'b', tag: 'MON', name: 'Pull'),
    ]);
    final next = d.toggleWeekday('MON');
    expect(next.days.map((x) => x.id), ['a']);
    expect(d.removeDay(0).days.map((x) => x.id), ['b']);
  });

  test('new days get a stable local key that edits keep', () {
    var d = const PlanDraft(name: 'P').toggleWeekday('SUN').toggleWeekday('MON');
    final k0 = d.days[0].key;
    final k1 = d.days[1].key;
    expect(k0, isNot(k1));
    d = d.renameDay(0, 'Chest').addExercises(0, [_bench]).setSets(0, 0, 6);
    expect(d.days[0].key, k0);
    expect(d.days[1].key, k1);
    expect(const DraftDay(id: 'x', tag: 'SAT', name: '').key, 'x');
  });
}
