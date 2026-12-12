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
      handler: (op, vars) => switch (op) {
        'Evaluate' => {
            'evaluateDataForm': {'elements': <dynamic>[]}
          },
        _ => {
            'entitySelectOptions': [
              {'id': '3', 'label': 'Nikon'},
            ]
          },
      },
    );
    expect(tester.takeException(), isNull);
    expect(find.text('producer'), findsWidgets);
  });
}
