// The GraphQL calls of app forms, byte for byte (widgetLibrary.md WG7
// "GraphQL operation names and variables the test kit waits on", WG5.1;
// phase WB4b1). The fixture test/fixtures/form_calls.json was recorded on
// the code before the renderer read descriptions (commit 98517b8, with
// RECORD_FORM_CALLS=1); the same sessions must send the same operations,
// documents and variables, in the same order. Re-recorded in phase 3-6:
// the Evaluate document asks for `filled` too (renderables.md RN10), the
// only change. Phase 3-11: the AppConfig document asks for a view's
// `addFormRef` too (the form "+ Add" opens, a wizard), changed in the
// fixture by hand. Phase 1b-9: a renderer's `template` is no longer asked
// (the templates are gone, V0082), removed from the fixture by hand. Phase
// D2b: the evaluation asks `writtenBy` (DS4.20), added to the fixture by hand.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/fake_graphql.dart';
import '../support/finders.dart';
import '../support/form_harness.dart';

const _fixture = 'test/fixtures/form_calls.json';

/// The calls as text: name, variables (JSON, keys in the order sent) and
/// the document's source text.
List<Map<String, Object?>> _wire(FakeLink link) => [
      for (final c in link.calls)
        {'op': c.operationName, 'variables': jsonEncode(c.variables), 'document': c.document},
    ];

final Map<String, Object?> _recorded = {};

void _compare(String session, FakeLink link) {
  final now = _wire(link);
  if (Platform.environment['RECORD_FORM_CALLS'] == '1') {
    _recorded[session] = now;
    return;
  }
  final expected = (jsonDecode(File(_fixture).readAsStringSync()) as Map)[session] as List;
  expect(now.map((c) => c['op']), expected.map((c) => (c as Map)['op']), reason: '$session: operations');
  for (var i = 0; i < expected.length; i++) {
    expect(now[i], expected[i], reason: '$session: call $i (${now[i]['op']})');
  }
}

void main() {
  tearDownAll(() {
    if (Platform.environment['RECORD_FORM_CALLS'] == '1') {
      File(_fixture).writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(_recorded)}\n');
    }
  });

  testWidgets('app screen: open a record, change a select, a row: edit, save, back; new record; delete a row',
      (tester) async {
    final backend = AppBackend();
    backend.gridRows['eventForm.registrations'] = [
      {'id': 7, 'comment': 'early', 'paid': true},
      {'id': 8, 'comment': 'late', 'paid': false},
    ];
    backend.records['registrationForm'] = {
      7: {'event': 1, 'comment': 'early', 'paid': true},
    };
    backend.check = (input) => input['values']?['description'] == 'bad' ? {'description': 'no'} : const {};
    final link = await pumpApp(tester, backend);
    await openMenu(tester, 'events');
    await tapId(tester, 'grid.events.row.1.edit');
    await choose(tester, 'eventForm', 'series', 'Winter ball');
    await typeInto(tester, 'eventForm', 'description', 'bad');
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    await tapId(tester, 'grid.eventForm.registrations.row.7.edit');
    await typeInto(tester, 'registrationForm', 'comment', 'later');
    await tapId(tester, 'form.registrationForm.save');
    // Delete a stored row of the table
    await tester.tap(find.descendant(
        of: byTestId('grid.eventForm.registrations.row.8.delete'), matching: find.byTooltip('Delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: byTestId('dialog.confirm'), matching: find.text('Delete')));
    await tester.pumpAndSettle();
    await typeInto(tester, 'eventForm', 'description', 'Winter');
    await tapId(tester, 'form.eventForm.save');
    // A new record with a pending row, saved with it
    await tapId(tester, 'grid.events.add');
    await choose(tester, 'eventForm', 'series', 'Summer party');
    await tapId(tester, 'grid.eventForm.registrations.add');
    await typeInto(tester, 'registrationForm', 'comment', 'first');
    await tapId(tester, 'form.registrationForm.save');
    await tapId(tester, 'form.eventForm.save');
    _compare('app', link);
  });

  testWidgets('a form on its own: searchable and plain selects, a rule, save', (tester) async {
    final cameras = [for (var i = 1; i <= 60; i++) {'id': i, 'label': 'Camera $i'}];
    Map<String, dynamic>? backend(String op, Map<String, dynamic> vars) => switch (op) {
          'Evaluate' => {
              'evaluateDataForm': {
                'elements': [
                  {
                    'key': 'camera',
                    'value': {'visible': true, 'options': null, 'searchable': true, 'totalCount': 60, 'label': null}
                  },
                ]
              }
            },
          'EntityOptions' => {
              'entitySelectOptions': [
                {'id': 1, 'label': 'F-Mount'}
              ]
            },
          'EntitySelectCandidates' => {
              'entitySelectCandidates': {'totalCount': 60, 'items': cameras.take(50).toList()}
            },
          'SaveFormData' => {
              'saveDataFormData': {
                'success': true,
                'error': null,
                'data': {'entityId': 3}
              }
            },
          _ => null,
        };
    final link = await pumpForm(
        tester,
        [
          element('camera', 'entitySelect', provider: 'cameras', renderer: 'r'),
          element('mount', 'entitySelect', provider: 'mounts', renderer: 'r', reloadOnChangeOf: ['name']),
          element('name', 'inputString'),
          element('camera.year', 'inputString', binding: 'camera.year'),
          element('grade', 'select', options: ['A', 'B'], editable: false, editabilityRule: 'isOpen'),
        ],
        handler: backend,
        entityId: 3,
        initialValues: {'camera': 2, 'mount': 1, 'name': 'N', 'camera.year': '1970'},
        contextBindings: {'mount': 1});
    await tester.tap(find.widgetWithText(TextField, 'camera'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'camera'), 'cam');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Camera 5').last);
    await tester.pumpAndSettle();
    await tester.enterText(
        find.descendant(of: byTestId('field.testForm.name'), matching: find.byType(EditableText)), 'M');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    _compare('form', link);
  });
}
