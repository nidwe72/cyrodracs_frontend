import 'package:cyrodracs_frontend/core/tokens.dart';
import 'package:cyrodracs_frontend/theme/app_theme.dart';
import 'package:cyrodracs_frontend/theme/field_colors.dart';
import 'package:cyrodracs_frontend/theme/token_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bootstrap5/flutter_bootstrap5.dart';
import 'package:flutter_test/flutter_test.dart';

/// The standard design tokens carry the values the library drew before
/// them (widgetLibrary.md WG9.3, T0 WB7a): Bootstrap's colours, Flutter's
/// default scheme, the Material shades the widgets named, AppTheme's
/// constants.
void main() {
  const t = DesignTokens.standard;
  final c = DesignTokens.standard.colors;
  const bs = FB5Colors();
  Color v(int argb) => Color(argb);

  test('colour roles equal the colours used before', () {
    final scheme = ThemeData().colorScheme;
    expect(v(c.primary), bs.primary);
    expect(v(c.onPrimary), bs.white);
    expect(v(c.secondary), bs.secondary);
    expect(v(c.warning), bs.warning);
    expect(v(c.success), bs.success);
    expect(v(c.chrome), bs.dark);
    expect(v(c.onChrome), bs.white);
    expect(v(c.focusBorder), bs.black50);
    expect(v(c.error), scheme.error);
    expect(v(c.surface), scheme.surface);
    expect(v(c.onSurface), scheme.onSurface);
    expect(v(c.disabledText), ThemeData().disabledColor);
    expect(v(c.destructive).toARGB32(), Colors.red.toARGB32());
    expect(v(c.quietText).toARGB32(), Colors.grey.toARGB32());
    expect(v(c.secondaryText), Colors.grey.shade600);
    expect(v(c.listBackground), Colors.white);
    expect(v(c.listBorder), Colors.grey.shade300);
    expect(v(c.cardBorder), Colors.grey.shade200);
    expect(v(c.tableHeader), Colors.grey.shade100);
    expect(v(c.tableRow), Colors.white);
    expect(v(c.tableStripe), AppTheme.tableStripeColor);
    expect(v(c.panelHeader), AppTheme.panelHeaderBackground);
    expect(v(c.panelBorder), AppTheme.panelBorder.color);
    expect(v(c.pendingRow), Colors.amber.shade50);
    expect(v(c.pendingBadge), Colors.amber.shade200);
    expect(v(c.text), Colors.black);
    expect(v(c.strongText), Colors.black87);
  });

  test('the display widgets\' "on" colours: Bootstrap 5\'s text-bg pairs (provisional, WB6)', () {
    expect(v(c.onWarning), Colors.black, reason: 'text-bg-warning: dark text');
    expect(v(c.onSuccess), bs.white, reason: 'text-bg-success');
    expect(v(c.onError), bs.white, reason: 'text-bg-danger');
    expect(v(c.onSecondary), bs.white, reason: 'text-bg-secondary');
  });

  test('spacing, type and radius equal AppTheme and the theme before', () {
    expect(t.spacing.extraSmall, AppTheme.spacingXs);
    expect(t.spacing.small, AppTheme.spacingSm);
    expect(t.spacing.medium, AppTheme.spacingMd);
    expect(t.spacing.large, AppTheme.spacingLg);
    expect(t.type.table, AppTheme.tableHeaderStyle.fontSize);
    expect(t.type.body, AppTheme.panelHeaderTitle.fontSize);
    expect(t.radius.control, 0);
  });

  test('the binding maps the tokens to ThemeData', () {
    final theme = tokenThemeData(t, ScreenData.fallBack());
    expect(theme.extension<TokenTheme>()!.tokens, same(t));
    expect(theme.colorScheme, ThemeData().colorScheme, reason: 'the scheme is unchanged');
    expect(theme.buttonTheme, ThemeData().buttonTheme, reason: 'the legacy button theme is unchanged');
    expect(theme.disabledColor, ThemeData().disabledColor);
    expect(theme.elevatedButtonTheme.style!.backgroundColor!.resolve({}), bs.primary);
    expect(theme.inputDecorationTheme.contentPadding,
        const EdgeInsets.symmetric(horizontal: 12, vertical: 8));
    expect(theme.dataTableTheme.headingRowColor!.resolve({}), Colors.grey.shade100);
  });

  testWidgets('the helper reads the theme\'s tokens, the standard set without', (tester) async {
    late FieldColors plain;
    late FieldColors custom;
    await tester.pumpWidget(MaterialApp(
      home: Column(children: [
        Builder(builder: (ctx) {
          plain = FieldColors.of(ctx);
          return const SizedBox();
        }),
        Theme(
          data: ThemeData(extensions: const [
            TokenTheme(DesignTokens(colors: ColorTokens(secondary: 0xFF123456)))
          ]),
          child: Builder(builder: (ctx) {
            custom = FieldColors.of(ctx);
            return const SizedBox();
          }),
        ),
      ]),
    ));
    expect(plain.accent, bs.secondary);
    expect(custom.accent, const Color(0xFF123456));
  });
}
