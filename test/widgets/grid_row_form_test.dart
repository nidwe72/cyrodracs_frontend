import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/form_harness.dart';

/// A table names the form of its rows (gridElement.md G9.6): "+" opens it
/// unless allowAdd is false; the tooltip names the form's title.
void main() {
  Map<String, dynamic> grid({bool allowAdd = true}) => {
        ...element('mounts', 'GRID'),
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
}
