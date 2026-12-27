import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../theme/lockout_colors.dart';
import '../theme/lockout_shapes.dart';
import '../widgets/pv/pv.dart';
import '../widgets/house/nv_expressive.dart';
import '../widgets/house/nv_food_picker.dart';
import '../widgets/house/nv_button.dart';
import '../widgets/house/nv_feedback.dart';
import '../models/models.dart';
import '../services/database_service.dart';
import '../services/numeric_guard.dart';
import '../services/burn_service.dart';
import '../services/goal_service.dart';


/// Thousands-grouped kcal, as the design shows ("1,758").
final NumberFormat _kcal = NumberFormat.decimalPattern('en');

class FoodTab extends StatefulWidget {
  final VoidCallback? onOpenSettings;
  // Non-const constructor: see "Why some constructors in this app are
  // not const" at the top of lib/widgets/day_block.dart.
  // ignore: prefer_const_constructors_in_immutables
  FoodTab({super.key, this.onOpenSettings});

  @override
  State<FoodTab> createState() => FoodTabState();
}

class FoodTabState extends State<FoodTab> {
  static const List<String> mealSlots = [
    'Breakfast',
    'Lunch',
    'Dinner',
    'Snacks',
  ];

  List<FoodEntry> _foodLogs = [];
  int _targetKcal = DatabaseService.defaultCalorieTarget;
  double _burnedKcal = 0;
  bool _countBurn = true;

  /// Protein, carb and fat targets in grams from the nutrition plan.
  (int, int, int)? _macroTargets;
  bool _isLoading = true;
  DateTime _date = DateTime.now();
  String? _loadError;
  int _loadRevision = 0;
  String get _dateKey => DateFormat('yyyy-MM-dd').format(_date);

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  /// Called by MainScreen when this tab becomes visible again.
  Future<void> reload() => _loadData();

  Future<void> _loadData() async {
    final revision = ++_loadRevision;
    try {
    final db = DatabaseService.instance;
    final dateToday = _dateKey;
    final rows = await db.getFoodLogsForDate(dateToday);
    // Resolved through GoalService — the single place Ruling A's "plan
    // value first, then the manual override, then the default" order lives
    // — so this can never disagree with what HOME shows for the same day.
    final snapshot = await GoalService.instance.snapshot();
    final sessions = await db.getSessionLogsForDate(dateToday);
    final burned = BurnService.totals(sessions, now: _date).todayKcal;
    final countBurn = await BurnService.countsInBudget();

    if (!mounted || revision != _loadRevision) return;
    setState(() {
      _foodLogs = rows.map(FoodEntry.fromMap).toList();
      _targetKcal = snapshot.calorieTarget;
      _burnedKcal = burned;
      _countBurn = countBurn;
      final plan = snapshot.nutrition;
      _macroTargets = plan == null
          ? null
          : (plan.proteinG, plan.carbG, plan.fatG);
      _isLoading = false;
      _loadError = null;
    });
    } catch (_) {
      if (!mounted || revision != _loadRevision) return;
      setState(() {
        _isLoading = false;
        _loadError = 'Food could not be loaded. Please try again.';
      });
    }
  }

  int get _totalKcal => _foodLogs.fold(0, (sum, item) => sum + item.kcal);
  double get _totalProtein => _foodLogs.fold(0.0, (s, i) => s + i.proteinG);
  double get _totalCarb => _foodLogs.fold(0.0, (s, i) => s + i.carbG);
  double get _totalFat => _foodLogs.fold(0.0, (s, i) => s + i.fatG);

  /// Meal slot suggested from the clock, so the common case needs no tap.
  String get _defaultSlot {
    final h = DateTime.now().hour;
    if (h < 11) return 'Breakfast';
    if (h < 16) return 'Lunch';
    if (h < 21) return 'Dinner';
    return 'Snacks';
  }

  /// Catalog picker first, then a confirm sheet with everything prefilled and
  /// still editable — a catalog figure is a starting point, not a fact.
  Future<void> _addFood() => _addFoodForSlot(_defaultSlot);

  Future<void> _addFoodForSlot(String slot) async {
    final picked = await showFoodPicker(context);
    if (picked == null || !mounted) return;
    final saved = await showNvEditor<bool>(
      context: context,
      title: 'Log food',
      builder: (_) =>
          _LogMealForm(picked: picked, defaultSlot: slot, date: _dateKey),
    );
    if (saved == true && mounted) await reload();
  }

