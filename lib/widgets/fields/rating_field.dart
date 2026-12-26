import 'package:flutter/material.dart';

import '../../theme/field_colors.dart';
import 'field_model.dart';

/// RATING: stars; a tap on a star sets 1..max; a tap on the current star
/// clears the rating (null, FB2 `dataForms.md` DF1.3). No value or 0 shows
/// no star.
class RatingField extends FieldWidget<int?> {
  /// Creates a rating of up to [max] stars on [model].
  const RatingField({super.key, required super.model, required super.label, required this.max});

  /// The number of stars.
  final int max;

  @override
  State<RatingField> createState() => _RatingFieldState();
}

class _RatingFieldState extends FieldWidgetState<int?, RatingField> {
  late int _rating = widget.model.value ?? 0;

  @override
  Widget build(BuildContext context) {
    final accent = FieldColors.of(context).accent;
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        errorText: message,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(
          widget.max,
          (i) => GestureDetector(
            onTap: () {
              if (readOnly) return;
              final cleared = _rating == i + 1;
              setState(() => _rating = cleared ? 0 : i + 1);
              write(cleared ? null : i + 1);
            },
            child: Icon(
              i < _rating ? Icons.star : Icons.star_border,
              color: accent,
              size: 24,
            ),
          ),
        ),
      ),
    );
  }
}
