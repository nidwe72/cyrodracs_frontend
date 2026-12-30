import 'package:flutter/material.dart';

import 'field_format.dart';
import 'field_model.dart';
import 'picker_text_field.dart';

/// DATE_TIME_PICKER: an ISO date-time `yyyy-MM-ddTHH:mm`, picked as a date
/// and then a time, shown with a space instead of the `T`.
class DateTimeField extends FieldWidget<String?> {
  /// Creates a date-time field on [model].
  const DateTimeField({super.key, required super.model, required super.label});

  @override
  State<DateTimeField> createState() => _DateTimeFieldState();
}

class _DateTimeFieldState extends FieldWidgetState<String?, DateTimeField> {
  /// The ISO value `yyyy-MM-ddTHH:mm`; the field shows it with a space.
  String? _iso;
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    showValue(widget.model.value);
  }

  @override
  void showValue(String? value) {
    _iso = value != null && value.length >= 16 ? value.substring(0, 16) : null;
    _controller.text = _iso?.replaceFirst('T', ' ') ?? '';
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    if (readOnly) return;
    final current = _iso != null ? DateTime.tryParse(_iso!) : null;
    final date = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
        context: context,
        initialTime: current != null ? TimeOfDay.fromDateTime(current) : TimeOfDay.now());
    if (time == null || !mounted) return;
    setState(() {
      _iso = '${isoDate(date)}T${isoTime(time)}';
      _controller.text = _iso!.replaceFirst('T', ' ');
    });
    write(_iso);
  }

  void _clear() {
    setState(() {
      _iso = null;
      _controller.clear();
    });
    write(null);
  }

  @override
  Widget build(BuildContext context) => PickerTextField(
      label: label, controller: _controller, icon: Icons.calendar_today,
      onPick: _pick, onClear: _clear, enabled: enabled, errorText: message);
}
