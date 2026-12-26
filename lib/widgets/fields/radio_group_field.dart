import 'package:flutter/material.dart';

import 'field_model.dart';

/// RADIO_GROUP: one radio button per option; a stored value that is not
/// among the options is shown as an extra entry.
class RadioGroupField extends FieldWidget<String?> {
  /// Creates a radio group on [model] with [options].
  const RadioGroupField({super.key, required super.model, required super.label, required this.options});

  /// The options offered, one radio button each.
  final List<String> options;

  @override
  State<RadioGroupField> createState() => _RadioGroupFieldState();
}

class _RadioGroupFieldState extends FieldWidgetState<String?, RadioGroupField> {
  late String? _selected = widget.model.value;

  @override
  Widget build(BuildContext context) {
    final value = widget.model.value;
    final options = [
      ...widget.options,
      if (value != null && !widget.options.contains(value)) value,
    ];
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        errorText: message,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      ),
      child: RadioGroup<String>(
        groupValue: _selected,
        onChanged: (v) {
          if (readOnly) return;
          setState(() => _selected = v);
          write(v);
        },
        child: Column(
          children: options
              .map((o) => SizedBox(
                    height: 32,
                    child: RadioListTile<String>(
                      title: Text(o, style: const TextStyle(fontSize: 14)),
                      value: o,
                      dense: true,
                      enabled: readOnly ? false : null,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ))
              .toList(),
        ),
      ),
    );
  }
}
