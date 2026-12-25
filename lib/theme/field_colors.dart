import 'package:flutter/material.dart';
import 'package:flutter_bootstrap5/flutter_bootstrap5.dart';

/// The one place the field widgets (`lib/widgets/fields/`) and the action
/// buttons (`lib/widgets/action_button.dart`) take their colours from (widgetLibrary.md WG9.3): from the theme, until the design
/// tokens of 0.6.0 replace this helper. The files in `lib/widgets/fields/`
/// never name a colour themselves (checked by
/// `test/widgets/fields/field_colors_check_test.dart`).
class FieldColors {
  FieldColors.of(this._context);

  final BuildContext _context;

  ThemeData get _theme => Theme.of(_context);

  /// Ticked boxes, the toggle's track, the slider and the rating stars:
  /// the Bootstrap theme's secondary colour.
  Color get accent => BootstrapTheme.of(_context).colors.secondary;

  /// The toggle's thumb when on.
  Color get onAccent => Colors.white;

  /// Messages and the red outline of a field with a message, a record that
  /// is not found.
  Color get error => _theme.colorScheme.error;

  /// The text of a locked value.
  Color get disabledText => _theme.disabledColor;

  /// The lock icon of a locked value.
  Color get lockIcon => Colors.grey;

  /// Text on a surface (the year grid's buttons).
  Color get onSurface => _theme.colorScheme.onSurface;

  /// The confirming button of a destructive action (Delete, Discard).
  Color get destructive => Colors.red;

  /// A floating surface (the year grid).
  Color get surface => _theme.colorScheme.surface;
}
