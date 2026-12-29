import 'package:cyrodracs_frontend/app_config_editor/app_config_detail_panel.dart';
import 'package:cyrodracs_frontend/app_config_editor/app_config_service.dart';
import 'package:cyrodracs_frontend/models/app_config_node.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';

/// A renderer with a tree (converted) shows its template read-only, with a
/// lock and the hint, and its save never sends the template; a renderer
/// without a tree (a new one) keeps the editable template (renderables.md
/// phase 1a-8, parley P60 A, P113 A).
void main() {
  final tree = {
    'id': 1,
    'code': 'appConfig',
    'dataForms': [],
    'entityProviders': [],
    'entityRenderers': [
      {'id': 50, 'code': 'addressCaption', 'entityType': 'Address', 'template': '{{street}}', 'hasTree': true},
      {'id': 51, 'code': 'fresh', 'entityType': 'Address', 'template': '{{city}}', 'hasTree': false},
    ],
    'expressions': [],
    'viewTree': [],
  };

  AppConfigNode renderer(AppConfigNode root, String code) {
    AppConfigNode? hit;
    void walk(AppConfigNode n) {
      if (hit != null) return;
      if (n.isEntityRenderer && n.label == code) { hit = n; return; }
      n.children.forEach(walk);
    }
    walk(root);
    return hit!;
  }

  Future<FakeLink> pump(WidgetTester tester, AppConfigNode node, AppConfigNode root) async {
    final link = installFakeGraphQl((name, vars) => switch (name) {
          'SetChildValues' => {'setAppConfigChildValues': tree},
          'EntityTypeNames' => {'entityTypeNames': ['Address', 'Person']},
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

  List<dynamic> savedValues(FakeLink link) {
    final call = link.calls.singleWhere((c) => c.operationName == 'SetChildValues');
    return (call.variables['input'] as Map)['values'] as List;
  }

  test('hasTree is read from the tree; a renderer without the field has none', () {
    final root = AppConfigNode.fromJson(tree);
    expect(renderer(root, 'addressCaption').hasTree, isTrue);
    expect(renderer(root, 'fresh').hasTree, isFalse);
    final old = AppConfigNode.fromJson({...tree, 'entityRenderers': [
      {'id': 52, 'code': 'old', 'entityType': 'Address', 'template': '{{x}}'},
    ]});
    expect(renderer(old, 'old').hasTree, isFalse);
  });

  testWidgets('a converted renderer shows its template read-only and does not send it', (tester) async {
    final root = AppConfigNode.fromJson(tree);
    final link = await pump(tester, renderer(root, 'addressCaption'), root);

    final locked = find.byKey(const ValueKey('config.renderer.template.locked'));
    expect(locked, findsOneWidget);
    expect(tester.widget<TextField>(locked).readOnly, isTrue);
    expect(find.descendant(of: locked, matching: find.byIcon(Icons.lock)), findsOneWidget);
    expect(find.text('converted; edited in the tree after the switch (1b-8)'), findsOneWidget);
    expect(find.text('{{street}}'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'addressCaption'), 'addressLine');
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final call = link.calls.singleWhere((c) => c.operationName == 'SetChildValues');
    expect((call.variables['input'] as Map)['code'], 'addressLine');
    expect(savedValues(link).where((v) => (v as Map)['typeCode'] == 'EntityRendererTemplate'), isEmpty);
  });

  testWidgets('a renderer without a tree keeps its editable template', (tester) async {
    final root = AppConfigNode.fromJson(tree);
    final link = await pump(tester, renderer(root, 'fresh'), root);

    expect(find.byKey(const ValueKey('config.renderer.template.locked')), findsNothing);
    expect(find.text('converted; edited in the tree after the switch (1b-8)'), findsNothing);

    await tester.enterText(find.widgetWithText(TextField, '{{city}}'), '{{city}} {{zip}}');
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(savedValues(link),
        [{'typeCode': 'EntityRendererTemplate', 'code': '{{city}} {{zip}}', 'enumValue': null}]);
  });
}
