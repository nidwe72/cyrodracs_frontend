import 'package:flutter/material.dart';

import '../../theme/field_colors.dart';
import 'display_widget.dart';

/// Chips (widgetLibrary.md WG8.1): one rounded chip outlined in the
/// tone's colour per item of a list value (one for any other value), each
/// item's text by the renderer, under the field label. Parts `.display`
/// (all chips) and `.chip.<n>` (the n-th, from 0).
class ChipWidget extends DisplayWidget {
  /// Creates Chips on [model].
  const ChipWidget({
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
    final value = state.value;
    final items = value is List ? value : (value == null ? const [] : [value]);
    final texts = [for (final i in items) renderer(i)].where((t) => t.isNotEmpty).toList();
    return labelledDisplay(
      context,
      state.label,
      state.part(
        'display',
        texts.isEmpty
            ? const SizedBox(height: 20)
            : Wrap(spacing: colors.spacing.small, runSpacing: colors.spacing.extraSmall, children: [
                for (var i = 0; i < texts.length; i++)
                  state.part(
                    'chip.$i',
                    Container(
                      decoration: ShapeDecoration(
                        color: colors.surface,
                        shape: StadiumBorder(side: BorderSide(color: colors.toneFill(tone), width: 1.5)),
                      ),
                      padding: EdgeInsets.symmetric(horizontal: colors.spacing.small + 4, vertical: 4),
                      child: Text(texts[i], style: TextStyle(color: colors.text, fontSize: colors.type.body)),
                    ),
                  ),
              ]),
      ),
    );
  }
}
