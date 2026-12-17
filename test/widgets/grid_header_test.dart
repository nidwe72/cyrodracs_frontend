import 'package:cyrodracs_frontend/widgets/test_id.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/form_harness.dart';

/// Test IDs of the table header buttons (testing.md T4.2). The header's
/// buttons come and go (the row count badge and "clear filters" appear after
/// the first fetch); without a key Flutter reused the "+" button's semantics
/// node for "clear filters", and because Flutter (3.41) sends no update when
/// only the identifier changes, the browser kept "add" on it: the model
/// form's versions table showed `versions.add` twice and no
/// `versions.clearFilters` (lens model update review fixes, 2026-12-17).
void main() {
  /// identifier of every semantics node below [root], by node id.
  Map<int, String> idsByNode(SemanticsNode root) {
    final out = <int, String>{};
    void walk(SemanticsNode n) {
      if (n.identifier.isNotEmpty) out[n.id] = n.identifier;
      n.visitChildren((c) {
        walk(c);
        return true;
      });
    }

    walk(root);
    return out;
  }

  Widget header(List<String> ids) => MaterialApp(
        home: Scaffold(
          body: Row(key: const ValueKey('header'), children: [
            for (final id in ids)
              testId(id, IconButton(icon: const Icon(Icons.add), onPressed: () {}), keyed: true),
          ]),
        ),
      );

  testWidgets('a keyed test ID stays on its node when a sibling appears before it', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(header(['t.add', 't.reload']));
    final before = idsByNode(tester.getSemantics(find.byKey(const ValueKey('header'))));
    await tester.pumpWidget(header(['t.add', 't.clearFilters', 't.reload']));
    final after = idsByNode(tester.getSemantics(find.byKey(const ValueKey('header'))));

    for (final e in before.entries) {
      expect(after[e.key], e.value, reason: 'node ${e.key} must keep its identifier: '
          'an identifier-only change never reaches the browser');
    }
    expect(after.values.toSet(), {'t.add', 't.clearFilters', 't.reload'});
    handle.dispose();
  });

  testWidgets('the GRID header buttons carry keyed test IDs', (tester) async {
    await pumpForm(tester, [
      {
        ...element('versions', 'GRID'),
        'tableColumns': [
          {'key': 'name', 'header': 'Name'},
        ],
        'dataFormRef': 'versionForm',
        'rowFormLabel': 'Version',
        'parentReference': 'model',
      },
    ], entityId: 7, formCode: 'modelForm',
        onGridAction: ({required targetDataFormRef, entityId, contextBindings = const {},
            childLabel, sourceElementCode, parentReference}) {},
        handler: (op, vars) => switch (op) {
              'Evaluate' => {'evaluateDataForm': {'elements': <dynamic>[]}},
              'ColumnFilterMetadata' => {
                  'columnFilterMetadata': [
                    {'columnKey': 'name', 'filterType': 'STRING', 'entityRendererRef': null,
                      'enumValues': null, 'restrictByVisibleRows': true}
                  ]
                },
              'GridData' => {
                  'gridData': {'items': [{'id': 1, 'name': 'a'}], 'totalCount': 1, 'baselineTotal': 1}
                },
              _ => null,
            });
    for (final b in ['add', 'clearFilters', 'reload']) {
      final id = 'grid.modelForm.versions.$b';
      final keyed = find.byKey(ValueKey('testId:$id'));
      expect(keyed, findsOneWidget, reason: id);
      expect((tester.widget(keyed) as Semantics).properties.identifier, id);
    }
  });
}
