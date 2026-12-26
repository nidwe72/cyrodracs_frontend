import 'package:flutter/material.dart';

import '../core/display.dart';
import '../core/tokens.dart';
import 'token_theme.dart';

/// The one place the moved widgets take their colours from
/// (widgetLibrary.md WG9.3): the field widgets (`lib/widgets/fields/`), the
/// action buttons and the other files directly in `lib/widgets/`, and the
/// form grid (`lib/widgets/grid/form_grid.dart`), and the display widgets
/// (`lib/widgets/display/`). The colours are the design
/// tokens (`lib/core/tokens.dart`) of the theme ([TokenTheme]); error,
/// surface and the disabled text come from the theme's scheme, which the
/// binding fills from the same tokens (`tokenThemeData`). Those files never
/// name a colour themselves (checked by
/// `test/widgets/fields/field_colors_check_test.dart`).
class FieldColors {
  /// The colours for widgets below the given context's theme.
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
  /// The border of the inline list.
  Color get listBorder => tokenColor(_tokens.listBorder);

  /// Quiet text: the prefix before a dotted path, a completion's icon, the
  /// grid's empty text.
  Color get quietText => tokenColor(_tokens.quietText);

  /// Secondary text in a list line (a completion's Java type), the grid's
  /// row count.
  Color get secondaryText => tokenColor(_tokens.secondaryText);

  /// The grid's committed rows: plain and striped.
  Color get tableRow => tokenColor(_tokens.tableRow);
  /// The striped committed rows of the grid.
  Color get tableStripe => tokenColor(_tokens.tableStripe);

  // ── Display widgets (widgetLibrary.md WG8.1, phase WB6) ──────────────

  /// The fill of a display widget in [tone] (an Alert's box, a Badge, a
  /// status dot; the outline of a Chip, the strip of a Card): the token
  /// role of the tone, `secondary` for neutral.
  Color toneFill(DisplayTone tone) => tokenColor(switch (tone) {
        DisplayTone.neutral => _tokens.secondary,
        DisplayTone.primary => _tokens.primary,
        DisplayTone.success => _tokens.success,
        DisplayTone.warning => _tokens.warning,
        DisplayTone.error => _tokens.error,
      });

  /// Text and icons on [toneFill] (provisional "on" colours, the user
  /// decides on a mock-up).
  Color onTone(DisplayTone tone) => tokenColor(switch (tone) {
        DisplayTone.neutral => _tokens.onSecondary,
        DisplayTone.primary => _tokens.onPrimary,
        DisplayTone.success => _tokens.onSuccess,
        DisplayTone.warning => _tokens.onWarning,
        DisplayTone.error => _tokens.onError,
      });

  /// Plain text on a surface (a Chip's text, a status dot's text, a Card's
  /// body).
  Color get text => tokenColor(_tokens.text);

  /// Strong text: a Card's title.
  Color get strongText => tokenColor(_tokens.strongText);

  /// A Card's outline.
  Color get cardBorder => tokenColor(_tokens.cardBorder);

  /// The corner radius of small parts: an Alert, a Badge.
  double get smallRadius => TokenTheme.of(_context).radius.small;

  /// The corner radius of controls and cards (square).
  double get controlRadius => TokenTheme.of(_context).radius.control;

  /// The spacing steps and type sizes of the tokens.
  SpacingTokens get spacing => TokenTheme.of(_context).spacing;
  /// The type sizes of the tokens.
  TypeTokens get type => TokenTheme.of(_context).type;

  /// A grid row not saved yet, and its "pending" badge.
  Color get pendingRow => tokenColor(_tokens.pendingRow);
  /// The "pending" badge of a row not saved yet.
  Color get pendingBadge => tokenColor(_tokens.pendingBadge);
}
