// Design tokens (widgetLibrary.md WG9.3): colour roles, spacing steps,
// type sizes and corner radii. Pure Dart (WG3.1): a colour is a 32-bit
// ARGB value (0xAARRGGBB), the binding turns it into a Flutter colour and
// maps the tokens to ThemeData (`lib/theme/token_theme.dart`).
//
// DesignTokens.standard carries the values the library drew before the
// tokens existed (the Bootstrap 5 colours of flutter_bootstrap5, Flutter's
// default Material 3 scheme and the Material palette shades the widgets
// named); `test/theme/token_values_test.dart` holds them to those values.
// Later an application can set its own tokens through the configuration
// (WL12); a dark set follows with the dark theme.

/// The colour roles. Values are ARGB (`0xAARRGGBB`).
final class ColorTokens {
  /// Creates the colour roles; each defaults to the library's standard value.
  const ColorTokens({
    this.primary = 0xFF0D6EFD,
    this.onPrimary = 0xFFFFFFFF,
    this.secondary = 0xFF6C757D,
    this.onSecondary = 0xFFFFFFFF,
    this.warning = 0xFFFFC107,
    this.onWarning = 0xFF000000,
    this.success = 0xFF198754,
    this.onSuccess = 0xFFFFFFFF,
    this.error = 0xFFB3261E,
    this.onError = 0xFFFFFFFF,
    this.destructive = 0xFFF44336,
    this.surface = 0xFFFEF7FF,
    this.onSurface = 0xFF1D1B20,
    this.disabledText = 0x61000000,
    this.chrome = 0xFF212529,
    this.onChrome = 0xFFFFFFFF,
    this.text = 0xFF000000,
    this.strongText = 0xDD000000,
    this.secondaryText = 0xFF757575,
    this.quietText = 0xFF9E9E9E,
    this.focusBorder = 0x80000000,
    this.listBackground = 0xFFFFFFFF,
    this.listBorder = 0xFFE0E0E0,
    this.cardBorder = 0xFFEEEEEE,
    this.tableHeader = 0xFFF5F5F5,
    this.tableRow = 0xFFFFFFFF,
    this.tableStripe = 0xFFF8F9FA,
    this.panelHeader = 0xFFF1F3F5,
    this.panelBorder = 0xFFDEE2E6,
    this.pendingRow = 0xFFFFF8E1,
    this.pendingBadge = 0xFFFFE082,
  });

  /// Primary actions: the filled button, the selected tab.
  final int primary;

  /// Text and icons on [primary].
  final int onPrimary;

  /// The accent of ticked boxes, the toggle's track, the slider and the
  /// rating stars; unselected tabs and the input border.
  final int secondary;

  /// Text and icons on [secondary] (a neutral display widget's fill).
  /// Provisional, like the other "on" colours of the display widgets:
  /// Bootstrap 5's `text-bg-secondary` pair (WB6; the user decides on a
  /// mock-up).
  final int onSecondary;

  /// Warnings: the fill of a warning Alert, Badge, status dot, the outline
  /// of a warning Chip, the strip of a warning Card.
  final int warning;

  /// Text and icons on [warning]. Provisional: Bootstrap 5's
  /// `text-bg-warning` pair, dark text (WB6; the user decides).
  final int onWarning;

  /// Success: the display widgets' success tone.
  final int success;

  /// Text and icons on [success]. Provisional: Bootstrap 5's
  /// `text-bg-success` pair, white text (WB6; the user decides).
  final int onSuccess;

  /// Messages, a field's outline with a message, a record not found; the
  /// display widgets' error tone.
  final int error;

  /// Text and icons on [error]. Provisional: Bootstrap 5's
  /// `text-bg-danger` pair, white text (WB6; the user decides).
  final int onError;

  /// The confirming button of a destructive action (Delete, Discard), a
  /// load error in the grid.
  final int destructive;

  /// A floating surface (the year grid).
  final int surface;

  /// Text on [surface].
  final int onSurface;

  /// The text of a locked value.
  final int disabledText;

  /// The app bar.
  final int chrome;

  /// Text and icons on [chrome].
  final int onChrome;

  /// Plain text: the floating label of an input.
  final int text;

  /// Strong text: panel and table headers.
  final int strongText;

  /// Secondary text in a list line, the grid's row count.
  final int secondaryText;

  /// Quiet text and icons: the lock icon, the prefix before a dotted path,
  /// a completion's icon, the grid's empty text.
  final int quietText;

  /// The outline of the focused input.
  final int focusBorder;

  /// The inline list under a text with completions: background and border.
  final int listBackground;
  /// The border of the inline list.
  final int listBorder;

  /// The outline of a card (the Card display widget).
  final int cardBorder;

  /// Table heading row; a table's plain and striped rows.
  final int tableHeader;
  /// A table's plain row.
  final int tableRow;
  /// A table's striped row.
  final int tableStripe;

  /// The header strip of an embedded panel (the grid) and its border.
  final int panelHeader;
  /// The border of an embedded panel.
  final int panelBorder;

  /// A grid row not saved yet, and its "pending" badge.
  final int pendingRow;
  /// The "pending" badge of a row not saved yet.
  final int pendingBadge;
}

/// The spacing steps, in logical pixels.
final class SpacingTokens {
  /// Creates the spacing steps with their standard values.
  const SpacingTokens({this.extraSmall = 4, this.small = 8, this.medium = 16, this.large = 24});

  /// The extra small step.
  final double extraSmall;
  /// The small step.
  final double small;
  /// The medium step.
  final double medium;
  /// The large step.
  final double large;
}

/// Type sizes, in logical pixels.
final class TypeTokens {
  /// Creates the type sizes with their standard values.
  const TypeTokens({this.small = 12, this.table = 13, this.body = 14, this.title = 16});

  /// Small text: notes, list details.
  final double small;

  /// Table cells and headers.
  final double table;

  /// Body text in forms and panel titles.
  final double body;

  /// The text role `title` of a renderer (renderables.md RN14.7): a card's
  /// heading, a Group's title. Fits a 44 px grid row on one line.
  final double title;
}

/// Corner radii, in logical pixels.
final class RadiusTokens {
  /// Creates the corner radii with their standard values.
  const RadiusTokens({this.control = 0, this.small = 4});

  /// Buttons, inputs, cards and dialogs: square corners.
  final double control;

  /// Small floating parts: an inline list, an action icon's ink; an
  /// Alert and a Badge.
  final double small;
}

/// One set of design tokens.
final class DesignTokens {
  /// Creates a token set; each part defaults to the standard one.
  const DesignTokens({
    this.colors = const ColorTokens(),
    this.spacing = const SpacingTokens(),
    this.type = const TypeTokens(),
    this.radius = const RadiusTokens(),
  });

  /// The colour roles.
  final ColorTokens colors;
  /// The spacing steps.
  final SpacingTokens spacing;
  /// The type sizes.
  final TypeTokens type;
  /// The corner radii.
  final RadiusTokens radius;

  /// The library's light set: today's values.
  static const standard = DesignTokens();
}
