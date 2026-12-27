import 'package:flutter/material.dart';

import '../../services/display_units.dart';
import '../../services/numeric_guard.dart';
import '../../theme/lockout_colors.dart';

/// One row of the live workout's set table: set number (tap for options),
/// last time, weight, reps and the done check.
///
/// Weight and reps are validated as typed: an unreadable or negative value
/// is never reported, and the check refuses to complete a set that does not
/// hold a valid weight and at least one rep.
class PvSetRow extends StatefulWidget {
  const PvSetRow({
    super.key,
    required this.index,
    required this.weight,
    required this.reps,
    required this.completed,
    required this.onWeight,
    required this.onReps,
    required this.onToggle,
    this.lastTime = '',
    this.onDelete,
    this.completionKey,
  });

  final int index;
  final double weight;
  final int reps;
  final bool completed;
  final String lastTime;
  final ValueChanged<double> onWeight;
  final ValueChanged<int> onReps;
  final VoidCallback onToggle;
  final VoidCallback? onDelete;
  final Key? completionKey;

  /// Workout.dc.html `.row` grid: `28px 1fr 70px 56px 40px`, gap 8.
  static const double setWidth = 28;
  static const double weightWidth = 70;
  static const double repsWidth = 56;
  static const double checkWidth = 40;
  static const double gap = 8;

  /// The table header: Set / Last time / unit / Reps, 11px w700 muted.
  static Widget header(BuildContext context, {required String unit}) {
    final c = LockoutColors.of(context);
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 0,
      color: c.muted,
    );
    return ExcludeSemantics(
      child: Row(
        children: [
          SizedBox(width: setWidth, child: Text('Set', style: style)),
          const SizedBox(width: gap),
          Expanded(child: Text('Last time', style: style)),
          const SizedBox(width: gap),
          SizedBox(
            width: weightWidth,
            child: Text(unit, textAlign: TextAlign.center, style: style),
          ),
          const SizedBox(width: gap),
          SizedBox(
            width: repsWidth,
            child: Text('Reps', textAlign: TextAlign.center, style: style),
          ),
          const SizedBox(width: gap + checkWidth),
        ],
      ),
    );
  }

  @override
  State<PvSetRow> createState() => _PvSetRowState();
}

class _PvSetRowState extends State<PvSetRow> {
  late final _weight = TextEditingController(
    text: _format(DisplayUnits.value(widget.weight)),
  );
  late final _reps = TextEditingController(text: '${widget.reps}');
  String? _error;

  String _format(double value) =>
      value % 1 == 0 ? value.toStringAsFixed(0) : value.toStringAsFixed(1);

  @override
  void dispose() {
    _weight.dispose();
    _reps.dispose();
    super.dispose();
  }

  bool _validate() {
    final weight = NumericGuard.parse(_weight.text, min: 0);
    final reps = int.tryParse(_reps.text);
    if (weight == null || reps == null || reps < 1) {
      setState(() => _error = 'Enter a valid weight and at least one rep.');
      return false;
    }
    widget.onWeight(DisplayUnits.toKg(weight));
    widget.onReps(reps);
    setState(() => _error = null);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final theme = Theme.of(context);
    final done = widget.completed;
    final cell = theme.textTheme.bodyMedium!.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w700,
      letterSpacing: 0,
      color: c.ink,
    );
    final value = cell.copyWith(
      fontWeight: FontWeight.w800,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: PvSetRow.setWidth,
                child: PopupMenuButton<String>(
                  tooltip: 'Set options',
                  padding: EdgeInsets.zero,
                  onSelected: (_) => widget.onDelete?.call(),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'delete',
                      enabled: widget.onDelete != null,
                      child: const Text('Remove set'),
                    ),
                  ],
                  child: SizedBox(
                    height: 48,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('${widget.index}', style: cell),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: PvSetRow.gap),
              Expanded(
                child: Text(
                  widget.lastTime.isEmpty ? '-' : widget.lastTime,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: cell.copyWith(
                    fontWeight: FontWeight.w600,
                    color: c.muted,
                  ),
                ),
              ),
              const SizedBox(width: PvSetRow.gap),
              SizedBox(
                width: PvSetRow.weightWidth,
                child: _SetInput(
                  controller: _weight,
                  label: DisplayUnits.unit,
                  style: value,
                  keyboard: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (value) {
                    final number = NumericGuard.parse(value, min: 0);
                    if (number != null) {
                      widget.onWeight(DisplayUnits.toKg(number));
                    }
                  },
                ),
              ),
              const SizedBox(width: PvSetRow.gap),
              SizedBox(
                width: PvSetRow.repsWidth,
                child: _SetInput(
                  controller: _reps,
                  label: 'Reps',
                  style: value,
                  keyboard: TextInputType.number,
                  onChanged: (value) {
                    final number = int.tryParse(value);
                    if (number != null && number > 0) widget.onReps(number);
                  },
                ),
              ),
              const SizedBox(width: PvSetRow.gap),
              SizedBox(
                width: PvSetRow.checkWidth,
                child: Semantics(
                  button: true,
                  checked: done,
                  label: done
                      ? 'Set ${widget.index} done'
                      : 'Mark set ${widget.index} done',
                  excludeSemantics: true,
                  child: InkResponse(
                    key: widget.completionKey,
                    radius: 24,
                    onTap: () {
                      if (_validate()) {
                        FocusScope.of(context).unfocus();
                        widget.onToggle();
                      }
                    },
                    child: SizedBox(
                      height: 48,
                      child: Center(
                        // `.ck`: 38dp rounded square, radius 12; green with a
                        // white check once done.
                        child: AnimatedContainer(
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 200),
                          curve: Curves.easeOut,
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: done ? c.success : c.track,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.check_rounded,
                            size: 20,
                            color: done ? c.card : c.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(
                top: 4,
                left: PvSetRow.setWidth + PvSetRow.gap,
              ),
              child: Text(
                _error!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// `.in`: 38dp track-filled cell, radius 12, centred w800 value. Focused, it
/// turns primary-soft with primary text and a 2dp primary ring.
class _SetInput extends StatefulWidget {
  const _SetInput({
    required this.controller,
    required this.label,
    required this.keyboard,
    required this.onChanged,
    required this.style,
  });

  final TextEditingController controller;
  final String label;
  final TextInputType keyboard;
  final ValueChanged<String> onChanged;
  final TextStyle style;

  @override
  State<_SetInput> createState() => _SetInputState();
}

class _SetInputState extends State<_SetInput> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_refresh);
  }

  void _refresh() {
    // Select the whole value on focus so typing replaces it (no "045").
    if (_focus.hasFocus) {
      final c = widget.controller;
      c.selection = TextSelection(baseOffset: 0, extentOffset: c.text.length);
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _focus
      ..removeListener(_refresh)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final focused = _focus.hasFocus;
    return Container(
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: focused ? c.primarySoft : c.track,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: focused ? c.primary : c.primary.withValues(alpha: 0),
          width: 2,
        ),
      ),
      child: TextField(
        controller: widget.controller,
        focusNode: _focus,
        keyboardType: widget.keyboard,
        textAlign: TextAlign.center,
        style: widget.style.copyWith(color: focused ? c.primary : c.ink),
        cursorColor: c.primary,
        onChanged: widget.onChanged,
        decoration: InputDecoration(
          isDense: true,
          filled: false,
          hintText: widget.label,
          hintStyle: widget.style.copyWith(color: c.muted),
          contentPadding: const EdgeInsets.symmetric(horizontal: 2),
          constraints: const BoxConstraints(minHeight: 0),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
        ),
      ),
    );
  }
}
