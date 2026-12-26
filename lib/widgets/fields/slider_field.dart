import 'package:flutter/material.dart';

import '../../theme/field_colors.dart';
import 'field_model.dart';

/// SLIDER: a whole number from [min] to [max], shown in the label; an
/// empty value shows the minimum. Writes while it is dragged; [onChangeEnd]
/// when it is let go (the form checks then).
class SliderField extends FieldWidget<double?> {
  /// Creates a slider from [min] to [max] on [model].
  const SliderField({
    super.key,
    required super.model,
    required super.label,
    required this.min,
    required this.max,
    this.onChangeEnd,
  });

  /// The smallest value.
  final double min;
  /// The largest value.
  final double max;
  /// Called with the value when the slider is let go.
  final void Function(double)? onChangeEnd;

  @override
  State<SliderField> createState() => _SliderFieldState();
}

class _SliderFieldState extends FieldWidgetState<double?, SliderField> {
  late double _value;

  @override
  void initState() {
    super.initState();
    _value = (widget.model.value ?? widget.min).clamp(widget.min, widget.max);
  }

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: '$label: ${_value.toStringAsFixed(0)}',
        errorText: message,
        contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      ),
      child: Slider(
        value: _value,
        min: widget.min,
        max: widget.max,
        activeColor: FieldColors.of(context).accent,
        divisions: (widget.max - widget.min).round().clamp(1, 1000),
        onChanged: readOnly
            ? null
            : (v) {
                setState(() => _value = v);
                write(v);
              },
        onChangeEnd: widget.onChangeEnd,
      ),
    );
  }
}
