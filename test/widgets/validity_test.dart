import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';
import '../support/finders.dart';
import '../support/form_harness.dart';

/// The form's part of validity rules (FC1, `validity.md` VR7): when a
/// field is checked, where its message stands, and Save.
void main() {
  /// A backend whose check gives "Too small." for year < 1700 and whose
  /// save succeeds; [messages] overrides the check answer when set.
  FakeHandler backend({Map<String, String>? messages}) => (op, vars) {
        switch (op) {
          case 'Evaluate':
            return {'evaluateDataForm': {'elements': <dynamic>[]}};
          case 'CheckDataForm':
            final values = (vars['input'] as Map)['values'] as Map;
            final year = values['year'];
            final out = messages ??
                {if (year is num && year < 1700) 'year': 'Too small.'};
            return {
              'checkDataForm': [
                for (final m in out.entries) {'element': m.key, 'message': m.value}
              ]
            };
          case 'SaveFormData':
            return {
              'saveDataFormData': {'success': true, 'error': null, 'data': {'entityId': 1}}
            };
          default:
            return null;
        }
      };

  List<Map<String, dynamic>> fields() => [
        element('year', 'inputNumber'),
        element('name', 'inputString'),
        element('kind', 'select', options: const ['A', 'B']),
      ];

  Finder input(String label) => find.widgetWithText(TextFormField, label);
  String messageOf(WidgetTester tester, String element) =>
      (tester.widget<Text>(find.descendant(of: byTestId('field.testForm.$element.invalid'),
              matching: find.byType(Text))))
          .data!;
  int checks(FakeLink link) => link.calls.where((c) => c.operationName == 'CheckDataForm').length;

  testWidgets('a new record is not checked on opening; leaving a changed field checks it',
      (tester) async {
    final link = await pumpForm(tester, fields(), handler: backend());
    expect(checks(link), 0);
    expect(messageOf(tester, 'year'), '', reason: 'the message place is there, empty');

    await tester.tap(input('year'));
    await tester.enterText(input('year'), '1600');
    await tester.pumpAndSettle();
    expect(checks(link), 0, reason: 'not while typing');

    await tester.tap(input('name')); // leave the year field
    await tester.pumpAndSettle();
    expect(checks(link), 1);
    expect(messageOf(tester, 'year'), 'Too small.');

    // Leaving a field without a change sends nothing
    await tester.tap(input('year'));
    await tester.pumpAndSettle();
    await tester.tap(input('name'));
    await tester.pumpAndSettle();
    expect(checks(link), 1);
  });

  testWidgets('focus and cursor survive a message appearing', (tester) async {
    await pumpForm(tester, fields(), handler: backend());
    await tester.tap(input('year'));
    await tester.enterText(input('year'), '1600');
    await tester.tap(input('name'));
    await tester.enterText(input('name'), 'abc');
    await tester.pumpAndSettle();
    expect(messageOf(tester, 'year'), 'Too small.');
    final name = tester.widget<EditableText>(
        find.descendant(of: input('name'), matching: find.byType(EditableText)));
    expect(name.focusNode.hasFocus, isTrue, reason: 'the name field keeps the focus');
    expect(name.controller.text, 'abc');
  });

  testWidgets('typing hides the field\'s own message until the field is left', (tester) async {
    await pumpForm(tester, fields(), handler: backend());
    await tester.tap(input('year'));
    await tester.enterText(input('year'), '1600');
    await tester.tap(input('name'));
    await tester.pumpAndSettle();
    expect(messageOf(tester, 'year'), 'Too small.');

    await tester.tap(input('year'));
    await tester.enterText(input('year'), '16000');
    await tester.pump();
    expect(messageOf(tester, 'year'), '');
    await tester.tap(input('name'));
    await tester.pumpAndSettle();
    expect(messageOf(tester, 'year'), '', reason: '16000 passes this fake rule');
  });

  testWidgets('a picked value is checked at once; only touched fields show messages',
      (tester) async {
    final link = await pumpForm(tester, fields(),
        handler: backend(messages: {'kind': 'Pick B.', 'name': 'Name missing.'}));
    await tester.tap(find.text('(none)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A').last);
    await tester.pumpAndSettle();
    expect(checks(link), 1);
    expect(messageOf(tester, 'kind'), 'Pick B.');
    expect(messageOf(tester, 'name'), '', reason: 'name was not touched');
  });

  testWidgets('Save checks first; a message blocks it and all messages show', (tester) async {
    final link = await pumpForm(tester, fields(),
        handler: backend(messages: {'name': 'Name missing.'}));
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    expect(checks(link), 1);
    expect(messageOf(tester, 'name'), 'Name missing.');
    expect(link.calls.where((c) => c.operationName == 'SaveFormData'), isEmpty);
  });

  testWidgets('Save goes ahead when the check passes or the check call fails', (tester) async {
    final link = await pumpForm(tester, fields(), handler: backend());
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    expect(link.calls.map((c) => c.operationName).where((o) => o != 'Evaluate'),
        ['CheckDataForm', 'SaveFormData']);

    final failing = await pumpForm(tester, fields(), handler: emptyBackend);
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    expect(failing.calls.where((c) => c.operationName == 'SaveFormData'), hasLength(1));
  });

  testWidgets('a stored record is checked once on opening and shows its messages', (tester) async {
    final link = await pumpForm(tester, fields(), entityId: 5, initialValues: {'year': 1500},
        handler: backend());
    expect(checks(link), 1);
    final input = link.calls.firstWhere((c) => c.operationName == 'CheckDataForm').variables['input'] as Map;
    expect(input['entityId'], 5);
    expect(messageOf(tester, 'year'), 'Too small.');
  });

  testWidgets('a row of an unsaved parent is checked on Submit without the parent', (tester) async {
    Map<String, dynamic>? kept;
    final link = await pumpForm(tester, fields(),
        handler: backend(),
        parentLink: {'dataFormCode': 'parentForm', 'elementCode': 'rows', 'entityId': null},
        onBeforeSave: (values, display) async {
          kept = values;
          return false;
        });
    await tester.tap(input('year'));
    await tester.enterText(input('year'), '1500');
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    final input0 = link.calls.firstWhere((c) => c.operationName == 'CheckDataForm').variables['input'] as Map;
    expect(input0.containsKey('parent'), isFalse);
    expect(kept, isNull, reason: 'the message blocks the Submit');
    expect(messageOf(tester, 'year'), 'Too small.');

    await tester.tap(input('year'));
    await tester.enterText(input('year'), '1800');
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    expect(kept?['year'], 1800);
  });

  testWidgets('a message of a table stands under the table', (tester) async {
    await pumpForm(tester, [
      {
        ...element('rows', 'GRID'),
        'tableColumns': <dynamic>[],
        'dataFormRef': 'rowForm',
      },
    ], handler: backend(messages: {'rows': "Row 1: field 'year': Too small."}));
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    expect(messageOf(tester, 'rows'), "Row 1: field 'year': Too small.");
  });
}
