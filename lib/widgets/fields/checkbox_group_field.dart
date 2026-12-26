import 'package:flutter/material.dart';

import 'field_model.dart';

/// CHECKBOX_GROUP: one checkbox per option; stored values that are no
/// longer options stay visible.
class CheckboxGroupField extends FieldWidget<List<String>> {
  /// Creates a checkbox group on [model] with [options].
  const CheckboxGroupField({super.key, required super.model, required super.label, required this.options});

  /// The options offered, one checkbox each.
  final List<String> options;

  @override
  State<CheckboxGroupField> createState() => _CheckboxGroupFieldState();
}

class _CheckboxGroupFieldState extends FieldWidgetState<List<String>, CheckboxGroupField> {
  late final Set<String> _selected = {...widget.model.value};

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        errorText: message,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      ),
      child: Column(
        // Stored values that are no longer options stay visible.
        children: {...widget.options, ...widget.model.value}
            .map((o) => SizedBox(
                  height: 32,
                  child: CheckboxListTile(
                    title: Text(o, style: const TextStyle(fontSize: 14)),
                    value: _selected.contains(o),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: readOnly
                        ? null
                        : (v) {
                            setState(() {
                              if (v == true) {
                                _selected.add(o);
                              } else {
                                _selected.remove(o);
                              }
                            });
                            write(_selected.toList());
                          },
                  ),
                ))
            .toList(),
      ),
    );
  }
}
