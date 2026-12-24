import 'package:cyrodracs_frontend/models/editor_stack.dart';
import 'package:cyrodracs_frontend/models/form_values.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';
import '../support/form_harness.dart';

/// FB2 (`dataForms.md` DF1): a new record starts with the entity's own
/// defaults, sends only the fields the user changed (and the bound ones),
/// and a tap on the current star clears a rating.
void main() {
  Map<String, dynamic>? saving(String op, Map<String, dynamic> vars) => switch (op) {
        'Evaluate' => {
            'evaluateDataForm': {'elements': <dynamic>[]}
          },
        'SaveFormData' => {
            'saveDataFormData': {
              'success': true,
              'error': null,
              'data': {'entityId': 1}
            }
          },
        _ => null,
      };

  List<Map<String, dynamic>> fields() => [
        element('name', 'inputString'),
        element('active', 'checkbox'),
        element('stabilised', 'checkbox'),
        element('newsletter', 'toggle'),
        element('workload', 'slider'),
        element('rating', 'rating'),
      ];

  /// The entity's defaults as `dataFormDefaults` gives them: active true,
  /// workload 100, the rest without a default.
  const defaults = {
    'name': null,
    'active': true,
    'stabilised': null,
    'newsletter': false,
    'workload': 100,
    'rating': null,
  };

  Map<String, dynamic> sent(FakeLink link, String op) =>
      Map<String, dynamic>.from((link.calls.lastWhere((c) => c.operationName == op).variables['input']
          as Map)['values'] as Map);

  Finder checkbox(String label) => find.widgetWithText(CheckboxListTile, label);

  testWidgets('a new form shows the defaults; saved untouched it sends nothing of them',
      (tester) async {
    final link = await pumpForm(tester, fields(), handler: saving, initialValues: defaults);
    expect(tester.widget<CheckboxListTile>(checkbox('active')).value, isTrue);
    expect(tester.widget<CheckboxListTile>(checkbox('stabilised')).value, isFalse,
        reason: 'an empty checkbox is shown unticked');
    expect(tester.widget<Slider>(find.byType(Slider)).value, 100);
    expect(find.byIcon(Icons.star), findsNothing);

    await tester.enterText(find.byType(TextFormField), 'Untouched');
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    expect(sent(link, 'CheckDataForm'), {'name': 'Untouched'});
    expect(sent(link, 'SaveFormData'), {'name': 'Untouched'},
        reason: 'untouched checkbox, toggle, slider and rating keep the entity default');
  });

  testWidgets('a touched field is sent, also when it is set back', (tester) async {
    final link = await pumpForm(tester, fields(), handler: saving, initialValues: defaults);
    await tester.tap(checkbox('stabilised'));
    await tester.pumpAndSettle();
    await tester.tap(checkbox('stabilised')); // ticked and unticked again: an answer, "no"
    await tester.tap(find.byIcon(Icons.star_border).at(1));
    await tester.pump();
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    expect(sent(link, 'SaveFormData'), {'stabilised': false, 'rating': 2});
  });

  testWidgets('a stored record sends every writable field', (tester) async {
    final link = await pumpForm(tester, fields(),
        handler: saving, entityId: 7, initialValues: {...defaults, 'name': 'Stored'});
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    expect(sent(link, 'SaveFormData').keys.toSet(), defaults.keys.toSet());
  });

  testWidgets('a bound field is sent untouched', (tester) async {
    final link = await pumpForm(tester, [element('name', 'inputString'), element('owner', 'inputNumber')],
        handler: saving, contextBindings: {'owner': 3});
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    expect(sent(link, 'SaveFormData'), {'owner': 3});
  });

  testWidgets('the touched set outlives the form (rebuilt after a row form)', (tester) async {
    final touched = <String>{};
    await pumpForm(tester, fields(), handler: saving, initialValues: defaults, touched: touched);
    await tester.tap(checkbox('active'));
    await tester.pump();
    expect(touched, {'active'});
    final link = await pumpForm(tester, fields(),
        handler: saving, initialValues: {...defaults, 'active': false}, touched: touched);
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    expect(sent(link, 'SaveFormData'), {'active': false});
  });

  testWidgets('the defaults are the baseline: a new form is not dirty after loading',
      (tester) async {
    Map<String, dynamic>? baseline;
    Map<String, dynamic>? current;
    await pumpForm(tester, fields(),
        handler: saving,
        initialValues: defaults,
        onBaselineReady: (v) => baseline = v,
        onValuesChanged: (v) => current = v);
    expect(baseline, defaults);
    await tester.tap(checkbox('active'));
    await tester.pump();
    expect(formValuesEqual(baseline, current), isFalse);
    await tester.tap(checkbox('active'));
    await tester.pump();
    expect(formValuesEqual(baseline, current), isTrue, reason: 'back at the default: no changes');
  });

  testWidgets('the first evaluation of a new form sees the defaults, not false or 0',
      (tester) async {
    final link = await pumpForm(tester, fields(), handler: saving, initialValues: defaults);
    final first = link.calls.firstWhere((c) => c.operationName == 'Evaluate');
    final state = {
      for (final e in ((first.variables['input'] as Map)['formState'] as List? ?? const []))
        (e as Map)['key']: e['value']
    };
    expect(state['active'], 'true');
    expect(state['workload'], '100');
    expect(state.containsKey('stabilised'), isFalse, reason: 'empty: a rule sees no value');
    expect(state.containsKey('rating'), isFalse);
  });

  testWidgets('a tap on the current star clears the rating', (tester) async {
    final link = await pumpForm(tester, fields(),
        handler: saving, entityId: 7, initialValues: {...defaults, 'rating': 3});
    expect(find.byIcon(Icons.star), findsNWidgets(3));
    await tester.tap(find.byIcon(Icons.star).at(2));
    await tester.pump();
    expect(find.byIcon(Icons.star), findsNothing);
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    final values = sent(link, 'SaveFormData');
    expect(values.containsKey('rating'), isTrue);
    expect(values['rating'], isNull);
  });

  test('a pending row keeps every value for its table and sends only its sent keys', () {
    final child = PendingChild(
      dataFormCode: 'employmentForm',
      values: {'role': 'Dev', 'workload': 100, 'contact': null},
      sourceElementCode: 'employments',
      sentKeys: {'role', 'contact'},
    );
    expect(child.values['workload'], 100);
    expect(child.toJson()['values'], {'role': 'Dev', 'contact': null});
    final all = PendingChild(dataFormCode: 'f', values: {'a': 1}, sourceElementCode: 'g');
    expect(all.toJson()['values'], {'a': 1});
  });
}
