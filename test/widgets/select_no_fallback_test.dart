// No quiet fallback (widgetLibrary.md WG5.4, phase WB2): a plain entity
// select takes its options from the form's first evaluation. When that
// evaluation fails, the field shows "Options could not be loaded, try
// again" and no options; it never loads the unfiltered list by name.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';
import '../support/finders.dart';
import '../support/form_harness.dart';

void main() {
  const message = 'Options could not be loaded, try again';
  final elements = [
    element('mount', 'entitySelect', provider: 'mounts', renderer: 'mountName'),
    element('name', 'inputString'),
  ];

  List<String> ops(FakeLink link) => link.calls.map((c) => c.operationName).toList();

  testWidgets('a failed first evaluation: the message, no options, no other call', (tester) async {
    // no data for Evaluate: the call fails
    final link = await pumpForm(tester, elements, handler: (op, vars) => null);
    expect(find.descendant(of: byTestId('field.testForm.mount'), matching: find.text(message)), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<int>), findsNothing, reason: 'no options to pick');
    expect(ops(link), ['Evaluate']);
    expect(ops(link), isNot(contains('ProviderList')), reason: 'an app field never asks by name');
    expect(find.text('name'), findsWidgets, reason: 'the rest of the form stays usable');
  });

  testWidgets('an evaluation without options for the select: the same message', (tester) async {
    final link = await pumpForm(tester, elements);
    expect(find.text(message), findsOneWidget);
    expect(ops(link), ['Evaluate']);
  });

  testWidgets('with options from the evaluation: no message', (tester) async {
    await pumpForm(tester, elements,
        handler: (op, vars) => op == 'Evaluate'
            ? {
                'evaluateDataForm': {
                  'elements': [
                    {
                      'key': 'mount',
                      'value': {
                        'visible': true,
                        'options': [
                          {'id': 1, 'label': 'F-Mount'}
                        ],
                        'hasValue': false
                      }
                    },
                  ]
                }
              }
            : null);
    expect(find.text(message), findsNothing);
    expect(find.byType(DropdownButtonFormField<int>), findsOneWidget);
  });
}
