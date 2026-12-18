import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/form_harness.dart';

/// A table names the form of its rows (gridElement.md G9.6): "+" opens it
/// unless allowAdd is false; the tooltip names the form's title.
void main() {
  Map<String, dynamic> grid({bool allowAdd = true, bool editable = true}) => {
        ...element('mounts', 'GRID', editable: editable),
        'tableColumns': <dynamic>[],
        'dataFormRef': 'mappingForm',
        'rowFormLabel': 'Mount mapping',
        'parentReference': 'cameraProducer',
        'allowAdd': allowAdd,
      };

  testWidgets('"+" opens the row form with the table as parent link', (tester) async {
    final calls = <Map<String, Object?>>[];
    await pumpForm(tester, [grid()], entityId: 7, formCode: 'producerForm',
        onGridAction: ({required targetDataFormRef, entityId, contextBindings = const {},
            childLabel, sourceElementCode, parentReference}) {
      calls.add({'form': targetDataFormRef, 'id': entityId, 'label': childLabel,
          'table': sourceElementCode, 'parentReference': parentReference});
    });

    final add = find.byTooltip('Add Mount mapping');
    expect(add, findsOneWidget);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(calls, [
      {'form': 'mappingForm', 'id': null, 'label': 'New Mount mapping',
        'table': 'mounts', 'parentReference': 'cameraProducer'},
    ]);
  });

  testWidgets('allowAdd false hides "+", editing a row stays', (tester) async {
    final calls = <Map<String, Object?>>[];
    await pumpForm(tester, [grid(allowAdd: false)], entityId: 7, formCode: 'producerForm',
        // One row, id 2
        handler: (op, vars) => switch (op) {
              'Evaluate' => {'evaluateDataForm': {'elements': <dynamic>[]}},
              'GridData' => {'gridData': {'items': [{'id': 2}], 'totalCount': 1, 'baselineTotal': 1}},
              _ => null,
            },
        onGridAction: ({required targetDataFormRef, entityId, contextBindings = const {},
            childLabel, sourceElementCode, parentReference}) {
      calls.add({'form': targetDataFormRef, 'id': entityId});
    });
    expect(find.byIcon(Icons.add), findsNothing);

    final edit = find.byTooltip('Edit');
    expect(edit, findsOneWidget);
    await tester.tap(edit);
    await tester.pumpAndSettle();
    expect(calls, [{'form': 'mappingForm', 'id': 2}]);
  });

  testWidgets('a deleted row evaluates the form with the table as changed element (G9.8.3)',
      (tester) async {
    var rows = 1;
    final link = await pumpForm(tester, [grid()], entityId: 7, formCode: 'producerForm',
        handler: (op, vars) => switch (op) {
              'Evaluate' => {
                  'evaluateDataForm': {
                    'elements': [
                      {
                        'key': 'mounts',
                        'value': {'visible': rows > 0, 'options': null, 'value': null, 'hasValue': false}
                      }
                    ]
                  }
                },
              'GridData' => {
                  'gridData': {
                    'items': [if (rows > 0) {'id': 2}],
                    'totalCount': rows,
                    'baselineTotal': rows
                  }
                },
              _ => null,
            },
        onGridAction: ({required targetDataFormRef, entityId, contextBindings = const {},
            childLabel, sourceElementCode, parentReference}) {},
        onGridDelete: ({required dataFormCode, required elementCode, required entityId}) async {
          rows = 0;
          return null;
        });
    expect(find.byTooltip('Delete'), findsOneWidget);
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    final evaluations = link.calls.where((c) => c.operationName == 'Evaluate').toList();
    expect((evaluations.last.variables['input'] as Map)['changedElement'], 'mounts');
    expect(find.byTooltip('Delete'), findsNothing);
    expect(find.byTooltip('Add Mount mapping'), findsNothing, reason: 'the hidden table is gone');
  });

  testWidgets('a read-only table (not editable) has no "+", no edit and no delete (G9.8.4)',
      (tester) async {
    await pumpForm(tester, [grid(editable: false)], entityId: 7, formCode: 'producerForm',
        handler: (op, vars) => switch (op) {
              'Evaluate' => {'evaluateDataForm': {'elements': <dynamic>[]}},
              'GridData' => {'gridData': {'items': [{'id': 2}], 'totalCount': 1, 'baselineTotal': 1}},
              _ => null,
            },
        onGridAction: ({required targetDataFormRef, entityId, contextBindings = const {},
            childLabel, sourceElementCode, parentReference}) {},
        onGridDelete: ({required dataFormCode, required elementCode, required entityId}) async => null);
    expect(find.byTooltip('Add Mount mapping'), findsNothing);
    expect(find.byTooltip('Edit'), findsNothing);
    expect(find.byTooltip('Delete'), findsNothing);
  });
}
