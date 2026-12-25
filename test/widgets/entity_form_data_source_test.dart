import 'package:cyrodracs_frontend/basic/entity_form_data_source.dart';
import 'package:cyrodracs_frontend/models/data_form.dart';
import 'package:cyrodracs_frontend/models/editor_stack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';
import '../support/form_harness.dart';

/// The app forms' data source (widgetLibrary.md WG5.1, phase WB4a):
/// today's operation names and variables. The renderer's calls (Evaluate,
/// CheckDataForm, SaveFormData) are pinned by the widget tests; these
/// cover the rest and the input's parts.
void main() {
  final form = DataForm.fromJson({
    'code': 'eventForm',
    'entityValue': 'EVENT',
    'elements': [
      element('series', 'ENTITY_SELECT', provider: 'p', renderer: 'r'),
      element('description', 'TEXTAREA'),
      element('seriesName', 'INPUT_STRING', binding: 'series.name'),
    ],
  });

  Map<String, dynamic>? backend(String op, Map<String, dynamic> vars) => switch (op) {
        'LoadFormData' => {
            'dataFormData': {
              'values': {'description': 'Summer'}
            }
          },
        'LoadFormDefaults' => {
            'dataFormDefaults': {
              'values': {'description': 'new'}
            }
          },
        'EntityOptions' => {
            'entitySelectOptions': [
              {'id': 1, 'label': 'One'}
            ]
          },
        'EntitySelectCandidates' => {
            'entitySelectCandidates': {
              'totalCount': 40,
              'items': [
                {'id': 2, 'label': 'Two'}
              ]
            }
          },
        'GridData' => {
            'gridData': {
              'items': [
                {'id': 7}
              ],
              'totalCount': 1,
              'baselineTotal': 1
            }
          },
        'SaveFormData' => {
            'saveDataFormData': {
              'success': vars['input']['values']['description'] != 'refused',
              'error': 'no',
              'data': {'entityId': 9}
            }
          },
        _ => null,
      };

  test('load: a stored record, a new record\'s defaults', () async {
    final link = installFakeGraphQl(backend);
    final data = EntityFormDataSource(form: () => form);
    expect(await data.load(1), {'description': 'Summer'});
    expect(await data.load(null), {'description': 'new'});
    expect(link.calls.map((c) => '${c.operationName} ${c.variables}'), [
      'LoadFormData {dataFormCode: eventForm, entityId: 1}',
      'LoadFormDefaults {dataFormCode: eventForm}',
    ]);
  });

  test('save: the input with parent and pending rows grouped by table; a refusal throws', () async {
    final link = installFakeGraphQl(backend);
    final rows = [
      PendingChild(dataFormCode: 'a', values: {'x': 1}, sourceElementCode: 'regs'),
      PendingChild(dataFormCode: 'b', values: {'y': 2}, sourceElementCode: 'notes'),
      PendingChild(dataFormCode: 'a', values: {'x': 3}, sourceElementCode: 'regs'),
    ];
    final data = EntityFormDataSource(
      form: () => form,
      parentLink: () => {'dataFormCode': 'p', 'elementCode': 'e', 'entityId': null},
      pendingRows: () => rows,
    );
    expect(await data.save({'description': 'd'}), {'entityId': 9});
    final input = link.calls.single.variables['input'] as Map;
    expect(input['parent'], {'dataFormCode': 'p', 'elementCode': 'e', 'entityId': null},
        reason: 'the save sends the parent link even without its id');
    expect([for (final p in input['pendingChildren'] as List) p['values']], [
      {'x': 1},
      {'x': 3},
      {'y': 2},
    ]);
    expect(data.formInput(const {}, entityId: null, forCheck: true).containsKey('parent'), isFalse,
        reason: 'a row of an unsaved parent is checked without it (VR2.3)');
    await expectLater(data.save({'description': 'refused'}), throwsA(isA<FormSaveRefused>()));
  });

  test('options, candidates and rows', () async {
    final link = installFakeGraphQl(backend);
    final data = EntityFormDataSource(form: () => form);
    expect((await data.options('series')).single.label, 'One');
    final page = await data.candidates('series', {'description': 'd', 'seriesName': 'ro'}, search: 'Tw');
    expect(page.items, [
      {'id': 2, 'label': 'Two'}
    ]);
    expect(page.total, 40);
    final rows = await data.rows('regs', entityId: 1);
    expect(rows.items.single['id'], 7);
    expect(link.calls.map((c) => c.operationName), ['EntityOptions', 'EntitySelectCandidates', 'GridData']);
    expect(link.calls[1].variables['input'], {
      'dataFormCode': 'eventForm',
      'elementCode': 'series',
      'formState': [
        {'key': 'description', 'value': 'd'}
      ],
      'term': 'Tw',
    });
  });

  test('locked selects: bound ones and not writable ones', () {
    final data = EntityFormDataSource(form: () => form, contextBindings: () => {'series': 1});
    expect(data.lockedSelects(), ['series']);
    expect(EntityFormDataSource(form: () => form).lockedSelects(), isEmpty);
  });
}
