import 'package:flutter/material.dart';
import 'package:flutter_bootstrap5/flutter_bootstrap5.dart';

import '../core/tokens.dart';
import 'app_theme.dart';

/// The design tokens inside [ThemeData] (widgetLibrary.md WG9.3): the
/// binding's carrier, read by the one helper `FieldColors`.
class TokenTheme extends ThemeExtension<TokenTheme> {
  /// Carries [tokens] in the theme.
  const TokenTheme(this.tokens);

  /// The design tokens the theme was built from.
  final DesignTokens tokens;

  /// The tokens of [context]'s theme; [DesignTokens.standard] when the theme
  /// carries none (a widget test on a plain `MaterialApp`).
  static DesignTokens of(BuildContext context) =>
      Theme.of(context).extension<TokenTheme>()?.tokens ?? DesignTokens.standard;

  @override
  TokenTheme copyWith({DesignTokens? tokens}) => TokenTheme(tokens ?? this.tokens);

  @override
  TokenTheme lerp(TokenTheme? other, double t) => t < 0.5 || other == null ? this : other;

  /// Equal when they carry the same token set, so a rebuilt theme with the
  /// same tokens is the same theme.
  @override
  bool operator ==(Object other) => other is TokenTheme && identical(other.tokens, tokens);

  @override
  int get hashCode => identityHashCode(tokens);
}

/// A token colour as a Flutter colour.
Color tokenColor(int argb) => Color(argb);

/// Maps [tokens] to the library's [ThemeData] (WG9.3): Flutter's default
/// Material 3 scheme with the tokens' error and surface colours (the token
/// `disabledText` equals Flutter's default `disabledColor`), the
/// component themes of the app (square corners, the input borders, the
/// table) and the tokens themselves as a [TokenTheme] extension. [bootstrap]
/// adds the Bootstrap text sizes of the current screen.
ThemeData tokenThemeData(DesignTokens tokens, ScreenData bootstrap) {
  final c = tokens.colors;
  final square = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(tokens.radius.control));
  final base = ThemeData();
  return bootstrap.toTheme(
    theme: ThemeData(
      colorScheme: base.colorScheme.copyWith(
        error: tokenColor(c.error),
        surface: tokenColor(c.surface),
        onSurface: tokenColor(c.onSurface),
      ),
      // disabledText is Flutter's default disabledColor; passing it here
      // would also set the legacy buttonTheme's disabled colour.
      extensions: [TokenTheme(tokens)],
      appBarTheme: AppBarTheme(
        backgroundColor: tokenColor(c.chrome),
        foregroundColor: tokenColor(c.onChrome),
        elevation: 0,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: tokenColor(c.primary),
        unselectedLabelColor: tokenColor(c.secondary),
        indicatorColor: tokenColor(c.primary),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: tokenColor(c.primary),
          foregroundColor: tokenColor(c.onPrimary),
          shape: square,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(shape: square),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(shape: square),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.radius.control),
          borderSide: BorderSide(color: tokenColor(c.secondary)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.radius.control),
          borderSide: BorderSide(color: tokenColor(c.focusBorder), width: 2),
        ),
        floatingLabelStyle: TextStyle(color: tokenColor(c.text)),
        floatingLabelBehavior: FloatingLabelBehavior.always,
        contentPadding: EdgeInsets.symmetric(
            horizontal: tokens.spacing.small + tokens.spacing.extraSmall, vertical: tokens.spacing.small),
      ),
      cardTheme: CardThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radius.control),
          side: BorderSide(color: tokenColor(c.cardBorder)),
        ),
        elevation: 0,
        margin: EdgeInsets.zero,
      ),
      dialogTheme: DialogThemeData(shape: square),
      dataTableTheme: DataTableThemeData(
        headingRowColor: WidgetStateProperty.all(tokenColor(c.tableHeader)),
        headingTextStyle: AppTheme.tableHeaderStyle,
        dataTextStyle: TextStyle(fontSize: tokens.type.table),
        columnSpacing: tokens.spacing.large,
        horizontalMargin: tokens.spacing.medium,
      ),
    ),
  );
}
