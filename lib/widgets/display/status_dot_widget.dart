import 'package:flutter/material.dart';

import '../../theme/field_colors.dart';
import 'display_widget.dart';

/// A status dot (widgetLibrary.md WG8.1): a small round dot in the tone's
/// colour before the value's text, under the field label. No value: the
/// dot alone.
class StatusDotWidget extends DisplayWidget {
  /// Creates a status dot on [model].
  const StatusDotWidget({
    super.key,
    required super.model,
    super.renderer,
    super.tone,
    super.label,
    super.testIdBase,
    super.loading,
  });

  /// The dot's diameter.
  static const double size = 10;

  @override
  Widget buildDisplay(BuildContext context, DisplayWidgetState state) {
    final colors = FieldColors.of(context);
    return labelledDisplay(
      context,
      state.label,
      state.part(
        'display',
        Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(color: colors.toneFill(tone), shape: BoxShape.circle),
          ),
          SizedBox(width: colors.spacing.small),
          state.part('value', Text(state.text, style: TextStyle(color: colors.text, fontSize: colors.type.body))),
        ]),
      ),
    );
  }
}
