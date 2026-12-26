import 'dart:convert';
import 'dart:io';

import 'package:cyrodracs_frontend/models/data_form_element.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/form_harness.dart';

/// The test IDs and the visible texts of a sample form with every field
/// type the renderer supports, compared with a committed snapshot
/// (widgetLibrary.md WG7 "test IDs and the words the suites match",
/// WG9.2; phase WB4a-0). The browser suites find fields by these IDs
/// (`field.<form>.<element>` and part suffixes, testing.md T4.2) and match
/// these texts; the restructured renderer must keep both.
///
/// The snapshot is test/fixtures/form_ids_words.json: "ids" are all test
/// IDs on screen, "words" all texts of Text widgets and text boxes, each
/// list sorted (duplicates kept, so a text shown twice counts twice).
///
/// Default: compare. After an intended change, rewrite the snapshot with
///
///     flutter test --dart-define=UPDATE_FIXTURES=true test/widgets/form_ids_words_test.dart
///
/// and commit it with the change (the diff shows what moved).
void main() {
  const update = bool.fromEnvironment('UPDATE_FIXTURES');
  const snapshot = 'test/fixtures/form_ids_words.json';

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

  const displayTypes = ['alert', 'badge', 'chip', 'card', 'statusDot'];

  /// The sample form: one element per type (key = type), plus a mandatory
  /// field, a locked value, a locked select and a table with one row.
  List<Map<String, dynamic>> sampleElements() => [
        for (final t in simpleTypes) element(t, t, options: const ['A', 'B']),
        element('entitySelect', 'entitySelect', provider: 'producers', renderer: 'producerName'),
        // the display types (widgetLibrary.md WG8.1, WB6)
        for (final t in displayTypes) {...element(t, t, editable: false), 'tone': 'WARNING'},
        element('mandatoryText', 'inputString', mandatory: true),
        element('lockedValue', 'inputString', editable: false),
        element('lockedSelect', 'entitySelect', provider: 'producers', renderer: 'producerName', editable: false),
        {
          ...element('grid', 'grid'),
          'tableColumns': [
            {'key': 'name', 'header': 'Name'},
            {'key': 'mount', 'header': 'Mount'},
          ],
          'dataFormRef': 'rowForm',
          'rowFormLabel': 'Row',
          'parentReference': 'owner',
        },
      ];

  const initialValues = {
    'inputString': 'some text',
    'inputNumber': 12.5,
    'inputEmail': 'a@example.org',
    'textarea': 'long text',
    'select': 'A',
    'multiSelect': ['A', 'B'],
    'checkboxGroup': ['B'],
    'radioGroup': 'B',
    'checkbox': true,
    'toggle': false,
    'datePicker': '2024-03-05',
    'timePicker': '18:30',
    'dateTimePicker': '2024-03-05T18:30:00',
    'slider': 40,
    'rating': 3,
    'datePickerYearMonth': '2024-03',
    'yearPicker': 1999,
    'entitySelect': 3,
    'lockedValue': 'fixed',
    'lockedSelect': 3,
    'alert': 'An alert',
    'badge': 'A badge',
    'chip': ['One chip', 'Another chip'],
    'card': 'A card',
    'statusDot': 'A status',
  };

  Map<String, dynamic>? backend(String op, Map<String, dynamic> vars) => switch (op) {
        'Evaluate' => {
            'evaluateDataForm': {
              'elements': [
                // the plain select's options come with the evaluation, as
                // from the server (no by-name EntityOptions since WB2)
                {
                  'key': 'entitySelect',
                  'value': {
                    'visible': true,
                    'options': [
                      {'id': 3, 'label': 'Nikon'},
                      {'id': 4, 'label': 'Canon'},
                    ],
                    'hasValue': false
                  }
                },
                {
                  'key': 'lockedSelect',
                  'value': {'visible': true, 'label': 'Nikon', 'hasValue': false}
                },
              ]
            }
          },
        'CheckDataForm' => {
            'checkDataForm': [
              {'element': 'inputString', 'message': 'Not like this'},
            ]
          },
        'GridData' => {
            'gridData': {
              'items': [
                {'id': 2, 'name': 'First row', 'mount': 'F'},
              ],
              'totalCount': 1,
              'baselineTotal': 1
            }
          },
        'ColumnFilterMetadata' => {'columnFilterMetadata': <dynamic>[]},
        _ => null,
      };

  testWidgets('every field type: test IDs and texts as in the snapshot', (tester) async {
    await pumpForm(
      tester,
      sampleElements(),
      formCode: 'sampleForm',
      entityId: 1, // a stored record: the check runs on opening, the table loads its rows
      initialValues: initialValues,
      handler: backend,
      onGridAction: ({required targetDataFormRef, entityId, contextBindings = const {},
          childLabel, sourceElementCode, parentReference}) {},
      onGridDelete: ({required dataFormCode, required elementCode, required entityId}) async => null,
    );
    expect(tester.takeException(), isNull);

    final ids = find
        .byWidgetPredicate((w) => w is Semantics && w.properties.identifier != null)
        .evaluate()
        .map((e) => (e.widget as Semantics).properties.identifier!)
        .toList()
      ..sort();
    final words = <String>[
      for (final e in find.byType(Text).evaluate())
        if ((e.widget as Text).data ?? (e.widget as Text).textSpan?.toPlainText() case final String t)
          if (t.trim().isNotEmpty) t,
      for (final e in find.byType(EditableText).evaluate())
        if ((e.widget as EditableText).controller.text case final String t)
          if (t.trim().isNotEmpty) t,
    ]..sort();
    final actual = {'ids': ids, 'words': words};

    final file = File(snapshot);
    const encoder = JsonEncoder.withIndent('  ');
    if (update) {
      file.writeAsStringSync('${encoder.convert(actual)}\n');
      return;
    }
    expect(file.existsSync(), isTrue,
        reason: '$snapshot is missing: run with --dart-define=UPDATE_FIXTURES=true');
    final expected = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    expect(actual['ids'], expected['ids'], reason: 'test IDs differ from $snapshot');
    expect(actual['words'], expected['words'], reason: 'texts differ from $snapshot');
  });

  test('the sample covers every element type', () {
    // A new type must be added to the sample (and the snapshot updated)
    final types = sampleElements().map((e) => parseElementType(e['type'] as String)).toSet();
    expect(types, DataFormElementType.values.toSet());
  });
}
