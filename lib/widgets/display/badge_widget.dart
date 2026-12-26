import 'package:flutter/material.dart';

import '../../theme/field_colors.dart';
import 'display_widget.dart';

/// A Badge (widgetLibrary.md WG8.1): the value's text, small and bold, on
/// a small filled box in the tone's colour, under the field label. No
/// value: no box.
class BadgeWidget extends DisplayWidget {
  /// Creates a Badge on [model].
  const BadgeWidget({
    super.key,
    required super.model,
    super.renderer,
    super.tone,
    super.label,
    super.testIdBase,
    super.loading,
  });

  @override
  Widget buildDisplay(BuildContext context, DisplayWidgetState state) {
    final colors = FieldColors.of(context);
    final text = state.text;
    return labelledDisplay(
      context,
      state.label,
      state.part(
        'display',
        text.isEmpty
            ? const SizedBox(height: 20)
            : Container(
                decoration: BoxDecoration(
                  color: colors.toneFill(tone),
                  borderRadius: BorderRadius.circular(colors.smallRadius),
                ),
                padding: EdgeInsets.symmetric(horizontal: colors.spacing.small, vertical: 3),
                child: state.part(
                    'value',
                    Text(text,
                        style: TextStyle(
                            color: colors.onTone(tone), fontWeight: FontWeight.bold, fontSize: colors.type.small))),
              ),
      ),
    );
  }
}
