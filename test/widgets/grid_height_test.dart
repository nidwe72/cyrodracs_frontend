import 'package:flutter_test/flutter_test.dart';
import 'package:trina_grid/trina_grid.dart';

import '../support/form_harness.dart';

/// An embedded GRID hugs its rows (gridElement.md G1.6.8): every row is
/// visible and the grid does not scroll inside. Before the fix the height
/// left out Trina's line under each row and the room for the horizontal
/// scrollbar, so a table of four lenses cut off its fourth row (lens model
/// update review fixes, 2026-12-17).
void main() {
  for (final n in [0, 1, 4, 12]) {
    testWidgets('a table of $n rows shows them all without scrolling', (tester) async {
      await pumpForm(tester, [
        {
          ...element('lenses', 'GRID'),
          'tableColumns': [
            {'key': 'name', 'header': 'Name'},
          ],
          'parentReference': 'model',
        },
      ], entityId: 7, formCode: 'modelForm',
          handler: (op, vars) => switch (op) {
                'Evaluate' => {'evaluateDataForm': {'elements': <dynamic>[]}},
                'ColumnFilterMetadata' => {
                    'columnFilterMetadata': [
                      {'columnKey': 'name', 'filterType': 'STRING', 'entityRendererRef': null,
                        'enumValues': null, 'restrictByVisibleRows': true}
                    ]
                  },
                'GridData' => {
                    'gridData': {
                      'items': [for (var i = 1; i <= n; i++) {'id': i, 'name': 'row$i'}],
                      'totalCount': n,
                      'baselineTotal': n,
                    }
                  },
                _ => null,
              });
      final state = tester.state(find.byType(TrinaGrid)) as dynamic;
      final sm = state.stateManager as TrinaGridStateManager;
      expect(sm.scroll.bodyRowsVertical!.position.maxScrollExtent, 0,
          reason: 'the grid must not scroll inside');
      if (n > 0) {
        final grid = tester.getRect(find.byType(TrinaGrid));
        final last = tester.getRect(find.text('row$n'));
        expect(last.bottom, lessThanOrEqualTo(grid.bottom), reason: 'the last row is inside the grid');
      }
    });
  }
}
