import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';
import '../support/finders.dart';
import '../support/form_harness.dart';

/// The year picker (FC3, element type YEAR_PICKER, `dataForms.md`): ▲▼
/// step one year and are checked 300 ms after the last click, the grid
/// shows the decade around the value and a picked year is checked at once,
/// typing is checked on leaving. No range of its own.
void main() {
  /// A backend whose check gives "Too late." for a year after 2100.
  FakeHandler backend() => (op, vars) {
        switch (op) {
          case 'Evaluate':
            return {'evaluateDataForm': {'elements': <dynamic>[]}};
          case 'CheckDataForm':
            final values = (vars['input'] as Map)['values'] as Map;
            final year = values['year'];
            return {
              'checkDataForm': [
                if (year is num && year > 2100) {'element': 'year', 'message': 'Too late.'}
              ]
            };
          default:
            return null;
        }
      };

  List<Map<String, dynamic>> fields() => [element('year', 'yearPicker'), element('name', 'inputString')];

  Finder part(String p) => byTestId('field.testForm.year.$p');
  Finder button(String p) =>
      find.descendant(of: part(p), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton || w is IconButton)).first;
  String text(WidgetTester tester) => tester
      .widget<EditableText>(find.descendant(of: find.widgetWithText(TextFormField, 'year'), matching: find.byType(EditableText)))
      .controller
      .text;
  String messageOf(WidgetTester tester) => tester
      .widget<Text>(find.descendant(of: byTestId('field.testForm.year.invalid'), matching: find.byType(Text)))
      .data!;
  List<Map> checks(FakeLink link) => [
        for (final c in link.calls.where((c) => c.operationName == 'CheckDataForm'))
          ((c.variables['input'] as Map)['values'] as Map)
      ];

  testWidgets('arrows step one year; one check 300 ms after the last click', (tester) async {
    final link = await pumpForm(tester, fields(), handler: backend(), initialValues: {'year': 2099}, entityId: 1);
    await tester.pumpAndSettle();
    final opening = checks(link).length; // a stored record is checked on opening
    await tester.tap(button('up'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(button('up'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(checks(link).length, opening, reason: 'no check on each click');
    expect(text(tester), '2101');
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pumpAndSettle();
    expect(checks(link).length, opening + 1);
    expect(checks(link).last['year'], 2101);
    expect(messageOf(tester), 'Too late.', reason: 'no range of its own: the rule gives the message');

    await tester.tap(button('down'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(text(tester), '2100');
    expect(messageOf(tester), '');
  });

  testWidgets('the grid shows the decade around the value; a picked year is checked at once', (tester) async {
    final link = await pumpForm(tester, fields(), handler: backend(), initialValues: {'year': 1972});
    await tester.tap(button('pick'));
    await tester.pumpAndSettle();
    expect(find.text('1970 – 1979'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.descendant(of: part('year.1972'), matching: find.byType(FilledButton))),
        isNotNull, reason: 'the value is marked');
    await tester.tap(button('prev'));
    await tester.pumpAndSettle();
    expect(find.text('1960 – 1969'), findsOneWidget);
    await tester.tap(button('next'));
    await tester.tap(button('next'));
    await tester.pumpAndSettle();
    expect(find.text('1980 – 1989'), findsOneWidget);
    await tester.tap(button('year.1985'));
    await tester.pump();
    expect(checks(link).length, 1, reason: 'checked at once');
    expect(checks(link).last['year'], 1985);
    await tester.pumpAndSettle();
    expect(part('years'), findsNothing, reason: 'a pick closes the grid');
    expect(text(tester), '1985');
  });

  testWidgets('an empty picker opens on this decade; Escape closes the grid', (tester) async {
    await pumpForm(tester, fields(), handler: backend());
    await tester.tap(find.widgetWithText(TextFormField, 'year'));
    await tester.tap(button('pick'));
    await tester.pumpAndSettle();
    final decade = DateTime.now().year - DateTime.now().year % 10;
    expect(find.text('$decade – ${decade + 9}'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(part('years'), findsNothing);
  });

  testWidgets('typing is checked on leaving; the arrows go on from the typed year', (tester) async {
    final link = await pumpForm(tester, fields(), handler: backend());
    final year = find.widgetWithText(TextFormField, 'year');
    await tester.tap(year);
    await tester.enterText(year, '2150');
    await tester.pumpAndSettle();
    expect(checks(link), isEmpty, reason: 'not while typing');
    await tester.tap(find.widgetWithText(TextFormField, 'name'));
    await tester.pumpAndSettle();
    expect(checks(link).length, 1);
    expect(messageOf(tester), 'Too late.');

    await tester.tap(year);
    await tester.enterText(year, '1999');
    await tester.tap(button('up'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(text(tester), '2000');
    expect(checks(link).last['year'], 2000);
  });
}
