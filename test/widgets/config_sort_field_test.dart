import 'package:cyrodracs_frontend/app_config_editor/app_config_detail_panel.dart';
import 'package:cyrodracs_frontend/app_config_editor/app_config_service.dart';
import 'package:cyrodracs_frontend/models/app_config_node.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';

/// The config editor's sort field (an entity provider's SortField): its
/// fields, words and save calls. Written on the hand-built panel before
/// the sort field was drawn from a coded description (widgetLibrary.md
/// WG6, phase WB5b); the coded form passes it unchanged.
void main() {
  final tree = {
    'id': 1,
    'code': 'appConfig',
    'dataForms': [],
    'entityProviders': [
      {
        'id': 40, 'code': 'allContacts', 'entityType': 'CONTACT',
        'sortFields': [
          {'id': 41, 'code': 'sortByName', 'field': 'name', 'direction': 'ASC'},
          {'id': 42, 'code': 'sortByCity', 'field': 'city', 'direction': null},
        ],
      },
    ],
    'entityRenderers': [],
    'expressions': [],
    'viewTree': [],
  };

  AppConfigNode findNode(AppConfigNode root, String code) {
    AppConfigNode? hit;
    void walk(AppConfigNode n) {
      if (hit != null) return;
      if (n.isInstance && n.typeCode == 'SortField' && n.label == code) {
        hit = n;
        return;
      }
      n.children.forEach(walk);
    }
    walk(root);
    return hit!;
  }

  Future<FakeLink> pump(WidgetTester tester, String code, {List<AppConfigNode>? changed}) async {
    final link = installFakeGraphQl((name, vars) => switch (name) {
          'SetChildValues' => {'setAppConfigChildValues': tree},
          'BindingProposals' => {
              'bindingProposals': {
                'entityLabel': 'Contact',
                'completions': [
                  {'segment': 'name', 'javaType': 'String', 'leaf': true,
                    'suggestedElementType': null, 'referencedEntityType': null},
                  {'segment': 'lastName', 'javaType': 'String', 'leaf': true,
                    'suggestedElementType': null, 'referencedEntityType': null},
                  {'segment': 'nationality', 'javaType': 'Country', 'leaf': false,
                    'suggestedElementType': 'ENTITY_SELECT', 'referencedEntityType': 'COUNTRY'},
                ],
              },
            },
          'ProviderList' => {
              'providerList': {
                'totalCount': 2, 'formFiltered': false,
                'items': [
                  {'id': null, 'code': 'ASC', 'label': 'ASC'},
                  {'id': null, 'code': 'DESC', 'label': 'DESC'},
                ],
              },
            },
          'ConfigIssues' => {'configIssues': []},
          _ => null,
        });
    final root = AppConfigNode.fromJson(tree);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AppConfigDetailPanel(
          node: findNode(root, code), root: root, service: AppConfigService(),
          onTreeChanged: (t) => changed?.add(t),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    return link;
  }

  Finder textField(String label) =>
      find.ancestor(of: find.text(label), matching: find.byType(TextField)).first;

  Future<void> save(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows its type, code, field, direction and the buttons', (tester) async {
    await pump(tester, 'sortByName');
    expect(find.text('SortField'), findsOneWidget);
    expect(find.text('Code'), findsOneWidget);
    expect(find.text('Field (dot-path)'), findsOneWidget);
    expect(find.text('Direction'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'sortByName'), findsOneWidget);
    expect(tester.widget<TextField>(textField('Field (dot-path)')).controller!.text, 'name');
    expect(find.text('ASC'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    // The completions of the provider's entity, under the field
    expect(find.text('Contact.'), findsOneWidget);
    expect(find.text('lastName'), findsOneWidget);
    expect(find.text('String'), findsNWidgets(2));
    expect(find.text('nationality'), findsNothing, reason: 'the list follows the field\'s text');
  });

  testWidgets('a direction without value shows ASC and saves it', (tester) async {
    final link = await pump(tester, 'sortByCity');
    expect(find.text('ASC'), findsOneWidget);
    await save(tester);
    final call = link.calls.singleWhere((c) => c.operationName == 'SetChildValues');
    expect(call.variables['input'], {
      'id': 42,
      'values': [
        {'typeCode': 'SortDirection', 'code': 'sortByCity_dir', 'enumValue': 'ASC'},
      ],
    });
  });

  testWidgets('the direction offers ASC and DESC only, and saves the change', (tester) async {
    final changed = <AppConfigNode>[];
    final link = await pump(tester, 'sortByName', changed: changed);
    await tester.tap(find.text('ASC'));
    await tester.pumpAndSettle();
    expect(find.text('(none)'), findsNothing);
    expect(find.text('DESC'), findsWidgets);
    await tester.tap(find.text('DESC').last);
    await tester.pumpAndSettle();
    await save(tester);
    final call = link.calls.singleWhere((c) => c.operationName == 'SetChildValues');
    expect(call.variables['input'], {
      'id': 41,
      'values': [
        {'typeCode': 'SortDirection', 'code': 'sortByName_dir', 'enumValue': 'DESC'},
      ],
    });
    expect(changed, hasLength(1), reason: 'the editor gets the new tree');
  });

  testWidgets('a new code and field: the code renames, the field is sent', (tester) async {
    final link = await pump(tester, 'sortByName');
    await tester.enterText(find.widgetWithText(TextField, 'sortByName'), 'byLastName');
    await tester.enterText(textField('Field (dot-path)'), 'lastName');
    await tester.pumpAndSettle();
    await save(tester);
    final call = link.calls.singleWhere((c) => c.operationName == 'SetChildValues');
    expect(call.variables['input'], {
      'id': 41,
      'code': 'byLastName',
      'values': [
        {'typeCode': 'SortFieldField', 'code': 'lastName', 'enumValue': null},
      ],
    });
  });

  testWidgets('a picked completion fills the field; an emptied field is sent as null', (tester) async {
    final link = await pump(tester, 'sortByName');
    await tester.enterText(textField('Field (dot-path)'), 'last');
    await tester.pumpAndSettle();
    expect(find.text('name'), findsNothing, reason: 'the list follows the typed text');
    await tester.tap(find.text('lastName'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(textField('Field (dot-path)')).controller!.text, 'lastName');
    await tester.enterText(textField('Field (dot-path)'), '');
    await tester.pumpAndSettle();
    await save(tester);
    final call = link.calls.singleWhere((c) => c.operationName == 'SetChildValues');
    expect(call.variables['input'], {
      'id': 41,
      'values': [
        {'typeCode': 'SortFieldField', 'code': null, 'enumValue': null},
      ],
    });
  });

  testWidgets('an empty code is refused with its message, nothing is sent', (tester) async {
    final link = await pump(tester, 'sortByName');
    await tester.enterText(find.widgetWithText(TextField, 'sortByName'), '');
    await tester.pumpAndSettle();
    await save(tester);
    expect(find.text('Code must not be empty.'), findsOneWidget);
    expect(link.calls.where((c) => c.operationName == 'SetChildValues'), isEmpty);
  });

  testWidgets('nothing changed: Save sends nothing', (tester) async {
    final link = await pump(tester, 'sortByName');
    await save(tester);
    expect(link.calls.where((c) => c.operationName == 'SetChildValues'), isEmpty);
  });
}
