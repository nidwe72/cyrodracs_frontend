import 'package:cyrodracs_frontend/widgets/grid/trina_grid_adapter.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/form_harness.dart';

/// Yes/no cells (gridElement.md G1.6.11): ✓ for true, empty for false and
/// null, in entity lists and GRID elements alike.
void main() {
  test('cell text of yes/no and other values', () {
    expect(cellDisplayText(true), '✓');
    expect(cellDisplayText(false), '');
    expect(cellDisplayText(null), '');
    expect(cellDisplayText(42), '42');
    expect(cellDisplayText('true'), 'true', reason: 'only real booleans');
  });

  testWidgets('a form table shows ✓ for true and nothing for false', (tester) async {
    await pumpForm(tester, [
      {
        ...element('mounts', 'GRID'),
        'tableColumns': [
          {'key': 'name', 'header': 'Name'},
          {'key': 'active', 'header': 'Active'},
        ],
        'dataFormRef': 'mappingForm',
        'parentReference': 'cameraProducer',
      },
    ], entityId: 7, formCode: 'producerForm',
        handler: (op, vars) => switch (op) {
              'Evaluate' => {'evaluateDataForm': {'elements': <dynamic>[]}},
              'GridData' => {
                  'gridData': {
                    'items': [
                      {'id': 1, 'name': 'yes', 'active': true},
                      {'id': 2, 'name': 'no', 'active': false},
                      {'id': 3, 'name': 'unknown', 'active': null},
                    ],
                    'totalCount': 3,
                    'baselineTotal': 3,
                  }
                },
              _ => null,
            });

    expect(find.text('yes'), findsOneWidget);
    expect(find.text('✓'), findsOneWidget);
    expect(find.text('true'), findsNothing);
    expect(find.text('false'), findsNothing);
  });
}
