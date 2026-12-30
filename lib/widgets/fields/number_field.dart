import 'package:flutter/material.dart';

import 'field_format.dart';
import 'field_model.dart';

/// INPUT_NUMBER: typed text that counts once it is a number. Empty text is
/// no value; other text keeps the last valid value and is marked "Not a
/// number" when the form validates. The model may start with any value
/// (shown as text); the field writes numbers or null. Follows a value
/// changed from outside (also to empty); text being typed that is no
/// number yet ("4.", "-") stays while the value does not change.
class NumberField extends FieldWidget<Object?> {
  /// Creates a number field on [model]; [onTyping] on each keystroke.
  const NumberField({super.key, required super.model, required super.label, this.onTyping});

  /// Called on every keystroke, before the value is written (also for
  /// text that is no number): the form hides the field's message while
  /// the user types.
  final VoidCallback? onTyping;

  @override
  State<NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends FieldWidgetState<Object?, NumberField> {
  late final TextEditingController _controller = TextEditingController(text: displayText(widget.model.value));

  @override
  void showValue(Object? value) {
    // the text already says this number (4 and "4.0"): left as typed
    final typed = _controller.text.trim();
    if (value is num && num.tryParse(typed) == value) return;
    showText(_controller, displayText(value));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: _controller,
        enabled: enabled,
        decoration: InputDecoration(labelText: label, errorText: message),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        validator: (v) => v != null && v.trim().isNotEmpty && num.tryParse(v.trim()) == null
            ? 'Not a number'
            : null,
        onChanged: (v) {
          final t = v.trim();
          widget.onTyping?.call();
          // Invalid text keeps the last valid value; the validator reports it.
          if (t.isEmpty) {
            write(null);
          } else if (num.tryParse(t) != null) {
            write(num.parse(t));
          }
        },
      );
}
