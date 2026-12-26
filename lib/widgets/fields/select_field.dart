import 'package:flutter/material.dart';

import 'field_model.dart';

/// SELECT: the configured options plus "(none)". A stored value that is not
/// among the options is shown as an extra, disabled entry, so it is
/// neither lost nor silently replaced. Without [noneOption] there is no
/// "(none)" entry: a value is always chosen (a coded config form's enum
/// that is never empty, such as a sort direction).
class SelectField extends FieldWidget<String?> {
  /// Creates a select on [model] with [options].
  const SelectField(
      {super.key, required super.model, required super.label, required this.options, this.noneOption = true});

  /// The configured options.
  final List<String> options;
  /// Whether the "(none)" entry is offered.
  final bool noneOption;

  @override
  State<SelectField> createState() => _SelectFieldState();
}

class _SelectFieldState extends FieldWidgetState<String?, SelectField> {
  @override
  Widget build(BuildContext context) {
    final value = widget.model.value;
    final options = widget.options;
    final unknown = value != null && !options.contains(value);
    return DropdownButtonFormField<String>(
      initialValue: value,
      decoration: InputDecoration(labelText: label, errorText: message),
      items: [
        if (widget.noneOption) const DropdownMenuItem<String>(value: null, child: Text('(none)')),
        ...options.map((o) => DropdownMenuItem(value: o, child: Text(o))),
        if (unknown)
          DropdownMenuItem<String>(
            value: value,
            enabled: false,
            child: Text('$value (not in the list)',
                style: const TextStyle(fontStyle: FontStyle.italic)),
          ),
      ],
      onChanged: readOnly ? null : write,
    );
  }
}
