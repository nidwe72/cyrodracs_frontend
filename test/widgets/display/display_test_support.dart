import 'package:cyrodracs_frontend/core/display.dart';
import 'package:cyrodracs_frontend/core/text.dart' as core;
import 'package:cyrodracs_frontend/core/tokens.dart';
import 'package:cyrodracs_frontend/widgets/display/display_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/finders.dart';
import '../fields/field_test_support.dart';

/// Shared by the display widget tests (widgetLibrary.md WG8.1, WG10.2).

const tokens = DesignTokens.standard;

/// The token fill of each tone (FieldColors.toneFill).
Color fillOf(DisplayTone t) => Color(switch (t) {
      DisplayTone.neutral => tokens.colors.secondary,
      DisplayTone.primary => tokens.colors.primary,
      DisplayTone.success => tokens.colors.success,
      DisplayTone.warning => tokens.colors.warning,
      DisplayTone.error => tokens.colors.error,
    });

/// The token "on" colour of each tone (FieldColors.onTone).
Color onOf(DisplayTone t) => Color(switch (t) {
      DisplayTone.neutral => tokens.colors.onSecondary,
      DisplayTone.primary => tokens.colors.onPrimary,
      DisplayTone.success => tokens.colors.onSuccess,
      DisplayTone.warning => tokens.colors.onWarning,
      DisplayTone.error => tokens.colors.onError,
    });

/// The colour of a [Text] with [words].
Color? textColor(WidgetTester tester, String words) => tester.widget<Text>(find.text(words)).style?.color;

/// The colour of the first decorated box below [finder] with a colour.
Color? boxColor(WidgetTester tester, Finder finder) {
  for (final c in tester.widgetList<Container>(find.descendant(of: finder, matching: find.byType(Container)))) {
    final d = c.decoration;
    if (d is BoxDecoration && d.color != null) return d.color;
  }
  return null;
}

/// Checks the shared states of [widget]: nothing to edit, the model's
/// message shown under it and gone again.
Future<void> checkStates(WidgetTester tester, DisplayWidget widget) async {
  await pumpField(tester, widget);
  expect(find.byType(EditableText), findsOneWidget, reason: 'only the field before it: nothing to edit');
  widget.model.message = const core.Text.literal('Check this.');
  await tester.pump();
  expect(find.text('Check this.'), findsOneWidget, reason: 'the model\'s message under the widget');
  widget.model.message = null;
  await tester.pump();
  expect(find.text('Check this.'), findsNothing);
}

/// A finder of part [part] of base `field.f.e`.
Finder partOf(String part) => byTestId('field.f.e.$part');

/// Pumps a loading [widget] (its progress bar never settles).
Future<void> pumpLoading(WidgetTester tester, Widget widget) async {
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: widget))));
  await tester.pump();
}
