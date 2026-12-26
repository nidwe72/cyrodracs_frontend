import 'package:flutter/material.dart';

import 'field_model.dart';

/// INPUT_STRING, INPUT_EMAIL and TEXTAREA: a text field. [keyboardType]
/// e-mail for INPUT_EMAIL; [maxLines] above 1 and [alignLabelWithHint] for
/// a long text. Reports every keystroke; the form turns empty text into no
/// value.
class TextInputField extends FieldWidget<String?> {
  /// Creates a text field on [model].
  const TextInputField({
    super.key,
    required super.model,
    required super.label,
    this.keyboardType,
    this.maxLines = 1,
    this.alignLabelWithHint,
  });

  /// The keyboard type (e-mail for INPUT_EMAIL).
  final TextInputType? keyboardType;
  /// The number of lines; above 1 for a long text.
  final int maxLines;
  /// Aligns the label with the hint (a long text).
  final bool? alignLabelWithHint;

  @override
  State<TextInputField> createState() => _TextInputFieldState();
}

class _TextInputFieldState extends FieldWidgetState<String?, TextInputField> {
  @override
  Widget build(BuildContext context) => TextFormField(
        initialValue: widget.model.value,
        enabled: enabled,
        decoration: InputDecoration(
          labelText: label,
          alignLabelWithHint: widget.alignLabelWithHint,
          errorText: message,
        ),
        keyboardType: widget.keyboardType,
        maxLines: widget.maxLines,
        onChanged: write,
      );
}
