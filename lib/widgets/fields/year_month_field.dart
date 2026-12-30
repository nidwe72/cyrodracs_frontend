import 'package:date_picker_plus/date_picker_plus.dart';
import 'package:flutter/material.dart';

import 'field_model.dart';

/// DATE_PICKER_YEAR_MONTH: `YYYY-MM`, typed or picked from a month
/// picker. Typed text counts once it is a complete year-month (or empty);
/// other text is marked "Use YYYY-MM" when the form validates.
class YearMonthField extends FieldWidget<String?> {
  /// Creates a year-month field on [model].
  const YearMonthField({super.key, required super.model, required super.label});

  @override
  State<YearMonthField> createState() => _YearMonthFieldState();
}

class _YearMonthFieldState extends FieldWidgetState<String?, YearMonthField> {
  late final TextEditingController _controller;
  static final _pattern = RegExp(r'^\d{4}-\d{2}$');

  static String _text(String? value) {
    final v = value ?? '';
    return v.length > 7 ? v.substring(0, 7) : v;
  }

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _text(widget.model.value));
  }

  /// A value from outside replaces the text, the cursor at its end.
  @override
  void showValue(String? value) {
    final t = _text(value);
    if (t != _controller.text) {
      _controller.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (ctx) => Dialog(
        child: SizedBox(
          width: 328,
          height: 400,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: MonthPicker(
              minDate: DateTime(1800),
              maxDate: DateTime(2200),
              onDateSelected: (value) => Navigator.pop(ctx, value),
            ),
          ),
        ),
      ),
    );
    if (picked != null) {
      setState(() {
        _controller.text =
            '${picked.year}-${picked.month.toString().padLeft(2, '0')}';
      });
      write(_controller.text);
    }
  }

  void _clear() {
    setState(() => _controller.clear());
    write(null);
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: _controller,
      enabled: enabled,
      decoration: InputDecoration(
        labelText: label,
        hintText: 'YYYY-MM',
        errorText: message,
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_controller.text.isNotEmpty)
              IconButton(
                icon: const Icon(Icons.clear, size: 18),
                onPressed: readOnly ? null : _clear,
              ),
            IconButton(
              icon: const Icon(Icons.calendar_today, size: 18),
              onPressed: readOnly ? null : _pick,
            ),
          ],
        ),
      ),
      validator: (v) => v != null && v.isNotEmpty && !_pattern.hasMatch(v) ? 'Use YYYY-MM' : null,
      onChanged: (v) {
        setState(() {});
        // Typed text counts once it is a complete year-month (or empty).
        if (v.isEmpty) {
          write(null);
        } else if (_pattern.hasMatch(v)) {
          write(v);
        }
      },
    );
  }
}
