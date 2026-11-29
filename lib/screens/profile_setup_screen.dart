import 'dart:async';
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
        keyboardType:
            keyboard ?? TextInputType.numberWithOptions(decimal: decimal),
        textInputAction: TextInputAction.next,
      ),
      _errorLine(errorKey ?? key),
    ],
  );

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.labelMedium),
  );

  Widget _title(String title, [String? body]) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: text.headlineMedium),
          ),
          if (body != null) ...[
            const SizedBox(height: 8),
            Text(body, style: text.bodyMedium),
          ],
        ],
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
      _input(
        'name',
        'What should we call you?',
        keyboard: TextInputType.name,
      ),
      const SizedBox(height: 16),
      _input('age', 'Age', suffix: 'years'),
      const SizedBox(height: 16),
      _label('Sex, for the calorie formula'),
      PvSegmented<String>(
        label: 'Sex, for the calorie formula',
        options: const [('male', 'Male'), ('female', 'Female')],
        selected: _choices['sex'] ?? '',
        onChanged: (v) => _choose('sex', v),
      ),
      _errorLine('sex'),
    ],
  );

  /// The unit toggle sits right-aligned above its field; the field carries
  /// the label.
  Widget _unitRow(String label, Widget toggle) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Align(
      alignment: Alignment.centerRight,
      child: SizedBox(width: 132, child: toggle),
    ),
  );

  String? get _paceHint {
    final d = _draft();
    final weeks = int.tryParse(d['weeks']);
    if (d.weightKg == null || d.targetKg == null || weeks == null || weeks < 1) {
      return null;
    }
    final perWeekKg = (d.targetKg! - d.weightKg!).abs() / weeks;
    if (perWeekKg < .01) return 'Holding steady at your current weight';
    final shown = d.weightUnit == 'lb' ? Units.kgToLb(perWeekKg) : perWeekKg;
    return 'About ${shown.toStringAsFixed(2)} ${d.weightUnit} a week';
  }

  Widget _body() {
    final d = _draft();
    final pace = _paceHint;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title('Your body and goal'),
        _unitRow(
          'Height',
          PvSegmented<String>(
            label: 'Height unit',
            options: const [('cm', 'cm'), ('ft', 'ft')],
            selected: d.heightUnit,
            onChanged: _heightUnit,
          ),
        ),
        if (d.heightUnit == 'cm')
          _input(
            'height_cm',
            'Height',
            errorKey: 'height',
            decimal: true,
            suffix: 'cm',
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _input(
                  'height_ft',
                  'Height (ft)',
                  errorKey: 'height',
                  suffix: 'ft',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: PvField(
                  controller: _fields['height_in']!,
                  label: 'Height (in)',
                  suffix: 'in',
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                ),
              ),
            ],
          ),
        const SizedBox(height: 16),
        _unitRow(
          'Weight now',
          PvSegmented<String>(
            label: 'Weight unit',
            options: const [('kg', 'kg'), ('lb', 'lb')],
            selected: d.weightUnit,
            onChanged: _weightUnit,
          ),
        ),
        _input('weight', 'Weight now', decimal: true, suffix: d.weightUnit),
        const SizedBox(height: 16),
        _label('Goal'),
        PvSegmented<String>(
          label: 'Goal',
          options: const [
            ('lose', 'Lose fat'),
            ('maintain', 'Maintain'),
            ('gain', 'Build'),
          ],
          selected: _direction ?? '',
          onChanged: _goal,
        ),
        const SizedBox(height: 16),
        _input(
          'target_weight',
          'Target weight',
          decimal: true,
          suffix: d.weightUnit,
        ),
        const SizedBox(height: 16),
        _input('weeks', 'By', suffix: 'weeks'),
        if (pace != null) ...[
          const SizedBox(height: 16),
          PvTile(
            tone: PvTileTone.blue,
            child: Row(
              children: [
                Icon(
                  Icons.speed_rounded,
                  color: LockoutColors.of(context).onTile,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    pace,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: LockoutColors.of(context).onTile,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text(
          widget.editing
              ? 'A changed weight adds a measurement without rewriting your history.'
              : 'This becomes your first measurement when you finish setup.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _activity() {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final d = _draft();
    final days = int.tryParse(_fields['days']!.text);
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
          SizedBox(width: 64, child: Text(label, style: text.labelMedium)),
          Expanded(child: Text(value, style: text.titleSmall)),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title('How active are you?'),
        for (final level in ActivityLevel.values) ...[
          Semantics(
            selected: _choices['activity'] == level.name,
            child: PvCard(
              color: _choices['activity'] == level.name ? c.primarySoft : null,
              radius: 22,
              onTap: () => _choose('activity', level.name),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(level.label, style: text.titleSmall),
                        Text(level.blurb, style: text.bodySmall),
                      ],
                    ),
                  ),
                  Icon(
                    _choices['activity'] == level.name
                        ? Icons.check_circle_rounded
                        : Icons.circle_outlined,
                    color: _choices['activity'] == level.name
                        ? c.primary
                        : c.muted,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        _errorLine('activity'),
        const SizedBox(height: 12),
        PvCard(
          child: Row(
            children: [
              Expanded(
                child: Text('Training days a week', style: text.titleSmall),
              ),
              PvStepper(
                value: days ?? 0,
                min: 1,
                max: 7,
                semanticNoun: 'training days',
                onChanged: (v) => _fields['days']!.text = '$v',
              ),
            ],
          ),
        ),
        _errorLine('days'),
        const SizedBox(height: 24),
        PvSectionHeader(
          title: 'Check your details',
          actionLabel: 'Edit',
          onAction: () => _move(0, returnToReview: true),
        ),
        const SizedBox(height: 8),
        PvCard(
          child: Column(
            children: [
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
        const SizedBox(height: 12),
        Text(
          'Saved only on this device. You can edit these details later in Settings.',
          style: text.bodySmall,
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
                    color: i <= _step ? c.primary : c.track,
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

  Widget _welcomePage() {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    Widget feature(IconData icon, PvTileTone tone, String label) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          PvTile(
            tone: tone,
            radius: 14,
            padding: const EdgeInsets.all(10),
            child: Icon(icon, size: 20, color: c.onTile),
          ),
          const SizedBox(width: 14),
          Expanded(child: Text(label, style: text.titleSmall)),
        ],
      ),
    );
    return Scaffold(
      backgroundColor: c.canvas,
      body: Stack(
        children: [
          const Positioned.fill(
            child: PvSunsetGlow(
              size: Size(360, 300),
              alignment: Alignment.topRight,
            ),
          ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        PvTile(
                          tone: PvTileTone.lilac,
                          radius: 22,
                          padding: const EdgeInsets.all(16),
                          child: Icon(
                            Icons.fitness_center_rounded,
                            size: 32,
                            color: c.onTile,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text('Lockout', style: text.titleMedium),
                        const SizedBox(height: 8),
                        Semantics(
                          header: true,
                          child: Text(
                            'Train smart.\nStay private.',
                            style: text.displaySmall,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Your plan, your sets and your food — on this phone only. No account, works offline.',
                          style: text.bodyMedium,
                        ),
                        const SizedBox(height: 28),
                        feature(
                          Icons.calendar_view_week_rounded,
                          PvTileTone.yellow,
                          'Build your week in one screen',
                        ),
                        feature(
                          Icons.play_circle_outline_rounded,
                          PvTileTone.blue,
                          'See how every exercise moves',
                        ),
                        feature(
                          Icons.restaurant_rounded,
                          PvTileTone.peach,
                          'Eat to your goal, workouts included',
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _error!,
                            style: text.bodyMedium?.copyWith(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PvPillButton(
                        label: 'Get started',
                        expand: true,
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                _welcome = false;
                                _error = null;
                              }),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: _busy ? null : _restore,
                        style: TextButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                        child: Text(
                          'I have a backup to restore',
                          style: text.labelLarge?.copyWith(color: c.primary),
                        ),
                      ),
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

  Widget _targetsPage() {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    final plan = _plan;
    final name = _doneName.isEmpty ? 'there' : _doneName;
    Widget macro(String grams, String label, PvTileTone tone) => Expanded(
      child: PvTile(
        tone: tone,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        child: Column(
          children: [
            Text(grams, style: text.titleLarge?.copyWith(color: c.onTile)),
            Text(label, style: text.labelMedium?.copyWith(color: c.onTile)),
          ],
        ),
      ),
    );
    return Scaffold(
      backgroundColor: c.canvas,
      body: Stack(
        children: [
          const Positioned.fill(
            child: PvSunsetGlow(
              size: Size(360, 300),
              alignment: Alignment.topCenter,
            ),
          ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(
                              color: c.successSoft,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.check_rounded,
                              size: 36,
                              color: c.success,
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Semantics(
                          header: true,
                          child: Text(
                            "You're all set, $name",
                            style: text.headlineMedium,
                            textAlign: TextAlign.center,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          "Here's your daily target. Change it any time in Settings.",
                          style: text.bodyMedium,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 24),
                        if (_targetKcal != null)
                          PvCard(
                            child: Column(
                              children: [
                                Text('Eat about', style: text.labelMedium),
                                Text(
                                  '$_targetKcal',
                                  style: text.displayMedium,
                                ),
                                Text('kcal', style: text.titleSmall),
                                const SizedBox(height: 4),
                                Text(
                                  'Workouts add to this',
                                  style: text.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        if (plan != null) ...[
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              macro(
                                '${plan.proteinG}g',
                                'Protein',
                                PvTileTone.peach,
                              ),
                              const SizedBox(width: 8),
                              macro(
                                '${plan.carbG}g',
                                'Carbs',
                                PvTileTone.yellow,
                              ),
                              const SizedBox(width: 8),
                              macro('${plan.fatG}g', 'Fat', PvTileTone.blue),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PvPillButton(
                        label: 'Build my training plan',
                        expand: true,
                        onPressed: _buildPlan,
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: widget.onCompleted,
                        style: TextButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                        child: Text(
                          'Skip for now',
                          style: text.labelLarge?.copyWith(color: c.primary),
                        ),
                      ),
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
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 20, 8),
              child: Row(
                children: [
                  PvIconCircle(
                    icon: Icons.arrow_back_rounded,
                    semanticLabel: 'Back',
                    onPressed: _busy ? null : _back,
                  ),
                  const SizedBox(width: 16),
                  Expanded(child: _progress()),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
              child: Text(
                widget.editing
                    ? 'Edit profile · Step ${_step + 1} of ${ProfileSetupService.stepCount}'
                    : 'Step ${_step + 1} of ${ProfileSetupService.stepCount}',
                style: text.labelMedium,
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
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
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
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
                  PvPillButton(
                    label: _step == _last
                        ? (widget.editing ? 'Save changes' : 'Finish setup')
                        : (_returnToReview ? 'Review changes' : 'Continue'),
                    expand: true,
                    onPressed: _busy ? null : _next,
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
