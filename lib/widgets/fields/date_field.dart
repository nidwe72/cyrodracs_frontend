import 'package:date_picker_plus/date_picker_plus.dart';
import 'package:flutter/material.dart';

import 'field_format.dart';
import 'field_model.dart';
import 'picker_text_field.dart';

/// DATE_PICKER: an ISO date `yyyy-MM-dd` picked from a calendar (1800 to
/// 2200); a longer value is cut to its date.
class DateField extends FieldWidget<String?> {
  /// Creates a date field on [model].
  const DateField({super.key, required super.model, required super.label});

  @override
  State<DateField> createState() => _DateFieldState();
}

class _DateFieldState extends FieldWidgetState<String?, DateField> {
  late final TextEditingController _controller;

  static String _text(String? value) {
    final v = value ?? '';
    return v.length > 10 ? v.substring(0, 10) : v;
  }

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _text(widget.model.value));
  }

  @override
  void showValue(String? value) => _controller.text = _text(value);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    if (readOnly) return;
    final picked = await showDatePickerDialog(
      context: context,
      initialDate: DateTime.tryParse(_controller.text) ?? DateTime.now(),
      minDate: DateTime(1800),
      maxDate: DateTime(2200),
    );
    if (picked != null) {
      setState(() => _controller.text = isoDate(picked));
      write(_controller.text);
    }
  }

  void _clear() {
    setState(() => _controller.clear());
    write(null);
  }

  @override
  Widget build(BuildContext context) => PickerTextField(
      label: label, controller: _controller, icon: Icons.calendar_today,
      onPick: _pick, onClear: _clear, enabled: enabled, errorText: message);
}
