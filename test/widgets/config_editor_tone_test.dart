import 'package:cyrodracs_frontend/app_config_editor/app_config_detail_panel.dart';
import 'package:cyrodracs_frontend/app_config_editor/app_config_service.dart';
import 'package:cyrodracs_frontend/models/app_config_node.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';
import '../support/finders.dart';
import '../support/form_trees.dart';

/// The config editor's element panel offers the display types and, for
/// them only, the tone (widgetLibrary.md WG8.2, phase WB6); a changed tone
/// is saved with the one setChildValues call as the enum DisplayTone.
void main() {
  Map<String, dynamic> tree(String type, {String? tone}) => {
        'id': 1,
        'code': 'appConfig',
        'dataForms': [
          {
            'id': 10, 'code': 'camera', 'entity': 'CAMERA',
            'elements': [
              {'id': 11, 'code': 'note', 'type': type, 'dataBinding': 'note', 'editable': false, 'tone': tone},
            ],
          },
        ],
        'entityProviders': [],
        'entityRenderers': [],
        'expressions': [],
        'viewTree': [],
      };

  Future<FakeLink> pump(WidgetTester tester, Map<String, dynamic> json) async {
    final link = installFakeGraphQl((name, vars) => switch (name) {
          'SetChildValues' => {'setAppConfigChildValues': json},
          'EntityTypeNames' => {'entityTypeNames': ['CAMERA']},
          _ => null,
        });
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final root = AppConfigNode.fromJson(withFormTrees(json));
    AppConfigNode? element;
    void walk(AppConfigNode n) {
      if (n.typeCode == 'DataFormElement') element = n;
      n.children.forEach(walk);
    }
    walk(root);
    expect(element!.toneValue, json['dataForms'][0]['elements'][0]['tone']);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AppConfigDetailPanel(node: element, root: root, service: AppConfigService(), onTreeChanged: (_) {}),
      ),
    ));
    await tester.pumpAndSettle();
    return link;
  }

  testWidgets('a display element shows its tone; a changed tone is saved as DisplayTone', (tester) async {
    final link = await pump(tester, tree('ALERT', tone: 'WARNING'));
    expect(byTestId('configEditor.tone'), findsOneWidget);
    expect(find.text('WARNING'), findsOneWidget);
    await tester.tap(find.text('WARNING'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ERROR').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final call = link.calls.singleWhere((c) => c.operationName == 'SetChildValues');
    expect(call.variables['input'], {
      'id': 11,
      'values': [
        {'typeCode': 'DisplayTone', 'code': 'note_tone', 'enumValue': 'ERROR'},
      ],
    });
  });

  testWidgets('other element types have no tone field', (tester) async {
    await pump(tester, tree('INPUT_STRING'));
    expect(byTestId('configEditor.tone'), findsNothing);
  });
}
