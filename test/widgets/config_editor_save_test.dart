import 'package:cyrodracs_frontend/app_config_editor/app_config_detail_panel.dart';
import 'package:cyrodracs_frontend/app_config_editor/app_config_service.dart';
import 'package:cyrodracs_frontend/models/app_config_node.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';
import '../support/form_trees.dart';

/// The config editor saves a node with one setChildValues call that names
/// only the changed fields; an emptied field is sent as null (bug-fix
/// plan B3).
void main() {
  final tree = {
    'id': 1,
    'code': 'appConfig',
    'dataForms': [
      {
        'id': 10, 'code': 'camera', 'entity': 'CAMERA',
        'elements': [
          {'id': 11, 'code': 'name', 'type': 'INPUT_STRING', 'dataBinding': 'name', 'mandatory': true,
            'visibilityRule': {'expressionRef': 'isSet'}},
        ],
      },
    ],
    'entityProviders': [],
    'entityRenderers': [],
    'expressions': [
      {'id': 30, 'code': 'isSet', 'type': 'INJECTABLE_SNIPPET', 'baseClass': 'BOOLEAN_VALUE', 'expression': '', 'description': null},
    ],
    'viewTree': [
      {'id': 20, 'code': 'cameras', 'type': 'STATIC_PAGE', 'label': 'Cameras', 'content': 'Hello',
        'tableColumns': [], 'children': []},
    ],
  };

  AppConfigNode findNode(AppConfigNode root, bool Function(AppConfigNode) test) {
    AppConfigNode? hit;
    void walk(AppConfigNode n) {
      if (hit != null) return;
      if (test(n)) { hit = n; return; }
      n.children.forEach(walk);
    }
    walk(root);
    return hit!;
  }

  Future<FakeLink> pump(WidgetTester tester, AppConfigNode node, AppConfigNode root) async {
    final link = installFakeGraphQl((name, vars) => switch (name) {
          'SetChildValues' => {'setAppConfigChildValues': tree},
          // The editor's Entity drop-downs (separation S2b)
          'EntityTypeNames' => {'entityTypeNames': ['CAMERA', 'CAMERA_PRODUCER']},
          _ => null,
        });
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AppConfigDetailPanel(
          node: node, root: root, service: AppConfigService(), onTreeChanged: (_) {},
        ),
      ),
    ));
    await tester.pumpAndSettle();
    return link;
  }

  testWidgets('clearing a view label sends only that field, as null', (tester) async {
    final root = AppConfigNode.fromJson(withFormTrees(tree));
    final view = findNode(root, (n) => n.isViewNode && n.label == 'cameras');
    final link = await pump(tester, view, root);

    await tester.enterText(find.widgetWithText(TextField, 'Cameras'), '');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final call = link.calls.singleWhere((c) => c.operationName == 'SetChildValues');
    expect(call.variables['input'], {
      'id': 20,
      'values': [
        {'typeCode': 'ViewNodeLabel', 'code': null, 'enumValue': null},
      ],
    });
  });

  testWidgets('unticking mandatory and removing the visibility rule', (tester) async {
    final root = AppConfigNode.fromJson(withFormTrees(tree));
    final element = findNode(root, (n) => n.typeCode == 'DataFormElement' && n.label == 'name');
    final link = await pump(tester, element, root);

    await tester.tap(find.text('Mandatory'));
    await tester.tap(find.text('isSet').last);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('always visible').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final call = link.calls.singleWhere((c) => c.operationName == 'SetChildValues');
    final values = (call.variables['input'] as Map)['values'] as List;
    expect(values, containsAll([
      {'typeCode': 'Mandatory', 'code': null, 'enumValue': null},
      {'typeCode': 'VisibilityRule/VisibilityExpressionRef', 'code': null, 'enumValue': null},
    ]));
    expect(values, hasLength(2));
  });

  testWidgets('choosing a validity rule sends ValidityRule/ValidityExpressionRef', (tester) async {
    final root = AppConfigNode.fromJson(withFormTrees(tree));
    final element = findNode(root, (n) => n.typeCode == 'DataFormElement' && n.label == 'name');
    expect(element.validityExpressionRef, isNull);
    final link = await pump(tester, element, root);

    final dropdown = find.ancestor(
        of: find.text('Validity Expression (Boolean)'), matching: find.byType(DropdownButtonFormField<String>));
    await tester.ensureVisible(dropdown);
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('isSet').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final call = link.calls.singleWhere((c) => c.operationName == 'SetChildValues');
    expect((call.variables['input'] as Map)['values'],
        [{'typeCode': 'ValidityRule/ValidityExpressionRef', 'code': 'isSet', 'enumValue': null}]);
  });

  test('the validity rule of an element is read from the tree', () {
    final root = AppConfigNode.fromJson(withFormTrees({
      ...tree,
      'dataForms': [
        {'id': 10, 'code': 'camera', 'entity': 'CAMERA', 'elements': [
          {'id': 11, 'code': 'year', 'type': 'INPUT_NUMBER', 'dataBinding': 'year',
            'validityRule': {'expressionRef': 'isSet'}},
        ]},
      ],
    }));
    expect(findNode(root, (n) => n.label == 'year').validityExpressionRef, 'isSet');
  });

  testWidgets('only mandatory changed is still saved', (tester) async {
    final root = AppConfigNode.fromJson(withFormTrees(tree));
    final element = findNode(root, (n) => n.typeCode == 'DataFormElement' && n.label == 'name');
    final link = await pump(tester, element, root);

    await tester.tap(find.text('Mandatory'));
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final call = link.calls.singleWhere((c) => c.operationName == 'SetChildValues');
    expect((call.variables['input'] as Map)['values'],
        [{'typeCode': 'Mandatory', 'code': null, 'enumValue': null}]);
  });

  test('grid columns are GridTableColumn nodes', () {
    final root = AppConfigNode.fromJson(withFormTrees({
      ...tree,
      'dataForms': [
        {'id': 10, 'code': 'camera', 'entity': 'CAMERA', 'elements': [
          {'id': 12, 'code': 'lenses', 'type': 'GRID',
            'tableColumns': [{'id': 13, 'code': 'col', 'key': 'name', 'header': 'Name'}]},
        ]},
      ],
    }));
    final col = findNode(root, (n) => n.label == 'col');
    expect(col.typeCode, 'GridTableColumn');
  });

  test('a provider with a filter expression is flagged', () {
    final root = AppConfigNode.fromJson(withFormTrees({
      ...tree,
      'entityProviders': [
        {'id': 40, 'code': 'plain', 'entityType': 'CAMERA', 'sortFields': []},
        {'id': 41, 'code': 'byExpr', 'entityType': 'CAMERA', 'sortFields': [],
          'filter': {'id': 42, 'code': 'f', 'type': 'AND_GROUP', 'children': [
            {'id': 43, 'code': 'c', 'type': 'COMPARISON', 'expressionRef': 'isSet', 'children': []},
          ]}},
      ],
    }));
    expect(findNode(root, (n) => n.label == 'plain').usesExpressionFilter, isFalse);
    expect(findNode(root, (n) => n.label == 'byExpr').usesExpressionFilter, isTrue);
  });
}
