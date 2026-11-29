import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/backup_service.dart';
import '../services/display_units.dart';
import '../services/goal_service.dart';
import '../services/notification_service.dart';
import '../services/nutrition_planner.dart';
import '../services/profile_setup_service.dart';
import '../services/units.dart';
import '../theme/lockout_colors.dart';
import '../theme/theme_controller.dart';
import '../widgets/house/nv_dialog.dart';
import '../widgets/pv/pv.dart';
import 'plan_builder_screen.dart';

/// A plain centred message with an optional action, for the loading and
/// failure states the gate and the setup screen share.
class _StatusPage extends StatelessWidget {
  const _StatusPage({
    required this.title,
    this.message,
    this.action,
    this.onPressed,
  });

  final String title;
  final String? message;
  final String? action;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: c.canvas,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: text.titleLarge, textAlign: TextAlign.center),
                if (message != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    message!,
                    style: text.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                ],
                if (action != null) ...[
                  const SizedBox(height: 20),
                  PvPillButton(label: action!, onPressed: onPressed),
                ] else ...[
                  const SizedBox(height: 20),
                  SizedBox(
                    width: 160,
                    child: LinearProgressIndicator(
                      color: c.primary,
                      backgroundColor: c.track,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The app is not mounted until a valid saved profile exists.
class ProfileGate extends StatefulWidget {
  final Widget child;
  final ProfileSetupService? service;
  const ProfileGate({super.key, required this.child, this.service});
  @override
  State<ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends State<ProfileGate> {
  late Future<ProfileSetupState> _load;
  @override
  void initState() {
    super.initState();
    _load = (widget.service ?? ProfileSetupService()).load();
  }

  void _reload() {
    final next = (widget.service ?? ProfileSetupService()).load();
    setState(() {
      _load = next;
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<ProfileSetupState>(
    future: _load,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return _StatusPage(
          title: 'Could not load your profile',
          message: 'Your saved data has not been changed. Retry to continue.',
          action: 'Retry',
          onPressed: _reload,
        );
      }
      if (!snapshot.hasData) {
        return const _StatusPage(title: 'Loading your details…');
      }
      if (!snapshot.data!.needsSetup) return widget.child;
      return ProfileSetupScreen(onCompleted: _reload);
    },
  );
}

/// Required setup and the unified later profile editor use the same fields.
///
/// First launch: Welcome, three steps (You, Body & goal, Activity & review),
/// then Targets. Editing shows only the three steps.
class ProfileSetupScreen extends StatefulWidget {
  final VoidCallback onCompleted;
  final bool editing;
  final Future<ImportResult> Function()? restoreBackup;
  final Future<void> Function()? refreshReminders;
  const ProfileSetupScreen({
    super.key,
    required this.onCompleted,
    this.editing = false,
    this.restoreBackup,
    this.refreshReminders,
  });
  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen>
    with WidgetsBindingObserver {
  static const _textKeys = [
    'name',
    'age',
    'weight',
    'height_cm',
    'height_ft',
    'height_in',
    'target_weight',
    'weeks',
    'days',
  ];
  static const _last = ProfileSetupService.stepCount - 1;
  final _service = ProfileSetupService();
  final _scroll = ScrollController();
  final _fields = <String, TextEditingController>{};
  Map<String, String> _choices = {};
  String _baseline = '';
  int _step = 0;
  bool _loading = true,
      _busy = false,
      _applying = false,
      _submitted = false,
      _returnToReview = false,
      _finished = false,
      _draftFailed = false,
      _allowExit = false,
      _welcome = false,
      _targets = false;
  NutritionPlan? _plan;
  int? _targetKcal;
  String _doneName = '';
  String? _error;
  Future<void> _writes = Future.value();
  ProfileSetupDraft _draft({int? step}) => ProfileSetupDraft(
    step: step ?? _step,
    values: {
      ..._choices,
      for (final entry in _fields.entries) entry.key: entry.value.text.trim(),
    },
  );
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    for (final key in _textKeys) {
      _fields[key] = TextEditingController()..addListener(_changed);
    }
    unawaited(_load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final field in _fields.values) {
      field.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_loading && !_busy && !_finished) unawaited(_persist());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final state = await _service.load(editing: widget.editing);
      if (!mounted) return;
      _applying = true;
      for (final key in _textKeys) {
        _fields[key]!.text = state.draft[key];
      }
      _choices = Map.of(state.draft.values);
      _baseline = state.baseline;
      _step = state.draft.step;
      _applying = false;
      setState(() {
        _loading = false;
        _error = null;
        _submitted = false;
        _returnToReview = false;
        // A resumed draft past the first page skips the welcome.
        _welcome = !widget.editing && state.needsSetup && _step == 0;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Your saved details could not be loaded. Retry to continue.';
        });
      }
    }
  }

  void _changed() {
    if (_loading || _applying || _busy || _finished) return;
    setState(() {});
    unawaited(_persist());
  }

  Future<void> _persist({int? page}) {
    if (_loading || _finished || _baseline.isEmpty) return Future.value();
    final draft = _draft(step: page);
    final baseline = _baseline;
    _writes = _writes
        .then((_) async {
          if (_finished) return;
          await _service.saveDraft(
            draft,
            baseline: baseline,
            editing: widget.editing,
          );
          _draftFailed = false;
        })
        .catchError((Object error) {
          _draftFailed = true;
          if (mounted && !_finished) {
            setState(
              () => _error =
                  'Your draft could not be saved. Your inputs are still here. Continue to retry.',
            );
          }
        });
    return _writes;
  }

  void _choose(String key, String? value) {
    if (_busy) return;
    _choices[key] = value ?? '';
    _changed();
  }

  String _number(double value) =>
      value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  void _weightUnit(String? unit) {
    if (unit == null || unit == _draft().weightUnit) return;
    final old = _draft();
    _applying = true;
    for (final entry in {
      'weight': old.weightKg,
      'target_weight': old.targetKg,
    }.entries) {
      if (entry.value != null) {
        _fields[entry.key]!.text = _number(
          unit == 'lb' ? Units.kgToLb(entry.value!) : entry.value!,
        );
      }
    }
    _choices['weight_unit'] = unit;
    _applying = false;
    _changed();
  }

  void _heightUnit(String? unit) {
    if (unit == null || unit == _draft().heightUnit) return;
    final cm = _draft().heightCm;
    _applying = true;
    if (cm != null) {
      _fields['height_cm']!.text = _number(cm);
      final split = Units.cmToFeetInches(cm);
      _fields['height_ft']!.text = '${split.feet}';
      _fields['height_in']!.text = _number(split.inches);
    }
    _choices['height_unit'] = unit;
    _applying = false;
    _changed();
  }

  String? get _direction {
    final d = _draft();
    if (d.weightKg == null || d.targetKg == null) {
      return _choices['goal_intent'];
    }
    final delta = d.targetKg! - d.weightKg!;
    return delta.abs() < .5
        ? 'maintain'
        : delta < 0
        ? 'lose'
        : 'gain';
  }

  void _goal(String? value) {
    if (value == null) return;
    final d = _draft();
    _applying = true;
    _choices['goal_intent'] = value;
    if (value == 'maintain') {
      _fields['target_weight']!.text = _fields['weight']!.text;
    } else if (d.weightKg != null &&
        d.targetKg != null &&
        ((value == 'lose' && d.targetKg! >= d.weightKg!) ||
            (value == 'gain' && d.targetKg! <= d.weightKg!))) {
      _fields['target_weight']!.clear();
    }
    _applying = false;
    _changed();
  }

  Future<void> _move(int page, {bool returnToReview = false}) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    await _persist(page: page);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!_draftFailed) {
        _step = page;
        _submitted = false;
        _error = null;
        _returnToReview = returnToReview;
      }
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _back() async {
    if (_busy) return;
    if (_targets) {
      widget.onCompleted();
      return;
    }
    if (_returnToReview) {
      await _move(_last);
      return;
    }
    if (_step > 0) {
      await _move(_step - 1);
      return;
    }
    if (widget.editing) {
      await _persist();
      if (!mounted) return;
      setState(() => _allowExit = true);
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) Navigator.of(context).pop();
      return;
    }
    if (!_welcome) {
      await _persist();
      if (mounted) setState(() => _welcome = true);
      return;
    }
    await _persist();
    if (mounted) await SystemNavigator.pop();
  }

  Future<void> _next() async {
    if (_busy || _finished) return;
    setState(() => _submitted = true);
    if (_step == _last) {
      await _finish();
      return;
    }
    if (_draft().errorsAt(_step).isNotEmpty) return;
    await _move(_returnToReview ? _last : _step + 1);
  }

  Future<void> _finish() async {
    final draft = _draft();
    final errors = draft.errors;
    if (errors.isNotEmpty) {
      final page = List.generate(
        ProfileSetupService.stepCount,
        (i) => i,
      ).firstWhere((i) => draft.errorsAt(i).isNotEmpty);
      if (page != _step) await _move(page, returnToReview: true);
      if (mounted) setState(() => _submitted = true);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      await _writes;
      await _service.complete(
        draft,
        expectedBaseline: _baseline,
        editing: widget.editing,
      );
      DisplayUnits.weightUnit.value = draft.weightUnit;
      if (!mounted) return;
      _finished = true;
      _allowExit = true;
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Your profile could not be saved. Your details are still here. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!_finished || !mounted) return;
    if (widget.editing) {
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) widget.onCompleted();
      return;
    }
    // First launch ends on the targets page; the profile is already saved,
    // so a failure to compute targets only hides the numbers.
    NutritionPlan? plan;
    int? kcal;
    try {
      final snap = await GoalService.instance.snapshot();
      plan = snap.nutrition;
      kcal = snap.calorieTarget;
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _targets = true;
      _plan = plan;
      _targetKcal = kcal;
      _doneName = draft['name'].trim();
    });
  }

  Future<void> _buildPlan() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const PlanBuilderScreen()),
    );
    if (mounted) widget.onCompleted();
  }

  Future<void> _restore() async {
    if (_busy) return;
    final confirmed = await showNvDestructiveDialog(
      context: context,
      title: 'Restore backup?',
      body:
          'A validated backup replaces any data already on this device, including this setup draft.',
      confirmLabel: 'Choose backup',
    );
    if (!confirmed || !mounted) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      await _writes;
      final result =
          await (widget.restoreBackup?.call() ??
              BackupService.instance.pickAndImport());
      if (!mounted) return;
      if (!result.ok) {
        if (result.message != 'Import cancelled.') {
          setState(() => _error = result.message);
        }
        return;
      }
      await DisplayUnits.load();
      await ThemeController.instance.load();
      try {
        await (widget.refreshReminders?.call() ??
            NotificationService.instance.rescheduleAll());
      } catch (_) {
        /* Settings exposes reminder recovery after restore. */
      }
      final state = await _service.load();
      if (!mounted) return;
      if (!state.needsSetup) {
        _finished = true;
        widget.onCompleted();
      } else {
        await _load();
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Backup could not be restored. Your setup details are still here.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // --- PIECES ---
  //
  // Sizes, radii, colours and copy follow docs/design/soft-periwinkle-preview
  // (Welcome, OnbYou, OnbBody, OnbActivity, OnbDone) 1:1, CSS px as dp.

  String? _errorText(String key) =>
      _submitted ? _draft().errors[key] : null;

  Widget _errorLine(String key) {
    final message = _errorText(key);
    if (message == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8, left: 4),
      child: Text(
        message,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.error,
        ),
      ),
    );
  }

  TextStyle _s(double size, FontWeight weight, {Color? color, double? h}) =>
      Theme.of(context).textTheme.bodyMedium!.copyWith(
        fontSize: size,
        fontWeight: weight,
        color: color ?? LockoutColors.of(context).ink,
        height: h,
        letterSpacing: 0,
      );

  /// `.lb`: 13px w700 muted.
  TextStyle get _lb =>
      _s(13, FontWeight.w700, color: LockoutColors.of(context).muted);

  Widget _input(
    String key,
    String label, {
    String? errorKey,
    bool decimal = false,
    String? suffix,
    TextInputType? keyboard,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PvField(
        controller: _fields[key]!,
        label: label,
        suffix: suffix,
        style: PvFieldStyle.large,
        keyboardType:
            keyboard ?? TextInputType.numberWithOptions(decimal: decimal),
        textInputAction: TextInputAction.next,
      ),
      _errorLine(errorKey ?? key),
    ],
  );

  /// `.tile`: white radius-22 tile, label, 24px w800 value, footer.
  Widget _tile(
    String key,
    String label, {
    String? errorKey,
    Widget? footer,
    bool decimal = true,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PvField(
        controller: _fields[key]!,
        label: label,
        style: PvFieldStyle.tile,
        footer: footer,
        keyboardType: TextInputType.numberWithOptions(decimal: decimal),
        textInputAction: TextInputAction.next,
      ),
      _errorLine(errorKey ?? key),
    ],
  );

  /// `.u`: track pill holding two 11px w800 unit buttons.
  Widget _unitToggle(
    String label,
    List<String> units,
    String selected,
    ValueChanged<String> onChanged,
  ) {
    final c = LockoutColors.of(context);
    return Semantics(
      label: label,
      container: true,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: c.track,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < units.length; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Semantics(
                inMutuallyExclusiveGroup: true,
                selected: units[i] == selected,
                button: true,
                label: units[i],
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(units[i]),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: units[i] == selected
                          ? c.card
                          : c.card.withValues(alpha: 0),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      units[i],
                      style: _s(
                        11,
                        FontWeight.w800,
                        color: units[i] == selected ? c.ink : c.muted,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Step label, 30px w800 title and optional 14px muted body.
  Widget _title(String title, [String? body]) {
    final c = LockoutColors.of(context);
    final n = _step + 1;
    final total = ProfileSetupService.stepCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.editing
              ? 'Edit profile · Step $n of $total'
              : 'Step $n of $total',
          style: _s(13, FontWeight.w800, color: c.primary),
        ),
        const SizedBox(height: 6),
        Semantics(
          header: true,
          child: Text(
            title,
            style: _s(30, FontWeight.w800, h: 1.15).copyWith(
              letterSpacing: -0.9,
            ),
          ),
        ),
        if (body != null) ...[
          const SizedBox(height: 6),
          Text(
            body,
            style: _s(14, FontWeight.w500, color: c.muted, h: 1.5),
          ),
        ],
      ],
    );
  }

  Duration get _fade => MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 200);

  /// `.opt`: 110dp option card with a 44dp icon disc.
  Widget _sexOption(String value, String label, IconData icon) {
    final c = LockoutColors.of(context);
    final selected = _choices['sex'] == value;
    final (Color disc, Color glyph) = selected
        ? (c.primary, c.onPrimary)
        : value == 'female'
        ? (c.tilePeach, c.warm)
        : (c.tileBlue, c.primary);
    return Expanded(
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        selected: selected,
        button: true,
        label: label,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _choose('sex', value),
          child: AnimatedContainer(
            duration: _fade,
            height: 110,
            decoration: _cardBox(24, selected: selected),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: disc,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 20, color: glyph),
                ),
                const SizedBox(height: 8),
                Text(label, style: _s(15, FontWeight.w800)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _you() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _title(
        'Tell us about you',
        'We use this to estimate your daily calories. It never leaves your phone.',
      ),
      const SizedBox(height: 18),
      _input(
        'name',
        'What should we call you?',
        keyboard: TextInputType.name,
      ),
      const SizedBox(height: 18),
      _input('age', 'Age'),
      const SizedBox(height: 18),
      Text('Sex, for the calorie formula', style: _lb),
      const SizedBox(height: 8),
      Semantics(
        label: 'Sex, for the calorie formula',
        container: true,
        child: Row(
          children: [
            _sexOption('male', 'Male', Icons.male_rounded),
            const SizedBox(width: 12),
            _sexOption('female', 'Female', Icons.female_rounded),
          ],
        ),
      ),
      _errorLine('sex'),
    ],
  );

  ({String rate, String note})? get _pace {
    final d = _draft();
    final weeks = int.tryParse(d['weeks']);
    if (d.weightKg == null || d.targetKg == null || weeks == null || weeks < 1) {
      return null;
    }
    final perWeekKg = (d.targetKg! - d.weightKg!).abs() / weeks;
    if (perWeekKg < .01) {
      return (rate: 'holding steady', note: 'Your current weight is the goal.');
    }
    final shown = d.weightUnit == 'lb' ? Units.kgToLb(perWeekKg) : perWeekKg;
    return (
      rate: '${shown.toStringAsFixed(2)} ${d.weightUnit} a week',
      note: perWeekKg <= .5
          ? 'Steady and easy to keep.'
          : 'A fast pace. Harder to keep.',
    );
  }

  /// `.g` group: white pill with three 44dp options, ink when selected.
  Widget _goalGroup() {
    final c = LockoutColors.of(context);
    final selected = _direction ?? '';
    const options = [
      ('lose', 'Lose fat'),
      ('maintain', 'Maintain'),
      ('gain', 'Build'),
    ];
    return Semantics(
      label: 'Goal',
      container: true,
      child: Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: BorderRadius.circular(26),
          boxShadow: c.shadow,
        ),
        child: Row(
          children: [
            for (var i = 0; i < options.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  inMutuallyExclusiveGroup: true,
                  selected: options[i].$1 == selected,
                  button: true,
                  label: options[i].$2,
                  excludeSemantics: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _goal(options[i].$1),
                    child: AnimatedContainer(
                      duration: _fade,
                      constraints: const BoxConstraints(minHeight: 44),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: options[i].$1 == selected
                            ? c.ink
                            : c.ink.withValues(alpha: 0),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Text(
                        options[i].$2,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _s(
                          14,
                          FontWeight.w800,
                          color: options[i].$1 == selected ? c.card : c.muted,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _body() {
    final c = LockoutColors.of(context);
    final d = _draft();
    final pace = _pace;
    final heightToggle = _unitToggle(
      'Height unit',
      const ['cm', 'ft'],
      d.heightUnit,
      (u) => _heightUnit(u),
    );
    final weightTile = _tile(
      'weight',
      'Weight now',
      footer: _unitToggle(
        'Weight unit',
        const ['kg', 'lb'],
        d.weightUnit,
        (u) => _weightUnit(u),
      ),
    );
    final unitNote = _s(12, FontWeight.w700, color: c.muted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title('Your body & goal'),
        const SizedBox(height: 16),
        if (d.heightUnit == 'cm')
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _tile(
                  'height_cm',
                  'Height',
                  errorKey: 'height',
                  footer: heightToggle,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: weightTile),
            ],
          )
        else ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _tile(
                  'height_ft',
                  'Height (ft)',
                  errorKey: 'height',
                  decimal: false,
                  footer: heightToggle,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _tile(
                  'height_in',
                  'Height (in)',
                  errorKey: '_none',
                  footer: Text('in', style: unitNote),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          weightTile,
        ],
        const SizedBox(height: 16),
        Text('Goal', style: _lb),
        const SizedBox(height: 8),
        _goalGroup(),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _tile(
                'target_weight',
                'Target weight',
                footer: Text(d.weightUnit, style: unitNote),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _tile(
                'weeks',
                'By',
                decimal: false,
                footer: Text(
                  'weeks',
                  style: _s(12, FontWeight.w700, color: c.primary),
                ),
              ),
            ),
          ],
        ),
        if (pace != null) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: c.tileYellow,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: c.card,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.trending_up_rounded,
                    size: 18,
                    color: c.onTile,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      style: _s(13, FontWeight.w600, color: c.onTile, h: 1.45),
                      children: [
                        const TextSpan(text: 'About '),
                        TextSpan(
                          text: pace.rate,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        TextSpan(text: '. ${pace.note}'),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (widget.editing) ...[
          const SizedBox(height: 12),
          Text(
            'A changed weight adds a measurement without rewriting your history.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  /// White shadowed card with the 2dp selection border of `.opt` / `.a`.
  BoxDecoration _cardBox(double radius, {bool selected = false}) {
    final c = LockoutColors.of(context);
    return BoxDecoration(
      color: selected ? c.primarySoft : c.card,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: selected ? c.primary : c.primary.withValues(alpha: 0),
        width: 2,
      ),
      boxShadow: c.shadow,
    );
  }

  Widget _activityOption(ActivityLevel level) {
    final c = LockoutColors.of(context);
    final selected = _choices['activity'] == level.name;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      selected: selected,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _choose('activity', level.name),
        child: AnimatedContainer(
          duration: _fade,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: _cardBox(20, selected: selected),
          child: Row(
            children: [
              AnimatedContainer(
                duration: _fade,
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected
                        ? c.primary
                        : Color.lerp(c.track, c.muted, .4)!,
                    width: selected ? 6 : 2,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(level.label, style: _s(15, FontWeight.w800)),
                    Text(
                      level.blurb,
                      style: _s(12, FontWeight.w600, color: c.muted),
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

  Widget _activity() {
    final c = LockoutColors.of(context);
    final d = _draft();
    final days = int.tryParse(_fields['days']!.text) ?? 0;
    final sex = switch (d['sex']) {
      'female' => 'female',
      'male' => 'male',
      _ => 'sex not set',
    };
    final height = d.heightCm;
    final you = [
      if (d['name'].isNotEmpty) d['name'],
      if (d['age'].isNotEmpty) d['age'],
      sex,
    ].join(' · ');
    Widget summary(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: _s(14, FontWeight.w600, color: c.muted)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: _s(14, FontWeight.w800),
            ),
          ),
        ],
      ),
    );
    Widget stepButton(IconData icon, String label, VoidCallback? onPressed) =>
        PvIconCircle(
          icon: icon,
          semanticLabel: label,
          size: 36,
          background: c.card,
          foreground: c.primary,
          onPressed: onPressed,
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title('How active are you?'),
        const SizedBox(height: 14),
        Semantics(
          label: 'Daily activity outside workouts',
          container: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < ActivityLevel.values.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                _activityOption(ActivityLevel.values[i]),
              ],
            ],
          ),
        ),
        _errorLine('activity'),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
          decoration: _cardBox(20),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Training days a week',
                  style: _s(15, FontWeight.w800),
                ),
              ),
              // `.trk` pill (radius 16, 3dp inset) behind 36dp white
              // buttons; the buttons keep their 48dp tap targets.
              Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    left: 3,
                    right: 3,
                    top: 3,
                    bottom: 3,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: c.track,
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      stepButton(
                        Icons.remove_rounded,
                        'Fewer training days',
                        days > 1
                            ? () => _fields['days']!.text = '${days - 1}'
                            : null,
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 24),
                        child: Semantics(
                          liveRegion: true,
                          label: '$days training days',
                          excludeSemantics: true,
                          child: Text(
                            '$days',
                            textAlign: TextAlign.center,
                            style: _s(17, FontWeight.w800).copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ),
                      stepButton(
                        Icons.add_rounded,
                        'More training days',
                        days < 7
                            ? () => _fields['days']!.text =
                                  '${days < 1 ? 1 : days + 1}'
                            : null,
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        _errorLine('days'),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(24),
            boxShadow: c.shadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        'Check your details',
                        style: _s(15, FontWeight.w800),
                      ),
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: 'Edit',
                    excludeSemantics: true,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _move(0, returnToReview: true),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: 32,
                          minWidth: 48,
                        ),
                        child: Center(
                          widthFactor: 1,
                          child: Text(
                            'Edit',
                            style: _s(13, FontWeight.w700, color: c.primary),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              summary('You', you),
              summary(
                'Body',
                '${height == null ? 'Height not set' : Units.formatHeight(height, d.heightUnit)} · '
                    '${d['weight'].isEmpty ? 'Weight not set' : '${d['weight']} ${d.weightUnit}'}',
              ),
              summary(
                'Goal',
                '${d['target_weight'].isEmpty ? 'Target not set' : '${d['target_weight']} ${d.weightUnit}'}'
                    ' in ${d['weeks'].isEmpty ? '?' : d['weeks']} weeks',
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _progress() {
    final c = LockoutColors.of(context);
    final n = _step + 1;
    return Semantics(
      label: 'Setup progress',
      value: 'Step $n of ${ProfileSetupService.stepCount}',
      child: ExcludeSemantics(
        child: Row(
          children: [
            for (var i = 0; i < ProfileSetupService.stepCount; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: AnimatedContainer(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 250),
                  height: 6,
                  decoration: BoxDecoration(
                    // Upcoming segments are #D3DAF3: track nudged to primary.
                    color: i <= _step
                        ? c.primary
                        : Color.lerp(c.track, c.primary, .12),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// The 58dp ink call to action every onboarding page ends with.
  Widget _cta(String label, VoidCallback? onPressed) => PvPillButton(
    label: label,
    expand: true,
    height: 58,
    labelSize: 16,
    onPressed: onPressed,
  );

  /// The 14px w700 primary text link under a call to action.
  Widget _link(String label, VoidCallback? onPressed) {
    final c = LockoutColors.of(context);
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
      child: Text(label, style: _s(14, FontWeight.w700, color: c.primary)),
    );
  }

  /// Floating white tile shadow, `rgba(60,40,120,.25)`.
  List<BoxShadow> _liftShadow(double blur, double dy) {
    final c = LockoutColors.of(context);
    return [
      BoxShadow(
        color: Color.lerp(c.ink, c.glowEnd, .3)!.withValues(alpha: .25),
        blurRadius: blur,
        offset: Offset(0, dy),
      ),
    ];
  }

  Widget _welcomePage() {
    final c = LockoutColors.of(context);
    Widget feature(IconData icon, Color disc, Color glyph, String label) =>
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: c.card.withValues(alpha: .8),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: disc, shape: BoxShape.circle),
                child: Icon(icon, size: 18, color: glyph),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(label, style: _s(14, FontWeight.w700))),
            ],
          ),
        );
    // The app mark overlaps the copy block by ~9dp, and the 460x420 sunset
    // blob starts 60dp above it (Welcome.dc.html: top 150 / 210).
    final mark = SizedBox(
      width: 132,
      height: 132,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          const Positioned(
            top: -60,
            left: (132 - 460) / 2,
            width: 460,
            height: 420,
            child: _SunsetBlob(
              center: Alignment(0, .1),
              radius: .776,
              stops: [0, .26, .52, .72],
              midAlpha: .85,
            ),
          ),
          ExcludeSemantics(
            child: Container(
              width: 132,
              height: 132,
              decoration: BoxDecoration(
                color: c.card,
                borderRadius: BorderRadius.circular(40),
                boxShadow: _liftShadow(40, 20),
              ),
              child: Transform.rotate(
                angle: -0.61,
                child: Icon(
                  Icons.fitness_center_rounded,
                  size: 72,
                  color: c.ink,
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return Scaffold(
      backgroundColor: c.canvas,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: Transform.translate(
                              offset: const Offset(0, 25),
                              child: mark,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Lockout',
                            style: _s(14, FontWeight.w800, color: c.primary),
                          ),
                          const SizedBox(height: 8),
                          Semantics(
                            header: true,
                            child: Text(
                              'Train smart.\nStay private.',
                              style: _s(36, FontWeight.w800, h: 1.08).copyWith(
                                letterSpacing: -1.08,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Your plan, your sets and your food — on this phone only. No account, works offline.',
                            style: _s(
                              15,
                              FontWeight.w500,
                              color: c.muted,
                              h: 1.5,
                            ),
                          ),
                          const SizedBox(height: 16),
                          feature(
                            Icons.calendar_today_rounded,
                            c.tileBlue,
                            c.primary,
                            'Build your week in one screen',
                          ),
                          const SizedBox(height: 8),
                          feature(
                            Icons.play_arrow_rounded,
                            c.tileYellow,
                            c.onTile,
                            'See how every exercise moves',
                          ),
                          const SizedBox(height: 8),
                          feature(
                            Icons.local_fire_department_rounded,
                            c.tilePeach,
                            c.warm,
                            'Eat to your goal, workouts included',
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              _error!,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _cta(
                    'Get started',
                    _busy
                        ? null
                        : () => setState(() {
                            _welcome = false;
                            _error = null;
                          }),
                  ),
                  const SizedBox(height: 4),
                  _link('I have a backup to restore', _busy ? null : _restore),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _grouped(int n) => n.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );

  Widget _targetsPage() {
    final c = LockoutColors.of(context);
    final plan = _plan;
    final name = _doneName.isEmpty ? 'there' : _doneName;
    Widget macro(String grams, String label, Color fill) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(grams, style: _s(20, FontWeight.w800, color: c.onTile)),
            const SizedBox(height: 2),
            Text(label, style: _s(12, FontWeight.w700, color: c.onTile)),
          ],
        ),
      ),
    );
    return Scaffold(
      backgroundColor: c.canvas,
      body: Stack(
        children: [
          // 480x400 blob 80dp above the top edge (OnbDone.dc.html).
          const Positioned(
            top: -80,
            left: 0,
            right: 0,
            height: 400,
            child: OverflowBox(
              minWidth: 480,
              maxWidth: 480,
              child: _SunsetBlob(
                center: Alignment(0, .2),
                radius: .85,
                stops: [0, .25, .5, .7],
                midAlpha: .8,
              ),
            ),
          ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 96),
                        Center(
                          child: Container(
                            width: 96,
                            height: 96,
                            decoration: BoxDecoration(
                              color: c.card,
                              shape: BoxShape.circle,
                              boxShadow: _liftShadow(36, 18),
                            ),
                            child: Icon(
                              Icons.check_rounded,
                              size: 44,
                              color: c.success,
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Semantics(
                          header: true,
                          child: Text(
                            "You're all set, $name",
                            style: _s(30, FontWeight.w800, h: 1.15).copyWith(
                              letterSpacing: -0.9,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          "Here's your daily target. Change it any time in Settings.",
                          style: _s(14, FontWeight.w500, color: c.muted),
                          textAlign: TextAlign.center,
                        ),
                        if (_targetKcal != null || plan != null) ...[
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: c.card,
                              borderRadius: BorderRadius.circular(28),
                              boxShadow: c.shadow,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (_targetKcal != null) ...[
                                  Text(
                                    'Eat about',
                                    textAlign: TextAlign.center,
                                    style: _s(
                                      13,
                                      FontWeight.w700,
                                      color: c.muted,
                                    ),
                                  ),
                                  Text.rich(
                                    TextSpan(
                                      text: _grouped(_targetKcal!),
                                      style: _s(
                                        44,
                                        FontWeight.w800,
                                        h: 1.2,
                                      ).copyWith(letterSpacing: -1.32),
                                      children: [
                                        TextSpan(
                                          text: ' kcal',
                                          style: _s(
                                            16,
                                            FontWeight.w800,
                                            color: c.muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                  Text(
                                    'Workouts add to this',
                                    textAlign: TextAlign.center,
                                    style: _s(
                                      12,
                                      FontWeight.w700,
                                      color: c.success,
                                    ),
                                  ),
                                ],
                                if (_targetKcal != null && plan != null)
                                  const SizedBox(height: 14),
                                if (plan != null)
                                  Row(
                                    children: [
                                      macro(
                                        '${plan.proteinG}g',
                                        'Protein',
                                        c.tileBlue,
                                      ),
                                      const SizedBox(width: 8),
                                      macro(
                                        '${plan.carbG}g',
                                        'Carbs',
                                        c.tileYellow,
                                      ),
                                      const SizedBox(width: 8),
                                      macro(
                                        '${plan.fatG}g',
                                        'Fat',
                                        c.tilePeach,
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _cta('Build my training plan', _buildPlan),
                      const SizedBox(height: 4),
                      _link('Skip for now', widget.onCompleted),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final theme = Theme.of(context);
    if (_loading) {
      return const _StatusPage(title: 'Loading your details…');
    }
    if (_baseline.isEmpty) {
      return _StatusPage(
        title: 'Could not load your details',
        message: _error ?? 'Retry to continue.',
        action: 'Retry',
        onPressed: _load,
      );
    }
    final Widget page;
    if (_targets) {
      page = _targetsPage();
    } else if (_welcome) {
      page = _welcomePage();
    } else {
      page = _stepsPage(c, theme);
    }
    return PopScope(
      canPop: _allowExit && !_targets,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) unawaited(_back());
      },
      child: page,
    );
  }

  Widget _stepsPage(LockoutColors c, ThemeData theme) {
    final text = theme.textTheme;
    return Scaffold(
      backgroundColor: c.canvas,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Back circle (44dp, white, shadow) and the progress bar, 14dp
            // apart; the 48dp tap target overhangs the 24dp gutter by 2dp.
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 22, 24, 0),
              child: Row(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: c.shadow,
                    ),
                    child: PvIconCircle(
                      icon: Icons.chevron_left_rounded,
                      semanticLabel: 'Back',
                      onPressed: _busy ? null : _back,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: _progress()),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                child: AbsorbPointer(
                  absorbing: _busy,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      switch (_step) {
                        0 => _you(),
                        1 => _body(),
                        _ => _activity(),
                      },
                      if (_error != null) ...[
                        const SizedBox(height: 16),
                        Text(
                          _error!,
                          style: text.bodyMedium?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _busy ? null : _load,
                          child: const Text('Reload saved details'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_busy) ...[
                    LinearProgressIndicator(
                      color: c.primary,
                      backgroundColor: c.track,
                    ),
                    const SizedBox(height: 12),
                  ],
                  _cta(
                    _step == _last
                        ? (widget.editing ? 'Save changes' : 'Finish setup')
                        : (_returnToReview ? 'Review changes' : 'Continue'),
                    _busy ? null : _next,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The blurred orange-to-lilac radial blob of Welcome and OnbDone:
/// `radial-gradient(circle at …, glowStart, glowMid, glowEnd@alpha,
/// transparent)` with `filter: blur(10px)`.
class _SunsetBlob extends StatelessWidget {
  const _SunsetBlob({
    required this.center,
    required this.radius,
    required this.stops,
    required this.midAlpha,
  });

  final Alignment center;
  final double radius;
  final List<double> stops;
  final double midAlpha;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: center,
                radius: radius,
                colors: [
                  c.glowStart,
                  c.glowMid,
                  c.glowEnd.withValues(alpha: midAlpha),
                  c.glowEnd.withValues(alpha: 0),
                ],
                stops: stops,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
