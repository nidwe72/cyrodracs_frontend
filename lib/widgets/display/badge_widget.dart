import 'package:flutter/material.dart';

import 'display_widget.dart';
import 'tone_marks.dart';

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
    final text = state.text;
    return labelledDisplay(
      context,
      state.label,
      state.part(
        'display',
        text.isEmpty
            ? const SizedBox(height: 20)
            : ToneBadgeBox(
                tone: tone,
                child: state.part('value', Text(text, style: ToneBadgeBox.textStyle(context, tone))),
              ),
      ),
    );
  }
}
