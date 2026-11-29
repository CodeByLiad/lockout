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

  /// Column widths shared with the table header.
  static const double setWidth = 36;
  static const double checkWidth = 48;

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

  Widget _field({
    required TextEditingController controller,
    required String label,
    required TextInputType keyboard,
    required ValueChanged<String> onChanged,
  }) {
    final c = LockoutColors.of(context);
    final text = Theme.of(context).textTheme;
    OutlineInputBorder border(BorderSide side) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: side,
        );
    return TextField(
      controller: controller,
      keyboardType: keyboard,
      textAlign: TextAlign.center,
      style: text.titleSmall?.copyWith(
        color: c.ink,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      onChanged: onChanged,
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: c.track,
        hintText: label,
        contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
        border: border(BorderSide.none),
        enabledBorder: border(BorderSide.none),
        focusedBorder: border(BorderSide(color: c.primary, width: 2)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final theme = Theme.of(context);
    final done = widget.completed;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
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
                    child: Center(
                      child: Text(
                        '${widget.index}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: c.ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                flex: 5,
                child: Text(
                  widget.lastTime.isEmpty ? '-' : widget.lastTime,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(color: c.muted),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 4,
                child: _field(
                  controller: _weight,
                  label: DisplayUnits.unit,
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
              const SizedBox(width: 6),
              Expanded(
                flex: 4,
                child: _field(
                  controller: _reps,
                  label: 'Reps',
                  keyboard: TextInputType.number,
                  onChanged: (value) {
                    final number = int.tryParse(value);
                    if (number != null && number > 0) widget.onReps(number);
                  },
                ),
              ),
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
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOut,
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: done ? c.success : c.track,
                            shape: BoxShape.circle,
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
              padding: const EdgeInsets.only(top: 4, left: PvSetRow.setWidth),
              child: Text(
                _error!,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.error),
              ),
            ),
        ],
      ),
    );
  }
}
