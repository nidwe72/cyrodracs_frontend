import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/form_harness.dart';

/// A select with too many candidates is searched by typing
/// (`filteredEntitySelect.md` F9): the evaluation says `searchable`, the
/// field asks `entitySelectCandidates` with the typed term and shows
/// "N more, type to narrow"; a small select keeps its dropdown.
void main() {
  final cameras = [for (var i = 1; i <= 60; i++) {'id': i, 'label': i <= 3 ? 'Nikon F$i' : 'Camera $i'}];

  Map<String, dynamic>? backend(String op, Map<String, dynamic> vars) {
    switch (op) {
      case 'Evaluate':
        return {
          'evaluateDataForm': {
            'elements': [
              {
                'key': 'camera',
                'value': {'visible': true, 'options': null, 'searchable': true, 'totalCount': 60, 'label': null}
              },
              {
                'key': 'mount',
                'value': {
                  'visible': true,
                  'options': [
                    {'id': 1, 'label': 'F-Mount'},
                    {'id': 2, 'label': 'EF'}
                  ],
                }
              },
            ]
          }
        };
      case 'EntitySelectCandidates':
        final input = vars['input'] as Map;
        final term = ((input['term'] as String?) ?? '').toLowerCase();
        final matches = cameras.where((c) => (c['label'] as String).toLowerCase().contains(term)).toList();
        return {
          'entitySelectCandidates': {'totalCount': matches.length, 'items': matches.take(50).toList()}
        };
      default:
        return null;
    }
  }

  final elements = [
    element('camera', 'entitySelect', binding: 'camera', provider: 'cameras', renderer: 'r'),
    element('mount', 'entitySelect', binding: 'mount', provider: 'mounts', renderer: 'r'),
  ];

  testWidgets('a searchable select lists the first matches and how many more there are', (tester) async {
    final link = await pumpForm(tester, elements, handler: backend);
    await tester.pumpAndSettle();

    // No dropdown for the long select; the small one keeps its dropdown
    expect(find.byType(DropdownButtonFormField<int>), findsOneWidget);
    expect(find.byTooltip('Clear'), findsNothing);
    expect(find.widgetWithText(TextField, 'camera'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextField, 'camera'));
    await tester.pumpAndSettle();
    expect(find.text('10 more, type to narrow'), findsOneWidget);
    expect(find.text('Nikon F1'), findsOneWidget, reason: 'the list starts with the first match');

    await tester.enterText(find.widgetWithText(TextField, 'camera'), 'nikon');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Nikon F2'), findsOneWidget);
    expect(find.textContaining('more, type to narrow'), findsNothing);
    final search = link.calls.lastWhere((c) => c.operationName == 'EntitySelectCandidates');
    expect((search.variables['input'] as Map)['term'], 'nikon');
    expect((search.variables['input'] as Map)['elementCode'], 'camera');
  });

  testWidgets('choosing a match sets the value and shows its text', (tester) async {
    Map<String, dynamic>? last;
    await pumpForm(tester, elements, handler: backend, onValuesChanged: (v) => last = v);
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(TextField, 'camera'));
    await tester.enterText(find.widgetWithText(TextField, 'camera'), 'F3');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nikon F3'));
    await tester.pumpAndSettle();

    expect(last?['camera'], 3);
    expect(find.text('Nikon F3'), findsOneWidget, reason: 'the field shows the chosen text');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Nikon F1'), findsNothing, reason: 'the list stays closed after the choice');
    final field = tester.widget<TextField>(find.widgetWithText(TextField, 'camera'));
    expect(field.focusNode?.hasFocus, isFalse, reason: 'the field gives up the focus');
  });
}
