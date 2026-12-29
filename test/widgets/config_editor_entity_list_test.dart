import 'package:cyrodracs_frontend/app_config_editor/app_config_detail_panel.dart';
import 'package:cyrodracs_frontend/app_config_editor/app_config_service.dart';
import 'package:cyrodracs_frontend/models/app_config_node.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';
import '../support/form_trees.dart';

/// The config editor's Entity drop-down offers the entity type names the
/// backend sends (query entityTypeNames, separation S2b): in the backend's
/// order, with "loading…" until they arrive, the error if the request
/// fails, and a stored name that is not in the list still shown.
void main() {
  Map<String, dynamic> tree(String entity) => {
        'id': 1,
        'code': 'appConfig',
        'dataForms': [
          {'id': 10, 'code': 'camera', 'entity': entity, 'elements': []},
        ],
        'entityProviders': [],
        'entityRenderers': [],
        'expressions': [],
        'viewTree': [],
      };

  AppConfigNode formNode(AppConfigNode root) {
    AppConfigNode? hit;
    void walk(AppConfigNode n) {
      if (hit != null) return;
      if (n.isInstance && n.label == 'camera') { hit = n; return; }
      n.children.forEach(walk);
    }
    walk(root);
    return hit!;
  }

  Future<FakeLink> pump(WidgetTester tester, String entity, FakeHandler handler,
      {Duration? delay}) async {
    final link = installFakeGraphQl(handler);
    if (delay != null) link.delay = (_, __) => delay;
    final root = AppConfigNode.fromJson(withFormTrees(tree(entity)));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AppConfigDetailPanel(
          node: formNode(root), root: root, service: AppConfigService(), onTreeChanged: (_) {},
        ),
      ),
    ));
    return link;
  }

  const names = ['BRAND', 'CAMERA', 'CAMERA_LENS', 'SOURCE_KEY_HISTORY'];
  Map<String, dynamic>? answer(String name, Map<String, dynamic> _) =>
      name == 'EntityTypeNames' ? {'entityTypeNames': names} : null;

  /// The texts of the Entity drop-down's items, in order.
  List<String> menuTexts(WidgetTester tester) => tester
      .widget<DropdownButton<String>>(find.byType(DropdownButton<String>).first)
      .items!
      .map((i) => (i.child as Text).data!)
      .toList();

  testWidgets('the list arrives: loading first, then the names in the backend order',
      (tester) async {
    final link = await pump(tester, 'CAMERA', answer, delay: const Duration(milliseconds: 50));
    await tester.pump();
    expect(find.text('loading…'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.text('loading…'), findsNothing);
    expect(find.text('CAMERA'), findsOneWidget, reason: 'stored value shown');
    await tester.tap(find.text('CAMERA'));
    await tester.pumpAndSettle();
    expect(menuTexts(tester), ['(none)', ...names]);
    expect(link.calls.where((c) => c.operationName == 'EntityTypeNames'), hasLength(1));
  });

  testWidgets('a failing answer shows the error, the drop-down stays disabled', (tester) async {
    await pump(tester, 'CAMERA', (name, _) => null);
    await tester.pumpAndSettle();
    expect(find.textContaining('Entity types not loaded'), findsOneWidget);
    final field = tester.widget<DropdownButton<String>>(find.byType(DropdownButton<String>).first);
    expect(field.onChanged, isNull);
  });

  testWidgets('a stored name the backend does not list stays visible', (tester) async {
    await pump(tester, 'OLD_ENTITY', answer);
    await tester.pumpAndSettle();
    expect(find.text('OLD_ENTITY'), findsOneWidget);
    await tester.tap(find.text('OLD_ENTITY'));
    await tester.pumpAndSettle();
    expect(menuTexts(tester), ['(none)', ...names, 'OLD_ENTITY']);
  });

  testWidgets('the names are asked once and shared by later panels', (tester) async {
    final link = await pump(tester, 'CAMERA', answer);
    await tester.pumpAndSettle();
    final root = AppConfigNode.fromJson(withFormTrees(tree('BRAND')));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AppConfigDetailPanel(
          key: const ValueKey('second'),
          node: formNode(root), root: root, service: AppConfigService(), onTreeChanged: (_) {},
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('BRAND'), findsOneWidget);
    expect(link.calls.where((c) => c.operationName == 'EntityTypeNames'), hasLength(1));
  });
}
