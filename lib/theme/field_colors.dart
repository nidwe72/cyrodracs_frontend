import 'package:flutter/material.dart';

import '../core/tokens.dart';
import 'token_theme.dart';

/// The one place the moved widgets take their colours from
/// (widgetLibrary.md WG9.3): the field widgets (`lib/widgets/fields/`), the
/// action buttons and the other files directly in `lib/widgets/`, and the
/// form grid (`lib/widgets/grid/form_grid.dart`). The colours are the design
/// tokens (`lib/core/tokens.dart`) of the theme ([TokenTheme]); error,
/// surface and the disabled text come from the theme's scheme, which the
/// binding fills from the same tokens (`tokenThemeData`). Those files never
/// name a colour themselves (checked by
/// `test/widgets/fields/field_colors_check_test.dart`).
class FieldColors {
  FieldColors.of(this._context);

  final BuildContext _context;

  ThemeData get _theme => Theme.of(_context);

  ColorTokens get _tokens => TokenTheme.of(_context).colors;

  /// Ticked boxes, the toggle's track, the slider and the rating stars.
  Color get accent => tokenColor(_tokens.secondary);

  /// The toggle's thumb when on.
  Color get onAccent => tokenColor(_tokens.onPrimary);

  /// Messages and the red outline of a field with a message, a record that
  /// is not found.
  Color get error => _theme.colorScheme.error;

  /// The text of a locked value.
  Color get disabledText => _theme.disabledColor;

  /// The lock icon of a locked value.
  Color get lockIcon => tokenColor(_tokens.quietText);

  /// Text on a surface (the year grid's buttons).
  Color get onSurface => _theme.colorScheme.onSurface;

  /// The confirming button of a destructive action (Delete, Discard), a
  /// load error.
  Color get destructive => tokenColor(_tokens.destructive);

  /// A floating surface (the year grid).
  Color get surface => _theme.colorScheme.surface;

  /// The inline list under a text with completions (the config editor's
  /// lists, as they were drawn by hand): its background and border.
  Color get listBackground => tokenColor(_tokens.listBackground);
  Color get listBorder => tokenColor(_tokens.listBorder);

  /// Quiet text: the prefix before a dotted path, a completion's icon, the
  /// grid's empty text.
  Color get quietText => tokenColor(_tokens.quietText);

  /// Secondary text in a list line (a completion's Java type), the grid's
  /// row count.
  Color get secondaryText => tokenColor(_tokens.secondaryText);

  /// The grid's committed rows: plain and striped.
  Color get tableRow => tokenColor(_tokens.tableRow);
  Color get tableStripe => tokenColor(_tokens.tableStripe);

  /// A grid row not saved yet, and its "pending" badge.
  Color get pendingRow => tokenColor(_tokens.pendingRow);
  Color get pendingBadge => tokenColor(_tokens.pendingBadge);
}
