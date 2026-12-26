import 'package:flutter/material.dart';

import '../../core/display.dart';
import '../../theme/field_colors.dart';
import 'display_widget.dart';

/// A Card (widgetLibrary.md WG8.1): an outlined surface with square
/// corners, the label as its title and the value's text as its body; a
/// strip along the top in the tone's colour (none for neutral).
class CardWidget extends DisplayWidget {
  /// Creates a Card on [model].
  const CardWidget({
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
    final title = state.label;
    return state.part(
      'display',
      Container(
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border.all(color: colors.cardBorder),
          borderRadius: BorderRadius.circular(colors.controlRadius),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          if (tone != DisplayTone.neutral) Container(height: 4, color: colors.toneFill(tone)),
          Padding(
            padding: EdgeInsets.all(colors.spacing.medium),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              if (title != null)
                Padding(
                  padding: EdgeInsets.only(bottom: colors.spacing.extraSmall),
                  child: Text(title,
                      style: TextStyle(
                          color: colors.strongText, fontWeight: FontWeight.bold, fontSize: colors.type.body)),
                ),
              state.part('value', Text(state.text, style: TextStyle(color: colors.text, fontSize: colors.type.body))),
            ]),
          ),
        ]),
      ),
    );
  }
}
