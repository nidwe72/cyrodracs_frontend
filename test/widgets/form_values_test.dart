import 'package:cyrodracs_frontend/models/data_form.dart';
import 'package:cyrodracs_frontend/models/editor_stack.dart';
import 'package:cyrodracs_frontend/models/form_values.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/finders.dart';
import '../support/form_harness.dart';

/// Bug-fix plan B2: form fields keep and report their values.
void main() {
  Map<String, dynamic>? last;
  void track(Map<String, dynamic> v) => last = v;
  setUp(() => last = null);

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

  group('stored values are shown', () {
    testWidgets('number, textarea, email, password', (tester) async {
      await pumpForm(tester, [
        element('n', 'inputNumber'),
        element('t', 'textarea'),
        element('m', 'inputEmail'),
        element('p', 'inputPassword'),
      ], initialValues: {'n': 12.0, 't': 'long text', 'm': 'a@b.c', 'p': 'secret'});
      expect(find.text('12'), findsOneWidget);
      expect(find.text('long text'), findsOneWidget);
      expect(find.text('a@b.c'), findsOneWidget);
      expect(find.text('secret'), findsOneWidget);
    });

    testWidgets('a decimal sent as text keeps its scale (FB7)', (tester) async {
      await pumpForm(tester, [element('n', 'inputNumber')], initialValues: {'n': '12.50'});
      expect(find.text('12.50'), findsOneWidget);
    });

    testWidgets('select shows a value that is not an option as disabled extra entry',
        (tester) async {
      await pumpForm(tester, [element('s', 'select', options: const ['A', 'B'])],
          initialValues: {'s': 'OLD'});
      expect(find.text('OLD (not in the list)'), findsOneWidget);
    });

    testWidgets('select, radio, checkbox, toggle, rating, slider', (tester) async {
      await pumpForm(tester, [
        element('s', 'select', options: const ['A', 'B']),
        element('r', 'radioGroup', options: const ['X', 'Y']),
        element('c', 'checkbox'),
        element('g', 'toggle'),
        element('k', 'rating'),
        element('l', 'slider'),
      ], initialValues: {'s': 'B', 'r': 'Y', 'c': true, 'g': true, 'k': 3, 'l': 40});
      expect(find.text('B'), findsOneWidget);
      final radios = tester.widgetList<RadioGroup<String>>(find.byType(RadioGroup<String>));
      expect(radios.single.groupValue, 'Y');
      expect(tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value, isTrue);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
      expect(find.byIcon(Icons.star), findsNWidgets(3));
      expect(tester.widget<Slider>(find.byType(Slider)).value, 40);
    });

    testWidgets('multi-select and checkbox group', (tester) async {
      await pumpForm(tester, [
        element('m', 'multiSelect', options: const ['A', 'B']),
        element('g', 'checkboxGroup', options: const ['A', 'B']),
      ], initialValues: {'m': ['B'], 'g': ['A']});
      expect(find.widgetWithText(Chip, 'B'), findsOneWidget);
      final boxes = tester.widgetList<CheckboxListTile>(find.byType(CheckboxListTile)).toList();
      expect(boxes.map((b) => b.value), [true, false]);
    });

    testWidgets('time and date-time in ISO form', (tester) async {
      await pumpForm(tester, [
        element('t', 'timePicker'),
        element('d', 'dateTimePicker'),
        element('a', 'datePicker'),
      ], initialValues: {'t': '10:30:00', 'd': '2026-12-12T08:05:00', 'a': '2026-12-12'});
      expect(find.text('10:30'), findsOneWidget);
      expect(find.text('2026-12-12 08:05'), findsOneWidget);
      expect(find.text('2026-12-12'), findsOneWidget);
    });
  });

  group('changes are reported', () {
    testWidgets('number is a number, empty text is null', (tester) async {
      await pumpForm(tester, [element('n', 'inputNumber'), element('s', 'inputString')],
          initialValues: {'s': 'x'}, onValuesChanged: track);
      await tester.enterText(find.byType(TextFormField).first, '12');
      expect(last!['n'], 12);
      await tester.enterText(find.byType(TextFormField).last, '');
      expect(last!['s'], isNull);
    });

    testWidgets('checkbox and toggle', (tester) async {
      await pumpForm(tester, [element('c', 'checkbox'), element('g', 'toggle')],
          onValuesChanged: track);
      await tester.tap(find.byType(CheckboxListTile));
      await tester.tap(find.byType(Switch));
      await tester.pump();
      expect(last!['c'], isTrue);
      expect(last!['g'], isTrue);
    });

    testWidgets('a change triggers the evaluation of dependent elements', (tester) async {
      final link = await pumpForm(tester, [
        element('t', 'textarea'),
        element('d', 'inputString', reloadOnChangeOf: const ['t']),
      ]);
      await tester.enterText(find.byType(TextFormField).first, 'abc');
      await tester.pumpAndSettle();
      expect(link.calls.where((c) => c.operationName == 'Evaluate' &&
          (c.variables['input'] as Map)['changedElement'] == 't'), isNotEmpty);
    });
  });

  group('a value changed from outside is shown (BUG-datetext A)', () {
    testWidgets('reloadOnChangeOf empties the date and time fields on screen too', (tester) async {
      await pumpForm(tester, [
        element('year', 'yearPicker'),
        element('a', 'datePicker', reloadOnChangeOf: const ['year']),
        element('t', 'timePicker', reloadOnChangeOf: const ['year']),
        element('d', 'dateTimePicker', reloadOnChangeOf: const ['year']),
        element('r', 'dateRangePicker', reloadOnChangeOf: const ['year']),
        element('m', 'datePickerYearMonth', reloadOnChangeOf: const ['year']),
        element('y', 'yearPicker', reloadOnChangeOf: const ['year']),
      ], initialValues: {
        'year': 2026,
        'a': '2026-03-14',
        't': '10:00',
        'd': '2026-03-14T10:00',
        'r': '2026-03-14/2026-03-20',
        'm': '2026-03',
        'y': 2020,
      }, onValuesChanged: track);
      for (final text in ['2026-03-14', '10:00', '2026-03-14 10:00', '2026-03-14 – 2026-03-20', '2026-03', '2020']) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      await tester.enterText(find.byType(TextFormField).first, '2027');
      await tester.pumpAndSettle();
      expect(last, containsPair('a', null));
      for (final text in ['2026-03-14', '10:00', '2026-03-14 10:00', '2026-03-14 – 2026-03-20', '2026-03', '2020']) {
        expect(find.text(text), findsNothing, reason: '$text emptied on screen');
      }
      expect(find.text('2027'), findsOneWidget, reason: 'the typed year stays');
    });

    testWidgets('reloadOnChangeOf empties the text and number fields on screen too', (tester) async {
      await pumpForm(tester, [
        element('year', 'yearPicker'),
        element('s', 'inputString', reloadOnChangeOf: const ['year']),
        element('e', 'inputEmail', reloadOnChangeOf: const ['year']),
        element('l', 'textarea', reloadOnChangeOf: const ['year']),
        element('p', 'inputPassword', reloadOnChangeOf: const ['year']),
        element('n', 'inputNumber', reloadOnChangeOf: const ['year']),
      ], initialValues: {
        'year': 2026,
        's': 'hello',
        'e': 'a@b.at',
        'l': 'long text',
        'p': 'secret',
        'n': 42,
      }, onValuesChanged: track);
      for (final text in ['hello', 'a@b.at', 'long text', 'secret', '42']) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      await tester.enterText(find.byType(TextFormField).first, '2027');
      await tester.pumpAndSettle();
      expect(last, containsPair('s', null));
      expect(last, containsPair('n', null));
      for (final text in ['hello', 'a@b.at', 'long text', 'secret', '42']) {
        expect(find.text(text), findsNothing, reason: '$text emptied on screen');
      }
      expect(find.text('2027'), findsOneWidget, reason: 'the typed year stays');
    });

    testWidgets('a number being typed stays while its value does not change', (tester) async {
      await pumpForm(tester, [element('n', 'inputNumber'), element('s', 'inputString')],
          initialValues: {'n': 4}, onValuesChanged: track);
      final number = find.byType(TextFormField).first;
      await tester.enterText(number, '4.');
      await tester.pumpAndSettle();
      expect(find.text('4.'), findsOneWidget);
      await tester.enterText(number, '-');
      await tester.pumpAndSettle();
      expect(find.text('-'), findsOneWidget);
      // another field's change redraws the form: the typing stays
      await tester.enterText(find.byType(TextFormField).last, 'x');
      await tester.pumpAndSettle();
      expect(find.text('-'), findsOneWidget);
      expect(last, containsPair('n', 4));
    });
  });

  group('mandatory', () {
    testWidgets('marked, and an empty field blocks saving', (tester) async {
      final link = await pumpForm(tester, [element('name', 'inputString', mandatory: true)],
          handler: saving);
      expect(find.text('name *'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), '   ');
      await tester.tap(find.text('Submit'));
      await tester.pumpAndSettle();
      expect(find.text('name is mandatory'), findsOneWidget);
      expect(link.calls.where((c) => c.operationName == 'SaveFormData'), isEmpty);
    });
  });

  group('dotted bindings', () {
    Map<String, dynamic>? backend(String op, Map<String, dynamic> vars) {
      if (op == 'Evaluate') {
        final changed = (vars['input'] as Map)['changedElement'];
        return {
          'evaluateDataForm': {
            'elements': [
              {
                'key': 'founded',
                'value': {
                  'visible': true,
                  'options': null,
                  'value': changed == null ? 1917 : 1932,
                  'hasValue': true
                }
              },
              {
                'key': 'producer',
                'value': {
                  'visible': true,
                  'options': [
                    {'id': 3, 'label': 'Nikon'},
                    {'id': 4, 'label': 'Canon'}
                  ],
                  'value': null,
                  'hasValue': false
                }
              },
            ]
          }
        };
      }
      return saving(op, vars);
    }

    final elements = [
      element('producer', 'entitySelect', provider: 'p', renderer: 'r'),
      element('founded', 'inputString', binding: 'producer.foundationYear', reloadOnChangeOf: const ['producer']),
    ];

    testWidgets('read-only with a lock, value from the evaluation, never sent', (tester) async {
      final link = await pumpForm(tester, elements,
          handler: backend, entityId: 1, initialValues: {'producer': 3, 'founded': 1917});
      expect(byTestId('field.testForm.founded.locked'), findsOneWidget);
      expect(find.text('1917'), findsOneWidget);

      await tester.tap(find.text('Submit'));
      await tester.pumpAndSettle();
      final save = link.calls.singleWhere((c) => c.operationName == 'SaveFormData');
      final values = (save.variables['input'] as Map)['values'] as Map;
      expect(values.containsKey('founded'), isFalse);
      expect(values['producer'], 3);
    });

    testWidgets('follows a change of the related select', (tester) async {
      await pumpForm(tester, elements, handler: backend, entityId: 1,
          initialValues: {'producer': 3, 'founded': 1917});
      await tester.tap(find.text('Nikon'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Canon').last);
      await tester.pumpAndSettle();
      expect(find.text('1932'), findsOneWidget);
    });
  });

  /// LB2: the lens form's chain. A radio changes; a read-only relay that
  /// reloads on it (company) and a number that reloads on the relay and is
  /// hidden by the answer (to).
  /// LB2 (`expressions.md` E3.5): the lens form's chain. A radio changes; a
  /// read-only relay that reloads on it (company) and a number that
  /// reloads on the relay and is hidden by the answer (to).
  group('read-only relay in a chain', () {
    String companyFor(Object? kind) => kind == 'PRIME' ? 'Old' : 'Sony';

    Map<String, dynamic>? backend(String op, Map<String, dynamic> vars) {
      if (op == 'Evaluate') {
        final kind = _stateValue(vars, 'kind');
        return {
          'evaluateDataForm': {
            'elements': [
              {
                'key': 'company',
                'value': {'visible': true, 'options': null, 'value': companyFor(kind), 'hasValue': true}
              },
              {
                'key': 'to',
                'value': {'visible': kind != 'PRIME', 'options': null, 'value': null, 'hasValue': false}
              },
            ]
          }
        };
      }
      return saving(op, vars);
    }

    final elements = [
      element('company', 'inputString', binding: 'version.company.name', reloadOnChangeOf: const ['version', 'kind']),
      element('kind', 'radioGroup', options: const ['PRIME', 'ZOOM']),
      element('to', 'inputNumber', reloadOnChangeOf: const ['company']),
    ];

    testWidgets('keeps showing the relay while the evaluation runs, then its answer', (tester) async {
      final link = await pumpForm(tester, elements, handler: backend, entityId: 1,
          initialValues: {'company': 'Sony', 'kind': 'ZOOM', 'to': 70});
      link.delay = (op, vars) => op == 'Evaluate' ? const Duration(milliseconds: 300) : null;
      expect(find.text('Sony'), findsOneWidget);
      await tester.tap(find.text('PRIME'));
      await tester.pump();
      expect(find.text('Sony'), findsOneWidget, reason: 'not emptied while the answer is on its way');
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
      expect(find.text('Old'), findsOneWidget);
      expect(find.text('70'), findsNothing, reason: 'the answer hides "to"');
    });

    testWidgets('an older answer does not overwrite a newer one', (tester) async {
      final link = await pumpForm(tester, elements, handler: backend, entityId: 1,
          initialValues: {'company': 'Sony', 'kind': 'ZOOM', 'to': 70});
      // The answer for PRIME (sent first) arrives after the one for ZOOM
      link.delay = (op, vars) => op == 'Evaluate' && _stateValue(vars, 'kind') == 'PRIME'
          ? const Duration(milliseconds: 500)
          : const Duration(milliseconds: 50);
      await tester.tap(find.text('PRIME'));
      await tester.pump();
      await tester.tap(find.text('ZOOM'));
      await tester.pump();
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(find.text('Sony'), findsOneWidget);
      expect(find.text('Old'), findsNothing);
      expect(find.text('70'), findsOneWidget, reason: '"to" stays visible: the PRIME answer came too late');
    });
  });

  testWidgets('entity select waits for the filtered options of the evaluation', (tester) async {
    final link = await pumpForm(
      tester,
      [element('producer', 'entitySelect', provider: 'p', renderer: 'r')],
      handler: (op, vars) => op == 'Evaluate'
          ? {
              'evaluateDataForm': {
                'elements': [
                  {
                    'key': 'producer',
                    'value': {
                      'visible': true,
                      'options': [
                        {'id': 3, 'label': 'Nikon'}
                      ],
                      'value': null,
                      'hasValue': false
                    }
                  }
                ]
              }
            }
          : null,
    );
    expect(link.calls.where((c) => c.operationName == 'EntityOptions'), isEmpty);
  });

  testWidgets('unknown element type shows a placeholder', (tester) async {
    await pumpForm(tester, [element('x', 'FANCY_WIDGET')]);
    expect(find.textContaining("Unknown element type 'FANCY_WIDGET'"), findsOneWidget);
  });

  group('unsaved changes', () {
    test('equal values: empty text is null, 12.0 is 12, lists compare by content', () {
      expect(formValuesEqual({'a': '', 'b': 12.0, 'c': ['x']}, {'a': null, 'b': 12, 'c': ['x']}), isTrue);
      expect(formValuesEqual({'a': 'x'}, {'a': 'y'}), isFalse);
      expect(formValuesEqual({'a': <String>[]}, {}), isTrue);
      // a decimal comes as text with its scale (FB7, dataForms.md DF2); typed, it is a number
      expect(formValueEqual('12.50', 12.5), isTrue);
      expect(formValueEqual(12.5, '12.50'), isTrue);
      expect(formValueEqual('9.00', 9), isTrue);
      expect(formValueEqual('12.50', 12.51), isFalse);
      expect(formValueEqual('abc', 1), isFalse);
    });

    test('a new frame with only defaults has no unsaved changes', () {
      final frame = EditorFrame(dataFormCode: 'f', form: DataForm.fromJson({'code': 'f', 'elements': []}));
      frame.baseline = {'c': false, 'n': null};
      frame.formState = {'c': false, 'n': ''};
      expect(frame.hasUnsavedChanges, isFalse);
      frame.formState = {'c': true, 'n': ''};
      expect(frame.hasUnsavedChanges, isTrue);
    });
  });

  group('editability', () {
    testWidgets('a field that is not editable is locked and never sent', (tester) async {
      final link = await pumpForm(tester,
          [element('name', 'inputString'), element('serial', 'inputString', editable: false)],
          handler: saving, entityId: 4, initialValues: {'name': 'A', 'serial': 'S1'});
      expect(byTestId('field.testForm.serial.locked'), findsOneWidget);
      await tester.tap(find.text('Submit'));
      await tester.pumpAndSettle();
      final save = link.calls.singleWhere((c) => c.operationName == 'SaveFormData');
      final values = (save.variables['input'] as Map)['values'] as Map;
      expect(values.containsKey('serial'), isFalse);
      expect(values['name'], 'A');
    });

    Map<String, dynamic>? ruleSays(bool editable) => {
          'evaluateDataForm': {
            'elements': [
              {
                'key': 'serial',
                'value': {'visible': true, 'editable': editable, 'options': null, 'value': null, 'hasValue': false}
              }
            ]
          }
        };

    final ruled = [element('serial', 'inputString', editable: false, editabilityRule: 'r')];

    testWidgets('an editability rule saying no locks the field', (tester) async {
      await pumpForm(tester, ruled,
          handler: (op, vars) => op == 'Evaluate' ? ruleSays(false) : null,
          initialValues: {'serial': 'S1'});
      expect(byTestId('field.testForm.serial.locked'), findsOneWidget);
    });

    testWidgets('an editability rule saying yes opens the field', (tester) async {
      await pumpForm(tester, ruled,
          handler: (op, vars) => op == 'Evaluate' ? ruleSays(true) : null,
          initialValues: {'serial': 'S1'});
      expect(byTestId('field.testForm.serial.locked'), findsNothing);
    });
  });

  testWidgets('a broken binding is shown as such and never sent', (tester) async {
    final link = await pumpForm(tester, [
      element('name', 'inputString'),
      element('serial', 'inputString', bindingProblem: "Camera has no attribute 'serial'"),
    ], handler: saving, initialValues: {'name': 'A', 'serial': 'x'});
    expect(byTestId('field.testForm.serial.brokenBinding'), findsOneWidget);
    expect(find.textContaining("has no attribute 'serial'"), findsOneWidget);
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    final save = link.calls.singleWhere((c) => c.operationName == 'SaveFormData');
    expect(((save.variables['input'] as Map)['values'] as Map).containsKey('serial'), isFalse);
  });
}

/// The value of [key] in an Evaluate request's form state.
Object? _stateValue(Map<String, dynamic> vars, String key) => ((vars['input'] as Map)['formState'] as List)
    .cast<Map>()
    .firstWhere((s) => s['key'] == key, orElse: () => const {})['value'];
