import 'package:cyrodracs_frontend/app_config_editor/app_config_detail_panel.dart';
import 'package:cyrodracs_frontend/app_config_editor/app_config_service.dart';
import 'package:cyrodracs_frontend/app_config_editor/config_node_data_source.dart';
import 'package:cyrodracs_frontend/basic/form_renderer_view.dart';
import 'package:cyrodracs_frontend/models/app_config_node.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';
import '../support/finders.dart';

/// The proof of config forms in code (widgetLibrary.md WG6, phase WB5b):
/// the sort field is drawn by the form renderer from its coded
/// description through a ConfigNodeDataSource; the other node types keep
/// the hand-built panel. Fields, words and save calls: config_sort_field_test.
void main() {
  Map<String, dynamic> tree({String direction = 'ASC'}) => {
        'id': 1,
        'code': 'appConfig',
        'dataForms': [],
        'entityProviders': [
          {
            'id': 40, 'code': 'allContacts', 'entityType': 'CONTACT',
            'sortFields': [
              {'id': 41, 'code': 'sortByName', 'field': 'name', 'direction': direction},
            ],
          },
        ],
        'entityRenderers': [],
        'expressions': [],
        'viewTree': [
          {'id': 20, 'code': 'contacts', 'type': 'STATIC_PAGE', 'label': 'Contacts', 'content': 'Hi',
            'tableColumns': [], 'children': []},
        ],
      };

  AppConfigNode find_(AppConfigNode root, String code) {
    AppConfigNode? hit;
    void walk(AppConfigNode n) {
      if (hit != null) return;
      if (n.isInstance && n.label == code) {
        hit = n;
        return;
      }
      n.children.forEach(walk);
    }
    walk(root);
    return hit!;
  }

  FakeLink install({List<Map<String, dynamic>> issues = const [], bool listFails = false}) =>
      installFakeGraphQl((name, vars) => switch (name) {
            'SetChildValues' => {'setAppConfigChildValues': tree(direction: 'DESC')},
            'BindingProposals' => {
                'bindingProposals': {'entityLabel': 'Contact', 'completions': []},
              },
            'ProviderList' when !listFails => {
                'providerList': {
                  'totalCount': 2, 'formFiltered': false,
                  'items': [
                    {'id': null, 'code': 'ASC', 'label': 'ASC'},
                    {'id': null, 'code': 'DESC', 'label': 'DESC'},
                  ],
                },
              },
            'ConfigIssues' => {'configIssues': issues},
            _ => null,
          });

  Future<void> pump(WidgetTester tester, AppConfigNode node, AppConfigNode root,
      {ConfigFormControllers? forms}) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AppConfigDetailPanel(
            // the editor keys the panel by the node shown
            key: ValueKey(node.label),
            node: node, root: root, service: AppConfigService(), onTreeChanged: (_) {}, configForms: forms),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('the sort field is the coded form cyConfig_sortField; a view keeps the panel', (tester) async {
    final link = install();
    final root = AppConfigNode.fromJson(tree());
    await pump(tester, find_(root, 'sortByName'), root);
    final view = tester.widget<FormRendererView>(find.byType(FormRendererView));
    expect(view.form.code, 'cyConfig_sortField');
    for (final key in ['code', 'field', 'direction']) {
      expect(byTestId('field.cyConfig_sortField.$key'), findsOneWidget);
    }
    expect(byTestId('form.cyConfig_sortField.save'), findsOneWidget);
    // Its first evaluation answered: the marker shows a finished check
    expect(
        find.byWidgetPredicate((w) =>
            w is Semantics && (w.properties.identifier ?? '').startsWith('form.cyConfig_sortField.checked.')),
        findsOneWidget);
    // The direction's list asked by name, the node's problems from the checker
    final list = link.calls.singleWhere((c) => c.operationName == 'ProviderList');
    expect(list.variables['input'], {'provider': 'cy:enumValues:SortDirection', 'renderer': 'code', 'page': 0, 'size': 50});
    expect(link.calls.where((c) => c.operationName == 'ConfigIssues'), hasLength(1));

    final viewNode = find_(root, 'contacts');
    await pump(tester, viewNode, root);
    expect(find.byType(FormRendererView), findsNothing);
    expect(find.text('ViewNode'), findsOneWidget);
  });

  testWidgets('a problem of the node shows under its field and does not block Save', (tester) async {
    final link = install(issues: [
      {'code': 'UNKNOWN_ATTRIBUTE', 'severity': 'WARNING', 'nodeId': 41,
        'message': "Provider 'allContacts', sort field: no attribute 'name'"},
      {'code': 'UNKNOWN_ATTRIBUTE', 'severity': 'WARNING', 'nodeId': 99, 'message': 'another node'},
    ]);
    final root = AppConfigNode.fromJson(tree());
    await pump(tester, find_(root, 'sortByName'), root);
    expect(find.text("Provider 'allContacts', sort field: no attribute 'name'"), findsOneWidget);
    expect(find.text('another node'), findsNothing);

    await tester.tap(find.text('ASC'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DESC').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(link.calls.where((c) => c.operationName == 'SetChildValues'), hasLength(1));
  });

  testWidgets('a list that cannot be loaded says so (no quiet fallback)', (tester) async {
    install(listFails: true);
    final root = AppConfigNode.fromJson(tree());
    await pump(tester, find_(root, 'sortByName'), root);
    expect(find.text('Options could not be loaded, try again'), findsOneWidget);
  });

  testWidgets('a refused save shows the server\'s error above the buttons', (tester) async {
    installFakeGraphQl((name, vars) => switch (name) {
          'ProviderList' => {
              'providerList': {'totalCount': 1, 'formFiltered': false, 'items': [{'id': null, 'code': 'ASC', 'label': 'ASC'}, {'id': null, 'code': 'DESC', 'label': 'DESC'}]},
            },
          'ConfigIssues' => {'configIssues': []},
          _ => null, // SetChildValues: no data
        });
    final root = AppConfigNode.fromJson(tree());
    await pump(tester, find_(root, 'sortByName'), root);
    await tester.enterText(find.widgetWithText(TextField, 'sortByName'), 'other');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(byTestId('form.cyConfig_sortField.result'), findsOneWidget);
    expect(find.textContaining('Saved entity'), findsNothing);
  });

  testWidgets('one controller per node id across tree reloads (WG4.5)', (tester) async {
    install();
    AppConfigNode? current = AppConfigNode.fromJson(tree());
    final forms = ConfigFormControllers(
        root: () => current, service: AppConfigService(), onTreeChanged: (t) => current = t);
    await pump(tester, find_(current!, 'sortByName'), current!, forms: forms);
    final first = forms.controllers[41];
    expect(first, isNotNull);

    await tester.tap(find.text('ASC'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DESC').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find_(current!, 'sortByName').typeValue, 'DESC', reason: 'the editor got the new tree');

    // The node shown again from the new tree: the same controller, the stored values
    await tester.pumpWidget(const SizedBox());
    await pump(tester, find_(current!, 'sortByName'), current!, forms: forms);
    expect(identical(forms.controllers[41], first), isTrue);
    expect(first!.record['direction'], 'DESC');
    expect(find.text('DESC'), findsOneWidget);
    forms.dispose();
  });
}
