import 'package:flutter_test/flutter_test.dart';

import 'fake_graphql.dart';
import 'form_harness.dart';

/// The budget form of widgetLibrary.md WG9.4 (phase WB4a-0): a stored
/// record with 40 fields and a table of 200 rows, on the fake link. Later
/// phases (WB4b2) put the rebuild counter on top: a keystroke in one field
/// must redraw only that field within one frame.
///
/// Fields `f00` … `f39` cycle through text, number, long text, select,
/// checkbox and date (text-like most of them, as in real forms); the table
/// `rows` has the columns name, kind and amount.
const budgetFieldCount = 40;
const budgetRowCount = 200;
const budgetForm = 'budgetForm';

const _types = ['inputString', 'inputNumber', 'inputString', 'textarea', 'select', 'checkbox', 'datePicker'];

List<Map<String, dynamic>> budgetElements() => [
      for (var i = 0; i < budgetFieldCount; i++)
        element('f${i.toString().padLeft(2, '0')}', _types[i % _types.length], options: const ['A', 'B', 'C']),
      {
        ...element('rows', 'grid'),
        'tableColumns': [
          {'key': 'name', 'header': 'Name'},
          {'key': 'kind', 'header': 'Kind'},
          {'key': 'amount', 'header': 'Amount'},
        ],
        'dataFormRef': 'rowForm',
        'rowFormLabel': 'Row',
        'parentReference': 'owner',
      },
    ];

/// The stored values: every text field filled, selects on "A".
Map<String, dynamic> budgetValues() => {
      for (var i = 0; i < budgetFieldCount; i++)
        'f${i.toString().padLeft(2, '0')}': switch (_types[i % _types.length]) {
          'inputNumber' => i,
          'select' => 'A',
          'checkbox' => i.isEven,
          'datePicker' => '2024-01-${(i % 28 + 1).toString().padLeft(2, '0')}',
          _ => 'value $i',
        },
    };

/// The 200 rows of the table.
List<Map<String, dynamic>> budgetRows() => [
      for (var i = 1; i <= budgetRowCount; i++) {'id': i, 'name': 'Row $i', 'kind': i.isEven ? 'even' : 'odd', 'amount': i * 10},
    ];

Map<String, dynamic>? budgetBackend(String op, Map<String, dynamic> vars) => switch (op) {
      'Evaluate' => {'evaluateDataForm': {'elements': <dynamic>[]}},
      'CheckDataForm' => {'checkDataForm': <dynamic>[]},
      'ColumnFilterMetadata' => {'columnFilterMetadata': <dynamic>[]},
      'GridData' => {
          'gridData': {'items': budgetRows(), 'totalCount': budgetRowCount, 'baselineTotal': budgetRowCount}
        },
      _ => null,
    };

/// Pumps the budget form (record id 1) and returns the link;
/// [onValuesChanged] gets the values after every change.
Future<FakeLink> pumpBudgetForm(WidgetTester tester,
        {void Function(Map<String, dynamic>)? onValuesChanged}) =>
    pumpForm(
      tester,
      budgetElements(),
      formCode: budgetForm,
      entityId: 1,
      initialValues: budgetValues(),
      handler: budgetBackend,
      onValuesChanged: onValuesChanged,
      onGridAction: ({required targetDataFormRef, entityId, contextBindings = const {},
          childLabel, sourceElementCode, parentReference}) {},
      onGridDelete: ({required dataFormCode, required elementCode, required entityId}) async => null,
    );