  Future<void> _editFood(FoodEntry entry) async {
    final saved = await showNvEditor<bool>(
      context: context,
      title: 'Edit food',
      builder: (_) => _LogMealForm(
        picked: PickedFood(
          name: entry.name,
          kcal: entry.kcal,
          proteinG: entry.proteinG,
          carbG: entry.carbG,
          fatG: entry.fatG,
        ),
        defaultSlot: entry.mealSlot,
        date: entry.dateStr,
        existing: entry,
      ),
    );
    if (saved == true && mounted) await reload();
  }

  /// Same gap Task 9 left BODY's body-log delete with (Finding 3 / Ruling
  /// F): a single tap on a ~36dp target destroys a logged entry with no
  /// confirmation. Deletes immediately, then offers a few seconds to
  /// reverse it through the same `showUndoBanner` BODY uses, rather than a
  /// second, lookalike implementation of the same idea.
  Future<void> _deleteEntry(FoodEntry entry) async {
    await DatabaseService.instance.deleteFoodLog(entry.id);
    if (!mounted) return;
    await reload();
    if (!mounted) return;

    showNvUndo(
      context,
      message: '${entry.name} deleted',
      onUndo: () => _restoreEntry(entry),
    );
  }

  /// Re-inserts [entry] with its original id and every field intact —
  /// `insertFoodLog` uses `ConflictAlgorithm.replace`, so this is a true
  /// restore, not a near-copy with a freshly minted id.
  Future<void> _restoreEntry(FoodEntry entry) async {
    await DatabaseService.instance.insertFoodLog(entry.toMap());
    if (!mounted) return;
    await reload();
  }

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    if (_isLoading) {
      return Material(
        color: c.canvas,
        child: const Center(child: CircularProgressIndicator()),
      );
    }
    final text = Theme.of(context).textTheme;
    final date = DateFormat('EEEE, d MMMM').format(_date);
    // Workout burn widens the day's budget (Cal AI / BitePal pattern) unless
    // the user turned that off in Settings > Nutrition.
    final showBurn = _countBurn && _burnedKcal > 0;
    final budget = showBurn ? _targetKcal + _burnedKcal.round() : _targetKcal;
    final remaining = BurnService.remainingKcal(
      target: _targetKcal,
      eaten: _totalKcal,
      burned: _burnedKcal,
      countBurn: _countBurn,
    )!;
    final allSlots = [
      ...mealSlots,
      if (_foodLogs.any((f) => !mealSlots.contains(f.mealSlot))) 'Other',
    ];
    final macroTotal = _totalProtein + _totalCarb + _totalFat;
    double share(double g) => macroTotal <= 0 ? 0 : g / macroTotal;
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              date,
                              style: _fs(context, 13, FontWeight.w600, c.muted),
                            ),
                          ),
                          const SizedBox(width: 4),
                          _DayChevron(
                            key: const ValueKey('previous-food-day'),
                            icon: Icons.chevron_left_rounded,
                            label: 'Previous day',
                            onTap: () {
                              setState(
                                () => _date = _date.subtract(
                                  const Duration(days: 1),
                                ),
                              );
                              reload();
                            },
                          ),
                          _DayChevron(
                            key: const ValueKey('next-food-day'),
                            icon: Icons.chevron_right_rounded,
                            label: 'Next day',
                            onTap: () {
                              setState(
                                () => _date = _date.add(
                                  const Duration(days: 1),
                                ),
                              );
                              reload();
                            },
                          ),
                        ],
                      ),
                      Semantics(
                        header: true,
                        child: Text(
                          'Food',
                          style: _fs(
                            context,
                            30,
                            FontWeight.w800,
                            c.ink,
                            letterSpacing: -0.9,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Stack(
                  alignment: Alignment.center,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: c.shadow,
                      ),
                      child: const SizedBox(width: 44, height: 44),
                    ),
                    PvIconCircle(
                      key: const ValueKey('food-search'),
                      icon: Icons.search_rounded,
                      semanticLabel: 'Search foods',
                      onPressed: _addFood,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),
            PvCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  Semantics(
                    key: const ValueKey('food-gauge'),
                    label: remaining >= 0
                        ? '$remaining kcal left'
                        : '${-remaining} kcal over target',
                    excludeSemantics: true,
                    child: SizedBox(
                      width: 230,
                      height: 128,
                      child: Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.topCenter,
                        children: [
                          CustomPaint(
                            size: const Size(230, 128),
                            painter: _SunArcPainter(
                              fraction: budget <= 0 ? 0 : _totalKcal / budget,
                              track: c.track,
                              start: c.glowStart,
                              end: c.glowEnd,
                            ),
                          ),
                          Positioned(
                            // 70dp from the card top in the artboard, less
                            // the card's 18dp padding.
                            top: 52,
                            child: Column(
                              children: [
                                Text(
                                  _kcal.format(remaining.abs()),
                                  style: _fs(
                                    context,
                                    34,
                                    FontWeight.w800,
                                    c.ink,
                                    letterSpacing: -1.02,
                                  ),
                                ),
                                Text(
                                  remaining >= 0 ? 'kcal left' : 'kcal over',
                                  style: _fs(
                                    context,
                                    12,
                                    FontWeight.w700,
                                    c.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _GaugeStat(value: _kcal.format(_targetKcal), label: 'Target'),
                      _GaugeStat(value: _kcal.format(_totalKcal), label: 'Eaten'),
                      if (showBurn)
                        _GaugeStat(
                          key: const ValueKey('food-burn'),
                          value: '+${_kcal.format(_burnedKcal.round())}',
                          label: 'Workout',
                          color: c.success,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _MacroTile(
                      fill: c.tileBlue,
                      label: 'Protein',
                      grams: _totalProtein,
                      target: _macroTargets?.$1,
                      share: share(_totalProtein),
                      bar: c.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _MacroTile(
                      fill: c.tileYellow,
                      label: 'Carbs',
                      grams: _totalCarb,
                      target: _macroTargets?.$2,
                      share: share(_totalCarb),
                      bar: _deep(context, c.tileYellow),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _MacroTile(
                      fill: c.tilePeach,
                      label: 'Fat',
                      grams: _totalFat,
                      target: _macroTargets?.$3,
                      share: share(_totalFat),
                      bar: c.warm,
                    ),
                  ),
                ],
              ),
            ),
            if (_loadError != null) ...[
              const SizedBox(height: 16),
              Text(_loadError!, style: TextStyle(color: c.ink)),
              const SizedBox(height: 8),
              PvPillButton(
                label: 'Try again',
                tone: PvPillTone.soft,
                onPressed: reload,
              ),
            ],
            for (var i = 0; i < allSlots.length; i++)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: _mealCard(allSlots[i], i, c, text),
              ),
          ],
        ),
      ),
    );
  }

  Widget _mealCard(String slot, int i, LockoutColors c, TextTheme text) {
    final entries = _foodLogs
        .where(
          (f) => slot == 'Other'
              ? !mealSlots.contains(f.mealSlot)
              : f.mealSlot == slot,
        )
        .toList();
    final kcal = entries.fold<int>(0, (sum, f) => sum + f.kcal);
    final names = entries.map((e) => e.name).join(', ');
    final tint = [c.tileYellow, c.tileBlue, c.tileLilac, c.tilePeach][i % 4];
    final iconColor = [
      _deep(context, c.tileYellow),
      c.primary,
      _deep(context, c.tileLilac),
      c.warm,
    ][i % 4];
    final icon = [
      Icons.wb_sunny_outlined,
      Icons.rice_bowl_outlined,
      Icons.dark_mode_outlined,
      Icons.apple_outlined,
      Icons.restaurant_rounded,
    ][i % 5];
    return PvCard(
      radius: 22,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, size: 22, color: iconColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      slot,
                      style: _fs(context, 15, FontWeight.w800, c.ink),
                    ),
                    Text(
                      entries.isEmpty
                          ? 'Nothing logged yet'
                          : '$names · $kcal kcal',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _fs(context, 12, FontWeight.w600, c.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              PvIconCircle(
                key: ValueKey('add-$slot'),
                icon: Icons.add_rounded,
                semanticLabel: 'Add to $slot',
                size: 38,
                background: c.primary,
                foreground: c.onPrimary,
                onPressed: () => _addFoodForSlot(slot),
              ),
            ],
          ),
          for (final entry in entries)
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _editFood(entry),
              child: Padding(
                padding: const EdgeInsets.only(left: 58, top: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entry.name,
                            style: text.bodyMedium?.copyWith(color: c.ink),
                          ),
                          Text(
                            '${entry.kcal} kcal · ${_num(entry.proteinG)} g protein',
                            style: text.bodySmall?.copyWith(color: c.muted),
                          ),
                        ],
                      ),
                    ),
                    Tooltip(
                      message: 'Delete ${entry.name}',
                      child: PvIconCircle(
                        icon: Icons.close_rounded,
                        semanticLabel: 'Delete ${entry.name}',
                        size: 32,
                        background: c.track,
                        onPressed: () => _deleteEntry(entry),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Artboard type: a fixed px size and weight on the body font.
TextStyle _fs(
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

/// The deep ink of a pastel tile's hue (the artboard's gold on yellow and
/// violet on lilac), derived from the theme so dark mode follows.
Color _deep(BuildContext context, Color tile) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return HSLColor.fromColor(tile).withLightness(dark ? .7 : .38).toColor();
}

/// Small chevron beside the date line that steps the day.
class _DayChevron extends StatelessWidget {
  const _DayChevron({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 16,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Icon(icon, size: 18, color: c.muted),
        ),
      ),
    );
  }
}

/// The artboard's half arc: r=95 around (115,118) in a 230x128 box, an 18dp
/// round-capped stroke on the track, filled with the sunset gradient.
class _SunArcPainter extends CustomPainter {
  _SunArcPainter({
    required this.fraction,
    required this.track,
    required this.start,
    required this.end,
  });

  final double fraction;
  final Color track;
  final Color start;
  final Color end;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 18.0;
    const radius = 95.0;
    final center = Offset(size.width / 2, size.height - 10);
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, math.pi, math.pi, false, paint..color = track);
    final f = fraction.isFinite ? fraction.clamp(0.0, 1.0) : 0.0;
    if (f <= 0) return;
    paint.shader = LinearGradient(
      colors: [start, end],
    ).createShader(Rect.fromLTRB(rect.left, rect.top, rect.right, center.dy));
    canvas.drawArc(rect, math.pi, math.pi * f, false, paint);
  }

  @override
  bool shouldRepaint(_SunArcPainter old) =>
      old.fraction != fraction ||
      old.track != track ||
      old.start != start ||
      old.end != end;
}

