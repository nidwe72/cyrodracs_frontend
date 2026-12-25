import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/form_harness.dart';

/// Every field type renders in a form without a backend
/// (testing.md T6, bug-fix plan B0 step 5).
void main() {
  const simpleTypes = [
    'inputString',
    'inputNumber',
    'inputEmail',
    'inputPassword',
    'textarea',
    'select',
    'multiSelect',
    'checkboxGroup',
    'radioGroup',
    'checkbox',
    'toggle',
    'datePicker',
    'timePicker',
    'dateTimePicker',
    'dateRangePicker',
    'slider',
    'rating',
    'datePickerYearMonth',
    'yearPicker',
  ];

  for (final type in simpleTypes) {
    testWidgets('renders $type', (tester) async {
      await pumpForm(tester, [
        element('f', type, options: const ['A', 'B']),
      ]);
      expect(tester.takeException(), isNull);
      expect(find.textContaining('f'), findsWidgets);
    });
  }

  testWidgets('renders entitySelect with options from the backend', (tester) async {
    await pumpForm(
      tester,
      [element('producer', 'entitySelect', provider: 'cameraProducers', renderer: 'cameraProducerName')],
      // the options come with the evaluation (no by-name list since WB2)
      handler: (op, vars) => switch (op) {
        'Evaluate' => {
            'evaluateDataForm': {
              'elements': [
                {
                  'key': 'producer',
                  'value': {
                    'visible': true,
                    'options': [
                      {'id': 3, 'label': 'Nikon'},
                    ],
                    'hasValue': false
                  }
                },
              ]
            }
          },
        _ => null,
      },
    );
    expect(tester.takeException(), isNull);
    expect(find.text('producer'), findsWidgets);
  });

  // filteredEntitySelect.md F8: a locked reference field is text, never a list
  Map<String, dynamic>? lockedProducer(String label, {bool missing = false}) => {
        'evaluateDataForm': {
          'elements': [
            {
              'key': 'producer',
              'value': {'visible': true, 'label': missing ? null : label, 'missing': missing, 'hasValue': false}
            }
          ]
        }
      };

  testWidgets('a locked entitySelect shows its record as text and loads no options', (tester) async {
    final link = await pumpForm(
      tester,
      [element('producer', 'entitySelect', provider: 'cameraProducers', renderer: 'cameraProducerName', editable: false)],
      initialValues: {'producer': 3},
      handler: (op, vars) => op == 'Evaluate' ? lockedProducer('Nikon') : null,
    );
    expect(find.text('Nikon'), findsOneWidget);
    expect(find.byIcon(Icons.lock), findsOneWidget);
    expect(link.calls.map((c) => c.operationName), isNot(contains('EntityOptions')),
        reason: 'no option list for a locked select');
    final evaluate = link.calls.firstWhere((c) => c.operationName == 'Evaluate');
    expect((evaluate.variables['input'] as Map)['lockedElements'], contains('producer'));
  });

  testWidgets('a locked entitySelect whose record is gone is marked', (tester) async {
    await pumpForm(
      tester,
      [element('producer', 'entitySelect', provider: 'cameraProducers', renderer: 'cameraProducerName', editable: false)],
      initialValues: {'producer': 99},
      handler: (op, vars) => op == 'Evaluate' ? lockedProducer('', missing: true) : null,
    );
    expect(find.text('(record 99 not found)'), findsOneWidget);
  });
}
