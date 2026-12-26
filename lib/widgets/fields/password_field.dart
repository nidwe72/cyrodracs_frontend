import 'package:flutter/material.dart';

import 'field_model.dart';

/// INPUT_PASSWORD: hidden text with a button that shows it.
class PasswordField extends FieldWidget<String?> {
  /// Creates a password field on [model].
  const PasswordField({super.key, required super.model, required super.label});

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends FieldWidgetState<String?, PasswordField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      initialValue: widget.model.value,
      enabled: enabled,
      obscureText: _obscure,
      decoration: InputDecoration(
        labelText: label,
        errorText: message,
        suffixIcon: IconButton(
          icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off, size: 18),
          onPressed: () => setState(() => _obscure = !_obscure),
        ),
      ),
      onChanged: write,
    );
  }
}
