import 'package:flex/l10n/l10n.dart';
import 'package:flex/constants.dart';
import 'package:flex/database/exercise_set_repository.dart';
import 'package:flex/main.dart';
import 'package:flex/utils.dart';
import 'package:material_ui/material_ui.dart';

FormFieldValidator<String> requiredNumberValidator(BuildContext context) =>
    (value) => switch (true) {
      _ when value == null || value.isEmpty => context.l10n.requiredField,
      _ =>
        parseDisplayNumber(context, value) == null
            ? context.l10n.invalidNumber
            : null,
    };

FormFieldValidator<String> wholeNumberValidator(BuildContext context) =>
    (value) => value == null || value.isEmpty || int.tryParse(value) != null
    ? null
    : context.l10n.invalidNumber;

class WorkoutNumberField extends StatefulWidget {
  const WorkoutNumberField({
    super.key,
    required this.controller,
    required this.decoration,
    this.focusNode,
    this.integer = false,
    this.step,
    this.weightHistory,
    this.suffixIcon,
    this.onChanged,
    this.onFieldSubmitted,
    this.textInputAction,
    this.validator,
  });

  final TextEditingController controller;
  final InputDecoration decoration;
  final FocusNode? focusNode;
  final bool integer;
  final double? step;
  final ({String name, String unit})? weightHistory;
  final Widget? suffixIcon;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onFieldSubmitted;
  final TextInputAction? textInputAction;
  final FormFieldValidator<String>? validator;

  @override
  State<WorkoutNumberField> createState() => _WorkoutNumberFieldState();
}

class _WorkoutNumberFieldState extends State<WorkoutNumberField> {
  late Stream<List<double>>? _loads = _watchLoads();

  Stream<List<double>>? _watchLoads() {
    final name = widget.weightHistory?.name;
    return name == null || name.isEmpty
        ? null
        : watchRecentExerciseLoads(db, name);
  }

  @override
  void didUpdateWidget(WorkoutNumberField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.weightHistory?.name != widget.weightHistory?.name) {
      _loads = _watchLoads();
    }
  }

  double _stepFor(double? current, int direction, List<double> loads) {
    if (current == null || loads.length < 2) return widget.step!;
    const epsilon = 0.001;
    if (current > 0) {
      double? closest;
      for (final load in loads) {
        final distance = (load - current) * direction;
        if (distance > epsilon && (closest == null || distance < closest)) {
          closest = distance;
        }
      }
      if (closest != null) return closest;
    }
    final lastChange = (loads[0] - loads[1]).abs();
    return lastChange > epsilon ? lastChange : widget.step!;
  }

  void _bump(
    BuildContext context,
    int direction,
    int times,
    List<double> loads,
  ) {
    final controller = widget.controller;
    final current = parseDisplayNumber(context, controller.text);
    final delta = direction * times * _stepFor(current, direction, loads);
    final next = ((current ?? 0) + delta).clamp(0, double.infinity).toDouble();
    final text = formatEditableNumber(context, next);
    controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    widget.onChanged?.call(text);
  }

  @override
  Widget build(BuildContext context) {
    final history = widget.weightHistory;
    final stream = _loads;
    if (history == null || stream == null || !isWeightUnit(history.unit)) {
      return _field(context, const []);
    }
    return StreamBuilder<List<double>>(
      key: ObjectKey(stream),
      stream: stream,
      builder: (context, snapshot) => _field(context, [
        for (final kg in snapshot.data ?? const <double>[])
          displayLoad(history.unit, kg),
      ]),
    );
  }

  Widget _field(BuildContext context, List<double> loads) {
    final increment = widget.step;
    return TextFormField(
      controller: widget.controller,
      decoration: switch (true) {
        _ when increment == null => widget.decoration,
        _ => widget.decoration.copyWith(
          suffixIcon: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              widget.suffixIcon ?? const SizedBox(),
              for (final direction in [-1, 1])
                IconButton(
                  icon: Icon(direction < 0 ? Icons.remove : Icons.add),
                  onPressed: () => _bump(context, direction, 1, loads),
                  onLongPress: () => _bump(context, direction, 4, loads),
                ),
            ],
          ),
        ),
      },
      focusNode: widget.focusNode,
      keyboardType: TextInputType.numberWithOptions(decimal: !widget.integer),
      onTap: () => selectAll(widget.controller),
      onChanged: widget.onChanged,
      onFieldSubmitted: widget.onFieldSubmitted,
      textInputAction: widget.textInputAction,
      validator:
          widget.validator ??
          (switch (true) {
            _ when increment != null => null,
            _ => switch (true) {
              _ when widget.integer => wholeNumberValidator(context),
              _ =>
                (value) =>
                    value == null ||
                        value.isEmpty ||
                        parseDisplayNumber(context, value) != null
                    ? null
                    : context.l10n.invalidNumber,
            },
          }),
    );
  }
}