class _GaugeStat extends StatelessWidget {
  const _GaugeStat({
    super.key,
    required this.value,
    required this.label,
    this.color,
  });

  final String value;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    // Flexible keeps the artboard's space-around spacing while the row fits
    // and lets a stat shrink instead of overflowing at large text sizes.
    return Flexible(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: _fs(context, 15, FontWeight.w800, color ?? c.ink),
          ),
          Text(label, style: _fs(context, 12, FontWeight.w600, c.muted)),
        ],
      ),
    );
  }
}

class _MacroTile extends StatelessWidget {
  const _MacroTile({
    required this.fill,
    required this.label,
    required this.grams,
    required this.target,
    required this.share,
    required this.bar,
  });

  final Color fill;
  final String label;
  final double grams;

  /// Daily target in grams from the nutrition plan; null when there is none,
  /// and the bar then shows this macro's share of today's total instead.
  final int? target;
  final double share;
  final Color bar;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final t = target;
    final fraction = t != null && t > 0 ? grams / t : share;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: _fs(context, 12, FontWeight.w700, c.onTile)),
            const SizedBox(height: 6),
            Text(
              t != null && t > 0 ? '${_num(grams)} / ${t}g' : '${_num(grams)} g',
              style: _fs(context, 16, FontWeight.w800, c.onTile),
            ),
            const Spacer(),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: SizedBox(
                height: 6,
                child: LinearProgressIndicator(
                  value: fraction.isFinite ? fraction.clamp(0.0, 1.0) : 0,
                  backgroundColor: c.card.withValues(alpha: 0.7),
                  valueColor: AlwaysStoppedAnimation(bar),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One decimal place, trimmed to a whole number when exact. Library-level
/// rather than a method on [FoodTabState] — [_LogMealFormState] is an
/// unrelated widget's `State` and had no business reaching into that one.
String _num(double v) =>
    v % 1 == 0 ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

// --- FORM WIDGET ---
//
// Owns its own controllers/state as a `StatefulWidget` rather than a builder
// closure fed hoisted `TextEditingController`s — see the doc block at
// routines_tab.dart:807-827 for why: `showLockoutSheet`'s `builder` is
// re-invoked on every drag-driven rebuild of the sheet's own state, so a
// controller created inside the builder gets silently recreated (losing
// typed input), and a controller hoisted into the calling method and
// disposed in a `finally` around the awaited sheet Future gets disposed
// ~200ms before the sheet's exit animation finishes removing it from the
// tree, producing a use-after-dispose. Tying the controllers' lifecycle to
// `State.dispose()` avoids both.
class _LogMealForm extends StatefulWidget {
  final PickedFood picked;
  final String defaultSlot;
  final String date;
  final FoodEntry? existing;

  const _LogMealForm({
    required this.picked,
    required this.defaultSlot,
    required this.date,
    this.existing,
  });

  @override
  State<_LogMealForm> createState() => _LogMealFormState();
}

class _LogMealFormState extends State<_LogMealForm> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _kcalCtrl;
  late final TextEditingController _proteinCtrl;
  late final TextEditingController _carbCtrl;
  late final TextEditingController _fatCtrl;
  late String _slot;
  bool _saving = false;
  double _servings = 1;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.picked.name);
    _kcalCtrl = TextEditingController(text: widget.picked.kcal.toString());
    _proteinCtrl = TextEditingController(text: _num(widget.picked.proteinG));
    _carbCtrl = TextEditingController(text: _num(widget.picked.carbG));
    _fatCtrl = TextEditingController(text: _num(widget.picked.fatG));
    _slot = widget.defaultSlot;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _kcalCtrl.dispose();
    _proteinCtrl.dispose();
    _carbCtrl.dispose();
    _fatCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final kcal = int.tryParse(_kcalCtrl.text);
    final protein = NumericGuard.parse(_proteinCtrl.text, min: 0);
    final carb = NumericGuard.parse(_carbCtrl.text, min: 0);
    final fat = NumericGuard.parse(_fatCtrl.text, min: 0);
    if (_nameCtrl.text.trim().isEmpty ||
        kcal == null ||
        kcal < 0 ||
        protein == null ||
        carb == null ||
        fat == null) {
      setState(
        () => _error =
            'Enter a food name and valid, non-negative nutrition values.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await DatabaseService.instance.insertFoodLog(
        FoodEntry(
          id:
              widget.existing?.id ??
              DateTime.now().microsecondsSinceEpoch.toString(),
          dateStr: widget.date,
          mealSlot: _slot,
          name: _nameCtrl.text.trim(),
          kcal: kcal,
          proteinG: protein,
          carbG: carb,
          fatG: fat,
        ).toMap(),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Food not saved. Your changes are still here. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    void changeServing(double next) {
      if (next < .25) return;
      setState(() {
        _servings = next;
        _kcalCtrl.text = (widget.picked.kcal * next).round().toString();
        _proteinCtrl.text = _num(widget.picked.proteinG * next);
        _carbCtrl.text = _num(widget.picked.carbG * next);
        _fatCtrl.text = _num(widget.picked.fatG * next);
      });
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const NvIconBadge(
              icon: Icons.restaurant_rounded,
              shape: LockoutShape.bun,
              size: 64,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                widget.picked.name,
                style: theme.textTheme.headlineMedium,
              ),
            ),
          ],
        ),
        if (widget.picked.ingredients.isNotEmpty) ...[
          const NvHeading('Ingredients assumed'),
          NvSurface(
            tone: NvTone.secondary,
            child: Text(widget.picked.ingredients),
          ),
        ],
        if (widget.existing == null && widget.picked.kcal > 0) ...[
          const NvHeading('Serving size'),
          Text(widget.picked.serving, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 12),
          NvSurface(
            tone: NvTone.primary,
            child: Row(
              children: [
                NvShapeButton(
                  icon: Icons.remove_rounded,
                  label: 'Fewer servings',
                  onPressed: () => changeServing(_servings - .25),
                  tone: NvTone.surface,
                ),
                Expanded(
                  child: Text(
                    '${_num(_servings)} servings',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                NvShapeButton(
                  icon: Icons.add_rounded,
                  label: 'More servings',
                  onPressed: () => changeServing(_servings + .25),
                  tone: NvTone.surface,
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 24),
        NvField(label: 'Food name', controller: _nameCtrl),
        const SizedBox(height: 16),
        NvField(
          label: 'Calories (kcal)',
          controller: _kcalCtrl,
          keyboardType: TextInputType.number,
        ),
        const SizedBox(height: 16),
        NvField(
          label: 'Protein (g)',
          controller: _proteinCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const SizedBox(height: 16),
        NvField(
          label: 'Carbs (g)',
          controller: _carbCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const SizedBox(height: 16),
        NvField(
          label: 'Fat (g)',
          controller: _fatCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const NvHeading('Meal'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final slot in FoodTabState.mealSlots)
              ChoiceChip(
                label: Text(slot),
                selected: _slot == slot,
                onSelected: (_) => setState(() => _slot = slot),
              ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: 16),
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        ],
        const SizedBox(height: 24),
        NvButton(
          variant: NvButtonVariant.filled,
          label: _saving ? 'Saving…' : 'Save food',
          large: true,
          onPressed: _saving ? null : _save,
        ),
        const SizedBox(height: 12),
        const Text('Adjust values to match your portion.'),
      ],
    );
  }
}
