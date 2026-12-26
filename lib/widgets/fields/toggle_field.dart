import 'package:flutter/material.dart';

import '../../theme/field_colors.dart';
import 'field_model.dart';

/// TOGGLE: a switch with the label before it.
class ToggleField extends FieldWidget<bool> {
  /// Creates a toggle on [model].
  const ToggleField({super.key, required super.model, required super.label});

  @override
  State<ToggleField> createState() => _ToggleFieldState();
}

class _ToggleFieldState extends FieldWidgetState<bool, ToggleField> {
  late bool _value = widget.model.value;

  @override
  Widget build(BuildContext context) {
    final colors = FieldColors.of(context);
    return InputDecorator(
      decoration: InputDecoration(
        errorText: message,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      ),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 14))),
          Switch(
            value: _value,
            activeTrackColor: colors.accent,
            activeThumbColor: colors.onAccent,
            onChanged: readOnly
                ? null
                : (v) {
                    setState(() => _value = v);
                    write(v);
                  },
          ),
        ],
      ),
    );
  }
}
