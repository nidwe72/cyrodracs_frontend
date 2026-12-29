import 'package:cyrodracs_frontend/app_config_editor/app_config_detail_panel.dart';
import 'package:cyrodracs_frontend/app_config_editor/app_config_service.dart';
import 'package:cyrodracs_frontend/models/app_config_node.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';
import '../support/form_trees.dart';

/// A table (GRID) is edited in the config editor: its row form, "+",
/// parent reference and context bindings (gridElement.md G9); rule
/// dropdowns offer only BOOLEAN_VALUE expressions.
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
            'entityProviderRef': 'mappings',
            'tableColumns': [],
            'dataFormRef': 'mapping',
            'contextBindings': [
              {'id': 41, 'code': 'toProducer', 'target': null, 'source': null},
            ]},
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
    'entityProviders': [
      {'id': 50, 'code': 'mappings', 'entityType': 'CAMERA_LENS_MOUNT_2_CAMERA_PRODUCER', 'sortFields': []},
    ],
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
    final link = installFakeGraphQl((name, vars) => switch (name) {
          'SetChildValues' => {'setAppConfigChildValues': tree},
          // The editor's Entity drop-downs (separation S2b)
          'EntityTypeNames' => {
              'entityTypeNames': ['CAMERA', 'CAMERA_LENS_MOUNT_2_CAMERA_PRODUCER', 'CAMERA_PRODUCER'],
            },
          // The row entity of the mounts table: two references, one field
          'BindingProposals' => {
              'bindingProposals': {
                'entityLabel': 'CameraLensMount2CameraProducer',
                'completions': [
                  {'segment': 'cameraProducer', 'javaType': 'CameraProducer', 'leaf': false,
                    'suggestedElementType': 'ENTITY_SELECT', 'referencedEntityType': 'CAMERA_PRODUCER'},
                  {'segment': 'cameraLensMount', 'javaType': 'CameraLensMount', 'leaf': false,
                    'suggestedElementType': 'ENTITY_SELECT', 'referencedEntityType': 'CAMERA_LENS_MOUNT'},
                  {'segment': 'comment', 'javaType': 'String', 'leaf': true,
                    'suggestedElementType': 'INPUT_STRING', 'referencedEntityType': null},
                ],
              },
            },
          _ => null,
        });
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
    final root = AppConfigNode.fromJson(withFormTrees(tree));
    final binding = findNode(root, (n) => n.isContextBinding);
    final link = await pump(tester, binding, root);

    await tester.tap(find.text('Target element'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('cameraProducer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final call = link.calls.singleWhere((c) => c.operationName == 'SetChildValues');
    // No source is proposed any more: ENTITY no longer sets anything (G9b2)
    expect(call.variables['input'], {
      'id': 41,
      'values': [
        {'typeCode': 'ContextBindingTarget', 'code': 'cameraProducer', 'enumValue': null},
      ],
    });
  });

  testWidgets('a table offers as parent reference only references to the form\'s type', (tester) async {
    final root = AppConfigNode.fromJson(withFormTrees(tree));
    final mounts = findNode(root, (n) => n.label == 'mounts' && n.typeCode == 'DataFormElement');
    final link = await pump(tester, mounts, root);

    await tester.tap(find.text('Parent reference'));
    await tester.pumpAndSettle();
    expect(find.text('cameraProducer'), findsWidgets);
    expect(find.text('cameraLensMount'), findsNothing, reason: 'points to another type');
    expect(find.text('comment'), findsNothing, reason: 'not a reference');
    await tester.tap(find.text('cameraProducer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final call = link.calls.singleWhere((c) => c.operationName == 'SetChildValues');
    expect(call.variables['input'], {
      'id': 12,
      'values': [
        {'typeCode': 'ParentReference', 'code': 'cameraProducer', 'enumValue': null},
      ],
    });
  });

  testWidgets('a table names its row form and can hide "+"', (tester) async {
    final root = AppConfigNode.fromJson(withFormTrees(tree));
    final others = findNode(root, (n) => n.label == 'others' && n.typeCode == 'DataFormElement');
    final link = await pump(tester, others, root);

    await tester.tap(find.text('Data Form'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('mapping').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Allow add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final call = link.calls.singleWhere((c) => c.operationName == 'SetChildValues');
    expect(call.variables['input'], {
      'id': 13,
      'values': [
        {'typeCode': 'GridDataFormRef', 'code': 'mapping', 'enumValue': null},
        {'typeCode': 'GridAllowAdd', 'code': 'false', 'enumValue': null},
      ],
    });
  });

  testWidgets('a table without provider takes the parent reference choices from its row form', (tester) async {
    final root = AppConfigNode.fromJson(withFormTrees(tree));
    final others = findNode(root, (n) => n.label == 'others' && n.typeCode == 'DataFormElement');
    final link = await pump(tester, others, root);
    bool askedForRows() => link.calls.any((c) => c.operationName == 'BindingProposals'
        && c.variables['entityType'] == 'CAMERA_LENS_MOUNT_2_CAMERA_PRODUCER');
    expect(askedForRows(), isFalse, reason: 'no provider, no row form: nothing to offer yet');

    await tester.tap(find.text('Data Form'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('mapping').last);
    await tester.pumpAndSettle();
    expect(askedForRows(), isTrue, reason: 'the rows are the row form\'s entity');

    await tester.tap(find.text('Parent reference'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('cameraProducer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final call = link.calls.singleWhere((c) => c.operationName == 'SetChildValues');
    expect(call.variables['input'], {
      'id': 13,
      'values': [
        {'typeCode': 'ParentReference', 'code': 'cameraProducer', 'enumValue': null},
        {'typeCode': 'GridDataFormRef', 'code': 'mapping', 'enumValue': null},
      ],
    });
  });

  test('a table has a context bindings collection, its targets in the row form', () {
    final root = AppConfigNode.fromJson(withFormTrees(tree));
    final others = findNode(root, (n) => n.label == 'others' && n.typeCode == 'DataFormElement');
    final slot = others.children.singleWhere((c) => c.isCollection && c.childTypeCode == 'ContextBinding');
    expect(slot.parentId, 13);
    expect(slot.children, isEmpty);
    final binding = findNode(root, (n) => n.isContextBinding);
    expect(binding.contextTargetFormRef, 'mapping');
  });

  testWidgets('rule dropdowns offer only BOOLEAN_VALUE expressions', (tester) async {
    final root = AppConfigNode.fromJson(withFormTrees(tree));
    final name = findNode(root, (n) => n.label == 'name' && n.typeCode == 'DataFormElement');
    await pump(tester, name, root);

    await tester.tap(find.text('(none — always visible)'));
    await tester.pumpAndSettle();
    expect(find.text('isSet'), findsWidgets);
    expect(find.text('aCount'), findsNothing);
  });
}
