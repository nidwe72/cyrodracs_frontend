import 'package:cyrodracs_frontend/app_config_editor/app_config_detail_panel.dart';
import 'package:cyrodracs_frontend/app_config_editor/app_config_service.dart';
import 'package:cyrodracs_frontend/models/app_config_node.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';

/// Add actions and their context bindings are edited in the config editor
/// (target form, label; binding target and source), and rule dropdowns
/// offer only BOOLEAN_VALUE expressions.
void main() {
  final tree = {
    'id': 1,
    'code': 'appConfig',
    'dataForms': [
      {
        'id': 10, 'code': 'producer', 'entity': 'CAMERA_PRODUCER',
        'elements': [
          {'id': 11, 'code': 'name', 'type': 'INPUT_STRING', 'dataBinding': 'name', 'editable': true},
          {'id': 12, 'code': 'mounts', 'type': 'GRID', 'editable': false,
            'tableColumns': [],
            'addAction': {
              'id': 40, 'code': 'addMount', 'targetDataFormRef': 'mapping', 'childLabel': null,
              'contextBindings': [
                {'id': 41, 'code': 'toProducer', 'target': null, 'source': null},
              ],
            }},
          {'id': 13, 'code': 'others', 'type': 'GRID', 'editable': false, 'tableColumns': []},
        ],
      },
      {
        'id': 20, 'code': 'mapping', 'entity': 'CAMERA_LENS_MOUNT_2_CAMERA_PRODUCER',
        'elements': [
          {'id': 21, 'code': 'cameraProducer', 'type': 'ENTITY_SELECT', 'dataBinding': 'cameraProducer', 'editable': true},
          {'id': 22, 'code': 'cameraLensMount', 'type': 'ENTITY_SELECT', 'dataBinding': 'cameraLensMount', 'editable': true},
        ],
      },
    ],
    'entityProviders': [],
    'entityRenderers': [],
    'expressions': [
      {'id': 30, 'code': 'isSet', 'type': 'INJECTABLE_SNIPPET', 'baseClass': 'BOOLEAN_VALUE', 'expression': '', 'description': null},
      {'id': 31, 'code': 'aCount', 'type': 'INJECTABLE_SNIPPET', 'baseClass': 'SCALAR_VALUE', 'expression': '', 'description': null},
    ],
    'viewTree': [],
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
    final link = installFakeGraphQl((name, vars) =>
        name == 'SetChildValues' ? {'setAppConfigChildValues': tree} : null);
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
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

  testWidgets('a context binding gets its target and source', (tester) async {
    final root = AppConfigNode.fromJson(tree);
    final binding = findNode(root, (n) => n.isContextBinding);
    final link = await pump(tester, binding, root);

    await tester.tap(find.text('Target element'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('cameraProducer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final call = link.calls.singleWhere((c) => c.operationName == 'SetChildValues');
    expect(call.variables['input'], {
      'id': 41,
      'values': [
        {'typeCode': 'ContextBindingTarget', 'code': 'cameraProducer', 'enumValue': null},
        {'typeCode': 'ContextBindingSource', 'code': 'ENTITY', 'enumValue': null},
      ],
    });
  });

  testWidgets('an add action gets its label', (tester) async {
    final root = AppConfigNode.fromJson(tree);
    final action = findNode(root, (n) => n.isAddAction);
    final link = await pump(tester, action, root);

    await tester.enterText(find.widgetWithText(TextField, 'Child Label'), 'Lens mount');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final call = link.calls.singleWhere((c) => c.operationName == 'SetChildValues');
    expect(call.variables['input'], {
      'id': 40,
      'values': [
        {'typeCode': 'AddActionLabel', 'code': 'Lens mount', 'enumValue': null},
      ],
    });
  });

  test('a grid without add action has a slot to create one', () {
    final root = AppConfigNode.fromJson(tree);
    final others = findNode(root, (n) => n.label == 'others' && n.typeCode == 'DataFormElement');
    final slot = others.children.singleWhere((c) => c.isCollection && c.childTypeCode == 'AddAction');
    expect(slot.parentId, 13);
    final mounts = findNode(root, (n) => n.label == 'mounts' && n.typeCode == 'DataFormElement');
    expect(mounts.children.where((c) => c.isCollection && c.childTypeCode == 'AddAction'), isEmpty);
  });

  testWidgets('rule dropdowns offer only BOOLEAN_VALUE expressions', (tester) async {
    final root = AppConfigNode.fromJson(tree);
    final name = findNode(root, (n) => n.label == 'name' && n.typeCode == 'DataFormElement');
    await pump(tester, name, root);

    await tester.tap(find.text('(none — always visible)'));
    await tester.pumpAndSettle();
    expect(find.text('isSet'), findsWidgets);
    expect(find.text('aCount'), findsNothing);
  });
}
