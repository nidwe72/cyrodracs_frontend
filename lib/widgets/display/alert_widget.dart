import 'package:flutter/material.dart';

import '../../core/display.dart';
import '../../theme/field_colors.dart';
import 'display_widget.dart';

/// An Alert (widgetLibrary.md WG8.1): a box in the tone's colour with an
/// icon, the label as its title and the value's text. Shown only while
/// the value has text: an Alert without a message takes no space.
class AlertWidget extends DisplayWidget {
  /// Creates an Alert on [model].
  const AlertWidget({
    super.key,
    required super.model,
    super.renderer,
    super.tone,
    super.label,
    super.testIdBase,
    super.loading,
  });

  /// The icon of each tone.
  static IconData iconOf(DisplayTone tone) => switch (tone) {
        DisplayTone.neutral => Icons.info_outline,
        DisplayTone.primary => Icons.info,
        DisplayTone.success => Icons.check_circle_outline,
        DisplayTone.warning => Icons.warning_amber,
        DisplayTone.error => Icons.error_outline,
      };

  @override
  Widget buildDisplay(BuildContext context, DisplayWidgetState state) {
    final text = state.text;
    if (text.isEmpty) return const SizedBox.shrink();
    final colors = FieldColors.of(context);
    final on = colors.onTone(tone);
    final title = state.label;
    return state.part(
      'display',
      Container(
        decoration: BoxDecoration(
          color: colors.toneFill(tone),
          borderRadius: BorderRadius.circular(colors.smallRadius),
        ),
        padding: EdgeInsets.symmetric(horizontal: colors.spacing.medium, vertical: colors.spacing.small + 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(iconOf(tone), color: on, size: 20),
          SizedBox(width: colors.spacing.small + 4),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              if (title != null)
                Text(title, style: TextStyle(color: on, fontWeight: FontWeight.bold, fontSize: colors.type.body)),
              state.part('value', Text(text, style: TextStyle(color: on, fontSize: colors.type.body))),
            ]),
          ),
        ]),
      ),
    );
  }
}
