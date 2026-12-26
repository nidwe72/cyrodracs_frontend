import 'package:flutter/material.dart';

import '../../theme/field_colors.dart';
import 'field_model.dart';

/// CHECKBOX: one box with the label beside it.
class CheckboxField extends FieldWidget<bool> {
  /// Creates a checkbox on [model].
  const CheckboxField({super.key, required super.model, required super.label});

  @override
  State<CheckboxField> createState() => _CheckboxFieldState();
}

class _CheckboxFieldState extends FieldWidgetState<bool, CheckboxField> {
  late bool _value = widget.model.value;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(
        errorText: message,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      ),
      child: CheckboxListTile(
        title: Text(label, style: const TextStyle(fontSize: 14)),
        value: _value,
        activeColor: FieldColors.of(context).accent,
        dense: true,
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        onChanged: readOnly
            ? null
            : (v) {
                setState(() => _value = v ?? false);
                write(v ?? false);
              },
      ),
    );
  }
}
