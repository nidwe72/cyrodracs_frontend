import 'package:flutter/material.dart';

import 'field_format.dart';
import 'field_model.dart';
import 'picker_text_field.dart';

/// DATE_RANGE_PICKER: an ISO 8601 interval `start/end`, shown as
/// `start – end`.
class DateRangeField extends FieldWidget<String?> {
  /// Creates a date range field on [model].
  const DateRangeField({super.key, required super.model, required super.label});

  @override
  State<DateRangeField> createState() => _DateRangeFieldState();
}

class _DateRangeFieldState extends FieldWidgetState<String?, DateRangeField> {
  /// ISO 8601 interval `start/end`; shown as `start – end`.
  String? _iso;
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    final v = widget.model.value;
    if (v != null && v.contains('/')) _iso = v;
    _controller = TextEditingController(text: _iso?.replaceFirst('/', ' – ') ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    if (readOnly) return;
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
      initialDateRange: DateTimeRange(
        start: DateTime.now(),
        end: DateTime.now().add(const Duration(days: 7)),
      ),
    );
    if (range != null) {
      setState(() {
        _iso = '${isoDate(range.start)}/${isoDate(range.end)}';
        _controller.text = _iso!.replaceFirst('/', ' – ');
      });
      write(_iso);
    }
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
      label: label, controller: _controller, icon: Icons.date_range,
      onPick: _pick, onClear: _clear, enabled: enabled, errorText: message);
}
