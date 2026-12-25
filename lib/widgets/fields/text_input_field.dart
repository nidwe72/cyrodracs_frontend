import 'package:flutter/material.dart';

import 'field_model.dart';

/// INPUT_STRING, INPUT_EMAIL and TEXTAREA: a text field. [keyboardType]
/// e-mail for INPUT_EMAIL; [maxLines] above 1 and [alignLabelWithHint] for
/// a long text. Reports every keystroke; the form turns empty text into no
/// value.
class TextInputField extends FieldWidget<String?> {
  const TextInputField({
    super.key,
    required super.model,
    required super.label,
    this.keyboardType,
    this.maxLines = 1,
    this.alignLabelWithHint,
  });

  final TextInputType? keyboardType;
  final int maxLines;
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
