import 'package:flutter/material.dart';

import 'field_format.dart';
import 'field_model.dart';
import 'picker_text_field.dart';

/// TIME_PICKER: an ISO time `HH:mm`, independent of the browser's 12/24 h
/// format; a date-time value shows its time.
class TimeField extends FieldWidget<String?> {
  /// Creates a time field on [model].
  const TimeField({super.key, required super.model, required super.label});

  @override
  State<TimeField> createState() => _TimeFieldState();
}

class _TimeFieldState extends FieldWidgetState<String?, TimeField> {
  late final TextEditingController _controller =
      TextEditingController(text: timePart(widget.model.value) ?? '');

  @override
  void showValue(String? value) => _controller.text = timePart(value) ?? '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    if (readOnly) return;
    final picked = await showTimePicker(
        context: context, initialTime: parseTime(_controller.text) ?? TimeOfDay.now());
    if (picked != null && mounted) {
      // ISO HH:mm, independent of the browser's 12/24 h format
      setState(() => _controller.text = isoTime(picked));
      write(_controller.text);
    }
  }

  void _clear() {
    setState(() => _controller.clear());
    write(null);
  }

  @override
  Widget build(BuildContext context) => PickerTextField(
      label: label, controller: _controller, icon: Icons.access_time,
      onPick: _pick, onClear: _clear, enabled: enabled, errorText: message);
}
