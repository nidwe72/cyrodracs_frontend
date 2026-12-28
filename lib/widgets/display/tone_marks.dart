import 'package:flutter/material.dart';

import '../../core/display.dart';
import '../../theme/field_colors.dart';

// The looks of the small display marks, shared by the form display widgets
// (badge_widget.dart, chip_widget.dart, status_dot_widget.dart;
// widgetLibrary.md WG8.1) and the renderer's display leaves Badge, Chip and
// StatusDot (lib/widgets/rendered/rendered_view.dart; renderables.md RN2.2,
// phase 1b-1), so a renderer piece looks exactly like today's form element.

/// A Badge's box: a small filled box in the [tone]'s colour around [child]
/// (its text in [textStyle]).
class ToneBadgeBox extends StatelessWidget {
  /// A badge box in [tone] around [child].
  const ToneBadgeBox({super.key, required this.tone, required this.child});

  /// The colour role.
  final DisplayTone tone;

  /// The badge's text, usually a [Text] in [textStyle].
  final Widget child;

  /// The badge text: small and bold, in the "on" colour of [tone].
  static TextStyle textStyle(BuildContext context, DisplayTone tone) {
    final colors = FieldColors.of(context);
    return TextStyle(color: colors.onTone(tone), fontWeight: FontWeight.bold, fontSize: colors.type.small);
  }

  @override
  Widget build(BuildContext context) {
    final colors = FieldColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.toneFill(tone),
        borderRadius: BorderRadius.circular(colors.smallRadius),
      ),
      padding: EdgeInsets.symmetric(horizontal: colors.spacing.small, vertical: 3),
      child: child,
    );
  }
}

/// One chip: a rounded box outlined in the [tone]'s colour around [child]
/// (its text in [textStyle]).
class ToneChipBox extends StatelessWidget {
  /// A chip in [tone] around [child].
  const ToneChipBox({super.key, required this.tone, required this.child});

  /// The colour role (the outline).
  final DisplayTone tone;

  /// The chip's text, usually a [Text] in [textStyle].
  final Widget child;

  /// The chip text: body size in the plain text colour.
  static TextStyle textStyle(BuildContext context) {
    final colors = FieldColors.of(context);
    return TextStyle(color: colors.text, fontSize: colors.type.body);
  }

  @override
  Widget build(BuildContext context) {
    final colors = FieldColors.of(context);
    return Container(
      decoration: ShapeDecoration(
        color: colors.surface,
        shape: StadiumBorder(side: BorderSide(color: colors.toneFill(tone), width: 1.5)),
      ),
      padding: EdgeInsets.symmetric(horizontal: colors.spacing.small + 4, vertical: 4),
      child: child,
    );
  }
}

/// A status dot before its word: the round dot in the [tone]'s colour, a
/// small gap, then [child] (its text in [textStyle]).
class ToneDotRow extends StatelessWidget {
  /// A dot in [tone] before [child].
  const ToneDotRow({super.key, required this.tone, required this.child});

  /// The dot's diameter.
  static const double size = 10;

  /// The colour role (the dot).
  final DisplayTone tone;

  /// The word, usually a [Text] in [textStyle].
  final Widget child;

  /// The word: body size in the plain text colour.
  static TextStyle textStyle(BuildContext context) {
    final colors = FieldColors.of(context);
    return TextStyle(color: colors.text, fontSize: colors.type.body);
  }

  @override
  Widget build(BuildContext context) {
    final colors = FieldColors.of(context);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: colors.toneFill(tone), shape: BoxShape.circle),
      ),
      SizedBox(width: colors.spacing.small),
      child,
    ]);
  }
}
