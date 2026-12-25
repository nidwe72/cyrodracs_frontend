import 'package:cyrodracs_frontend/basic/entity_form_data_source.dart';
import 'package:cyrodracs_frontend/core/form_data_source.dart';
import 'package:cyrodracs_frontend/models/data_form.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';
import '../support/form_harness.dart';

/// The form grid's calls on the app forms' data source (widgetLibrary.md
/// WG5.1, phase WB3b): GridData, ColumnFilterMetadata and
/// ResolveDotPathValues with the variables the grid sent before.
void main() {
  final form = DataForm.fromJson({
    'code': 'eventForm',
    'entityValue': 'EVENT',
    'elements': [element('registrations', 'GRID')],
  });

  Map<String, dynamic>? backend(String op, Map<String, dynamic> vars) => switch (op) {
        'GridData' => {
            'gridData': {
              'items': [
                {'id': 7}
              ],
              'totalCount': 1,
              'baselineTotal': 4
            }
          },
        'ColumnFilterMetadata' => {
            'columnFilterMetadata': [
              {'columnKey': 'comment', 'filterType': 'STRING'}
            ]
          },
        'ResolveDotPathValues' => {
            'resolveDotPathValues': [
              {'pendingRowIndex': 0, 'columnKey': 'person.city', 'leafId': 3, 'displayValue': 'Bern'}
            ]
          },
        _ => null,
      };

  test('rows: form state as text without empty values, sort, filter, no page', () async {
    final link = installFakeGraphQl(backend);
    final data = EntityFormDataSource(form: () => form);
    final filter = {
      'type': 'AND_GROUP',
      'children': [
        {'type': 'COMPARISON', 'field': 'comment', 'operator': 'LIKE', 'value': '%a%'}
      ],
    };
    final page = await data.rows('registrations',
        entityId: 5,
        values: {'name': 'Fair', 'year': 2026, 'none': null},
        sort: const ListSort('comment', ascending: false),
        filter: filter);
    expect(page.items.single['id'], 7);
    expect([page.total, page.unfilteredTotal], [1, 4]);
    expect(link.calls.single.operationName, 'GridData');
    expect(link.calls.single.variables, {
      'input': {
        'dataFormCode': 'eventForm',
        'elementCode': 'registrations',
        'entityId': 5,
        'formState': [
          {'key': 'name', 'value': 'Fair'},
          {'key': 'year', 'value': '2026'},
        ],
        'userSort': [
          {'field': 'comment', 'direction': 'DESC'}
        ],
        'userFilter': filter,
      }
    });
  });

  test('rows with a page size sends page and size', () async {
    final link = installFakeGraphQl(backend);
    await EntityFormDataSource(form: () => form)
        .rows('registrations', entityId: 5, page: 2, pageSize: 10);
    final input = link.calls.single.variables['input'] as Map;
    expect([input['page'], input['size']], [2, 10]);
    expect(input.containsKey('userSort'), isFalse);
    expect(input.containsKey('userFilter'), isFalse);
  });

  test('column filters and the pending rows\' dotted columns', () async {
    final link = installFakeGraphQl(backend);
    final data = EntityFormDataSource(form: () => form);
    final metas = await data.columnFilters('registrations');
    expect(metas.single.columnKey, 'comment');
    final answer = await data.resolvePendingPaths('registrations', directValues: [
      {'pendingRowIndex': 0, 'fieldName': 'person', 'id': 3}
    ], pathColumns: [
      {'columnKey': 'person.city'}
    ]);
    expect(answer.single['displayValue'], 'Bern');
    expect(link.calls.map((c) => c.operationName), ['ColumnFilterMetadata', 'ResolveDotPathValues']);
    expect(link.calls[0].variables, {
      'scope': {'dataFormCode': 'eventForm', 'elementCode': 'registrations'}
    });
    expect(link.calls[1].variables, {
      'input': {
        'dataFormCode': 'eventForm',
        'elementCode': 'registrations',
        'directValues': [
          {'pendingRowIndex': 0, 'fieldName': 'person', 'id': 3}
        ],
        'dotPathColumns': [
          {'columnKey': 'person.city'}
        ],
      }
    });
  });
}
