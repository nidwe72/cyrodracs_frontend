import 'package:flutter/material.dart';

import '../../theme/field_colors.dart';
import 'field_ids.dart';

/// The message place under a form element (FC1, `validity.md` VR7.2):
/// always there, empty when the value is fine, so a message appearing or
/// disappearing never rebuilds the field (it keeps focus and cursor).
/// With a message the field gets a red outline and a red label, and the
/// message stands under it (part `<base>.invalid`).
class FieldMessage extends StatelessWidget {
  /// The base test ID the message part is named from.
  final String testIdBase;
  /// The message shown under the field; null when the value is fine.
  final String? message;
  /// The field.
  final Widget child;

  /// Creates the message place around [child].
  const FieldMessage({super.key, required this.testIdBase, required this.message, required this.child});

  static InputBorder _red(InputBorder? b, Color color, double width) {
    final side = BorderSide(color: color, width: width);
    return b is OutlineInputBorder ? b.copyWith(borderSide: side) : OutlineInputBorder(borderSide: side);
  }

  static ThemeData _invalid(ThemeData theme, Color error) {
    final t = theme.inputDecorationTheme;
    final labelStyle = TextStyle(color: error);
    return theme.copyWith(
      inputDecorationTheme: t.copyWith(
        border: _red(t.border, error, 1),
        enabledBorder: _red(t.enabledBorder ?? t.border, error, 1),
        focusedBorder: _red(t.focusedBorder ?? t.border, error, 2),
        labelStyle: labelStyle,
        floatingLabelStyle: labelStyle,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = FieldColors.of(context).error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Theme(data: message == null ? theme : _invalid(theme, error), child: child),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 22),
          child: Padding(
            padding: const EdgeInsets.only(left: 12, top: 4, bottom: 2),
            child: partTestId(testIdBase, 'invalid', Text(message ?? '',
                style: TextStyle(color: error, fontSize: 12))),
          ),
        ),
      ],
    );
  }
}
