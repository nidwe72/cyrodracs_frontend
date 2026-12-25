import 'package:cyrodracs_frontend/core/text.dart' as core;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Shared by the field widget tests (widgetLibrary.md WG10.2: value in,
/// value out, focus, read-only, message).

/// A label as the widgets take it.
core.Text label(String words) => core.Text.literal(words);

/// The field that stands before the field under test (the focus test
/// moves from it with Tab).
const beforeKey = Key('before');

/// Pumps [field] in a form, after a plain text field.
Future<void> pumpField(WidgetTester tester, Widget field) async {
  tester.view.physicalSize = const Size(1200, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Form(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            const TextField(key: beforeKey),
            field,
          ]),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

/// Whether the focus is inside [finder].
bool focusInside(WidgetTester tester, Finder finder) {
  final focused = FocusManager.instance.primaryFocus?.context;
  if (focused == null) return false;
  final root = tester.element(finder);
  var inside = false;
  if (identical(focused, root)) return true;
  (focused as Element).visitAncestorElements((a) {
    if (identical(a, root)) {
      inside = true;
      return false;
    }
    return true;
  });
  return inside;
}

/// Moves the focus from the field before the one under test with Tab.
Future<void> tabInto(WidgetTester tester) async {
  await tester.tap(find.byKey(beforeKey));
  await tester.pump();
  await tester.sendKeyEvent(LogicalKeyboardKey.tab);
  await tester.pump();
}

/// The text of the (first) editable text below [finder].
String fieldText(WidgetTester tester, Finder finder) => tester
    .widget<EditableText>(find.descendant(of: finder, matching: find.byType(EditableText)).first)
    .controller
    .text;

/// Whether the (first) text field below [finder] is enabled.
bool fieldEnabled(WidgetTester tester, Finder finder) =>
    tester.widget<TextField>(find.descendant(of: finder, matching: find.byType(TextField)).first).enabled ??
    true;
