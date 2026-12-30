import 'package:cyrodracs_frontend/app_config_editor/app_config_editor_view.dart';
import 'package:cyrodracs_frontend/app_config_editor/config_kinds.dart';
import 'package:cyrodracs_frontend/app_config_editor/editor_tree.dart';
import 'package:cyrodracs_frontend/app_config_editor/tree_editor.dart';
import 'package:cyrodracs_frontend/core/rendered.dart';
import 'package:cyrodracs_frontend/models/app_config_node.dart';
import 'package:cyrodracs_frontend/widgets/rendered/rendered_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';
import '../support/finders.dart';
import '../support/form_trees.dart';

/// The tree editor of renderers and forms (renderables.md RN7.3, RN15.16;
/// mock-up mock-1b6; phase 1b-6): the pieces in the tree with the empty
/// slots, the moves the tool row offers, the insert list by slot (forms:
/// Input and Table first, P128 A), every step sent with the session and
/// the version (FD25 A), every renderer's tree editable (since the switch,
/// phase 1b-8; the converted renderers' hint went with the templates in
/// phase 1b-9), a step on an older version greys the editor, and the preview outline (P131 A).
void main() {
  Map<String, dynamic> prop(String name, String typeCode,
          {String java = 'java.lang.String', List<String>? enums, bool required = false, String? valueSet}) =>
      {'name': name, 'typeCode': typeCode, 'javaType': java, 'multiValued': false, 'default': null, 'required': required,
       'valueSet': valueSet, 'enumValues': enums};
  // what a place holds (formDesigner.md DS3.8; phase D2a), as the server's descriptors say
  Map<String, dynamic> rel(String name, List<String> kinds, {bool multiple = false, String? holds}) =>
      {'name': name, 'multiple': multiple, 'ordered': multiple, 'allowedKinds': kinds, 'typeCode': null, 'holds': holds};
  const pieces = ['Text', 'Field', 'Literal', 'Box', 'Group', 'Badge', 'Icon'];
  const layouts = ['HBoxLayout', 'VBoxLayout'];
  final kindsJson = <Map<String, dynamic>>[
    {'code': 'EntityRenderer', 'properties': [prop('entityType', 'EntityRendererEntityType')],
     'relations': [rel('layout', layouts), rel('children', pieces, multiple: true, holds: 'display')]},
    // the required properties as the server's descriptors mark them (BUG-insert, phase 3-7)
    {'code': 'Field', 'properties': [prop('path', 'FieldPath', required: true), prop('role', 'FieldRole', enums: ['title', 'body', 'caption'])],
     'relations': [rel('hints', ['LayoutHints'])]},
    {'code': 'Literal', 'properties': [prop('value', 'LiteralValue')], 'relations': [rel('hints', ['LayoutHints'])]},
    {'code': 'Text', 'properties': [prop('words', 'TextWords', required: true)], 'relations': []},
    {'code': 'Icon', 'properties': [prop('icon', 'IconIcon', required: true, valueSet: 'icon')], 'relations': []},
    {'code': 'Badge', 'properties': [prop('path', 'BadgePath')], 'relations': []},
    {'code': 'Box', 'properties': [], 'relations': [rel('layout', layouts), rel('children', pieces, multiple: true, holds: 'fields')]},
    {'code': 'Group', 'properties': [prop('frame', 'GroupFrame', enums: ['card', 'line', 'none'])],
     'relations': [rel('title', ['GroupTitle']), rel('content', ['GroupContent'])]},
    {'code': 'GroupTitle', 'properties': [], 'relations': [rel('children', pieces, multiple: true, holds: 'display')]},
    {'code': 'GroupContent', 'properties': [], 'relations': [rel('children', pieces, multiple: true, holds: 'fields')]},
    {'code': 'HBoxLayout', 'properties': [prop('gap', 'HBoxLayoutGap')], 'relations': []},
    {'code': 'VBoxLayout', 'properties': [], 'relations': []},
    {'code': 'LayoutHints', 'properties': [], 'relations': []},
    {'code': 'DataForm', 'properties': [prop('entity', 'DataFormEntity')],
     'relations': [rel('title', ['FormTitle']), rel('content', ['FormContent'])]},
    {'code': 'FormTitle', 'properties': [], 'relations': [rel('children', pieces, multiple: true, holds: 'display')]},
    {'code': 'FormContent', 'properties': [],
     'relations': [rel('children', ['DataFormElement', 'Table', ...pieces], multiple: true, holds: 'fields')]},
    {'code': 'DataFormElement', 'properties': [], 'relations': []},
    {'code': 'Table', 'properties': [], 'relations': []},
  ];
  final kinds = ConfigKinds.fromJson(kindsJson);

  Map<String, dynamic> rendererTree() => {
        'v': 1, 'kind': 'EntityRenderer', 'id': 50, 'code': 'card', 'entityType': 'Event',
        'layout': {'kind': 'HBoxLayout', 'id': 51, 'code': 'card_layout'},
        'children': [
          {'kind': 'Field', 'id': 52, 'code': 'title', 'path': 'title', 'ids': {'path': 60}},
          {'kind': 'Box', 'id': 53, 'code': 'box', 'children': [
            {'kind': 'Literal', 'id': 54, 'code': 'sep', 'value': ' · '},
          ]},
          {'kind': 'Field', 'id': 55, 'code': 'city', 'path': 'city'},
          {'kind': 'Group', 'id': 56, 'code': 'organiser', 'content': {
            'kind': 'GroupContent', 'id': 57, 'code': 'organiser_content', 'children': [
              {'kind': 'Field', 'id': 58, 'code': 'name', 'path': 'organiser.name'},
            ]}},
        ],
      };

  Map<String, dynamic> appConfig({String version = 's:1'}) => {
        'id': 1,
        'code': 'appConfig',
        'version': version,
        'dataForms': [
          {
            'id': 10, 'code': 'eventForm', 'entity': 'Event', 'label': 'Event',
            'tree': {
              'v': 1, 'kind': 'DataForm', 'id': 10, 'code': 'eventForm', 'entity': 'Event',
              'content': {'kind': 'FormContent', 'id': 11, 'code': 'eventForm_content', 'children': [
                {'kind': 'DataFormElement', 'id': 12, 'code': 'name'},
                {'kind': 'Literal', 'id': 13, 'code': 'note', 'value': 'hi'},
              ]},
            },
            'elements': [
              {'id': 12, 'code': 'name', 'type': 'TEXT', 'dataBinding': 'name'},
            ],
          },
        ],
        'entityProviders': [],
        'entityRenderers': [
          {'id': 50, 'code': 'card', 'entityType': 'Event', 'hasTree': true, 'tree': rendererTree()},
        ],
        'expressions': [],
        'viewTree': [],
      };

  AppConfigNode collection(AppConfigNode root, String label) =>
      root.children.firstWhere((c) => c.isCollection && c.label == label);

  group('the editor tree', () {
    test('a renderer shows its layout, pieces and the empty title slot of a group', () {
      final tree = editorTree(AppConfigNode.fromJson(withFormTrees(appConfig())), kinds);
      final card = collection(tree, 'entityRenderers').children.single;
      expect(card.children.map((c) => c.label), ['card_layout', 'title', 'box', 'city', 'organiser']);
      final organiser = card.children.last as EditorNode;
      expect(organiser.children.map((c) => c.label), ['organiser_title', 'organiser_content']);
      final title = organiser.children.first as EditorNode;
      expect(title.isEmptySlot, isTrue);
      expect(title.emptySlot, 'title');
      expect(title.slotOwnerId, 56);
      expect((card.children[1] as EditorNode).stores('path'), isTrue);
      expect(organiser.owner.readOnly, isFalse);
    });

    test('a tree form shows its content slot with the Input of today and the other pieces', () {
      final tree = editorTree(AppConfigNode.fromJson(withFormTrees(appConfig())), kinds);
      final form = collection(tree, 'dataForms').children.single;
      expect(form.children.map((c) => c.label), ['eventForm_title', 'eventForm_content']);
      final content = form.children.last;
      final input = content.children.first;
      expect(input, isNot(isA<EditorNode>()), reason: 'the Input keeps its node and its panel');
      expect(input.typeCode, 'DataFormElement');
      expect(content.children.last, isA<EditorNode>());
    });

    test('a renderer\'s tree is edited in the tree (1b-8)', () {
      final tree = editorTree(AppConfigNode.fromJson(withFormTrees(appConfig())), kinds);
      final card = collection(tree, 'entityRenderers').children.single;
      expect((card.children[1] as EditorNode).owner.readOnly, isFalse);
    });
  });

  group('moves and inserts', () {
    TreePlace place(List<int> path) {
      final tree = editorTree(AppConfigNode.fromJson(withFormTrees(appConfig())), kinds);
      final nodes = <AppConfigNode>[tree];
      for (final i in [tree.children.indexOf(collection(tree, 'entityRenderers')), 0, ...path]) {
        nodes.add(nodes.last.children[i]);
      }
      return TreePlace(nodes, kinds);
    }

    test('up and down count the pieces only; into the box above; out of a group content slot', () {
      final city = place([3]);
      expect(city.move('up'), (parentId: 50, slot: null, position: 1, step: 'move city up'));
      expect(city.move('down'), (parentId: 50, slot: null, position: 3, step: 'move city down'));
      expect(city.move('in'), (parentId: 53, slot: null, position: null, step: 'move city into box'));
      expect(city.move('out'), isNull, reason: 'already at the top');
      final title = place([1]);
      expect(title.move('up'), isNull);
      expect(title.move('in'), isNull);
      final organiser = place([4]);
      expect(organiser.move('down'), isNull);
      final name = place([4, 1, 0]);
      expect(name.move('out'), (parentId: 50, slot: null, position: 4, step: 'move name out of organiser'));
      final sep = place([2, 0]);
      expect(sep.move('out'), (parentId: 50, slot: null, position: 2, step: 'move sep out of box'));
      expect(place([0]).move('up'), isNull, reason: 'a layout does not move');
    });

    test('a renderer without a tree takes its first piece (1b-9: no template any more)', () {
      final json = withFormTrees(appConfig());
      (json['entityRenderers'] as List).add({'id': 60, 'code': 'fresh', 'entityType': 'Event', 'hasTree': false});
      final tree = editorTree(AppConfigNode.fromJson(json), kinds);
      final renderers = collection(tree, 'entityRenderers');
      final fresh = renderers.children.firstWhere((r) => r.label == 'fresh');
      final target = TreePlace([tree, renderers, fresh], kinds).insertTarget;
      expect((target?.parentId, target?.position, target?.parentKind), (60, null, 'EntityRenderer'));
    });

    test('an insert goes after the selected piece, into a box, or into an empty slot', () {
      expect(place([1]).insertTarget?.parentId, 50);
      expect(place([1]).insertTarget?.position, 1);
      expect(place([2]).insertTarget?.parentId, 53);
      expect(place([2]).insertTarget?.position, isNull);
      final slot = place([4, 0]).insertTarget!;
      expect((slot.parentId, slot.slot, slot.parentKind), (56, 'title', 'GroupTitle'));
    });

    test('the insert list: forms first offer Input and Table, then the other pieces', () {
      final form = insertKinds(kinds, 'FormContent', form: true);
      expect(form.first.$1, 'Form fields');
      expect(form.first.$2, ['DataFormElement', 'Table']);
      expect(form[1].$1, formPiecesGroup);
      expect(form[1].$2, containsAll(['Field', 'Literal', 'Group']));
      final renderer = insertKinds(kinds, 'EntityRenderer', form: false);
      expect(renderer.first.$1, 'Words');
      expect(renderer.first.$2, ['Field', 'Text', 'Literal']);
      expect(renderer.expand((g) => g.$2), isNot(contains('DataFormElement')));
    });

    test('the insert list of a form offers Tabs where fields stand and Tab only in a Tabs (phase 3-9)', () {
      final withTabs = ConfigKinds.fromJson([
        {'code': 'FormContent', 'properties': [],
         'relations': [rel('children', ['DataFormElement', 'Table', 'Tabs', 'Tab', 'Box'], multiple: true, holds: 'fields')]},
        {'code': 'Tabs', 'properties': [], 'relations': [rel('children', ['Tab'], multiple: true, holds: 'tabs')]},
        {'code': 'Tab', 'properties': [], 'relations': [rel('content', ['TabContent'])]},
        {'code': 'TabContent', 'properties': [],
         'relations': [rel('children', ['DataFormElement', 'Table', 'Tabs', 'Tab', 'Box'], multiple: true, holds: 'fields')]},
      ]);
      final content = insertKinds(withTabs, 'FormContent', form: true);
      expect(content.map((g) => g.$1), ['Form fields', 'Tabs', formPiecesGroup]);
      expect(content[1].$2, ['Tabs'], reason: 'no Tab outside a Tabs');
      final inTabs = insertKinds(withTabs, 'Tabs', form: true);
      expect(inTabs.map((g) => g.$1), ['Tabs']);
      expect(inTabs.first.$2, ['Tab']);
      expect(insertKinds(withTabs, 'TabContent', form: true)[1].$2, ['Tabs']);
      expect(insertKinds(withTabs, 'FormContent', form: false).expand((g) => g.$2), isNot(contains('Tabs')),
          reason: 'a renderer never offers them');
    });

    test('the insert list of a form offers a Wizard in the content slot and Step only in a Wizard (phase 3-11)', () {
      final withWizard = ConfigKinds.fromJson([
        {'code': 'FormContent', 'properties': [],
         'relations': [rel('children', ['DataFormElement', 'Wizard', 'Step', 'Box'], multiple: true, holds: 'fields')]},
        {'code': 'Wizard', 'properties': [], 'relations': [rel('children', ['Step'], multiple: true, holds: 'steps')]},
        {'code': 'Step', 'properties': [], 'relations': [rel('content', ['StepContent'])]},
        {'code': 'StepContent', 'properties': [],
         'relations': [rel('children', ['DataFormElement', 'Wizard', 'Step', 'Box'], multiple: true, holds: 'fields')]},
      ]);
      final content = insertKinds(withWizard, 'FormContent', form: true);
      expect(content.map((g) => g.$1), ['Form fields', 'Wizard', formPiecesGroup]);
      expect(content[1].$2, ['Wizard'], reason: 'no Step outside a Wizard');
      final inWizard = insertKinds(withWizard, 'Wizard', form: true);
      expect(inWizard.map((g) => g.$1), ['Wizard']);
      expect(inWizard.first.$2, ['Step']);
      expect(insertKinds(withWizard, 'StepContent', form: true).map((g) => g.$1), ['Form fields', formPiecesGroup],
          reason: 'no Wizard inside a step: a wizard is its own form');
      expect(insertKinds(withWizard, 'FormContent', form: false).expand((g) => g.$2), isNot(contains('Wizard')),
          reason: 'a renderer never offers them');
    });

    test('suggested codes are new in the renderer', () {
      expect(suggestCode('Field', {'field1', 'field2'}), 'field3');
      expect(suggestCode('DataFormElement', {}), 'input1');
      expect(suggestCopy('city', {'city2'}), 'city3');
    });
  });

  group('the editor', () {
    late FakeLink link;
    late Map<String, dynamic> answer;
    Map<String, dynamic>? moveAnswer;

    Future<void> pump(WidgetTester tester) async {
      answer = appConfig();
      link = installFakeGraphQl((name, vars) => switch (name) {
            'AppConfigFields' => {'appConfig': withFormTrees(answer)},
            'ConfigKinds' => {'configKinds': kindsJson},
            'EditSession' => {
                'configEditSession': {'copyTakenAt': '2026-12-29 10:00', 'undoSteps': ['move city up'], 'redoSteps': []}
              },
            'MoveNode' => moveAnswer ?? {'moveConfigNode': appConfig(version: 's:2')},
            'EntityTypeNames' => {'entityTypeNames': ['Event']},
            'RenderList' => {'renderList': {'totalCount': 0, 'page': 0, 'pageSize': 50, 'items': []}},
            _ => null,
          });
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: AppConfigEditorView())));
      await tester.pumpAndSettle();
    }

    Future<void> open(WidgetTester tester, String label) async {
      await tester.tap(find.text(label).first, warnIfMissed: false);
      // the row waits for a double tap before it takes a single one
      await tester.pump(const Duration(milliseconds: 400));
    }

    Future<void> expandRow(WidgetTester tester, String label) async {
      await open(tester, label);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
    }

    Future<void> openCity(WidgetTester tester) async {
      await expandRow(tester, 'appConfig');
      await expandRow(tester, 'entityRenderers');
      await expandRow(tester, 'card');
      await open(tester, 'city');
    }

    IconButton tool(WidgetTester tester, String id) => tester.widget<IconButton>(
        find.descendant(of: byTestId('treeEditor.$id'), matching: find.byType(IconButton)));

    testWidgets('Alt+↑ moves the piece as one step with the session and the version', (tester) async {
      await pump(tester);
      await openCity(tester);
      expect(tool(tester, 'up').onPressed, isNotNull);
      expect(tool(tester, 'out').onPressed, isNull);
      expect(tool(tester, 'undo').tooltip, 'Undo: move city up');

      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();

      final move = link.calls.singleWhere((c) => c.operationName == 'MoveNode');
      expect(move.variables['id'], 55);
      expect(move.variables['parentId'], 50);
      expect(move.variables['position'], 1);
      final edit = move.variables['edit'] as Map;
      expect(edit['version'], 's:1');
      expect(edit['step'], 'move city up');
      expect(edit['session'], startsWith('cfg-'));
      expect(find.textContaining('saved · checked'), findsOneWidget);
    });

    // BUG-insert (decided A, phase 3-7): the insert dialog asks for the chosen
    // kind's required values and sends them with the insert (the server refuses
    // an insert without them: MISSING_REQUIRED)
    for (final (kind, field, value, sent) in [
      ('Text', 'words', 'Hello', {'typeCode': 'TextWords', 'code': 'Hello', 'enumValue': null}),
      ('Field', 'path', 'venue.name', {'typeCode': 'FieldPath', 'code': 'venue.name', 'enumValue': null}),
      ('Icon', 'icon', 'place', {'typeCode': 'IconIcon', 'code': null, 'enumValue': 'place'}),
    ]) {
      testWidgets('inserting a $kind asks for its required $field and sends it', (tester) async {
        await pump(tester);
        await openCity(tester);
        await tester.tap(byTestId('treeEditor.insert'));
        await tester.pumpAndSettle();
        await tester.tap(byTestId('treeEditor.insert.kind.$kind'));
        await tester.pumpAndSettle();
        final ok = byTestId('treeEditor.insert.ok');
        FilledButton okButton() => tester.widget<FilledButton>(find.descendant(of: ok, matching: find.byType(FilledButton)));
        expect(byTestId('treeEditor.insert.value.$field'), findsOneWidget);
        expect(okButton().onPressed, isNull, reason: 'the required value is missing');
        expect(find.text('$field is required'), findsOneWidget);
        if (kind == 'Icon') {
          await tester.tap(byTestId('treeEditor.insert.value.icon'));
          await tester.pumpAndSettle();
          await tester.tap(find.text(value).last);
          await tester.pumpAndSettle();
        } else {
          await tester.enterText(
              find.descendant(of: byTestId('treeEditor.insert.value.$field'), matching: find.byType(TextField)), value);
          await tester.pump();
        }
        expect(okButton().onPressed, isNotNull);
        await tester.tap(ok);
        await tester.pumpAndSettle();
        final insert = link.calls.singleWhere((c) => c.operationName == 'InsertNode');
        final input = insert.variables['input'] as Map;
        expect(input['typeCode'], kind);
        expect(input['parentId'], 50);
        expect(input['values'], [sent]);
      });
    }

    testWidgets('a step on an older version greys the editor until a reload', (tester) async {
      moveAnswer = {
        '__errors': [
          {'message': 'The configuration was changed elsewhere', 'extensions': {'reason': 'VERSION_CONFLICT'}}
        ]
      };
      addTearDown(() => moveAnswer = null);
      await pump(tester);
      await openCity(tester);
      await tester.tap(byTestId('treeEditor.up'));
      await tester.pumpAndSettle();
      expect(byTestId('treeEditor.conflict'), findsOneWidget);
      expect(find.textContaining('not saved: changed elsewhere'), findsOneWidget);
      expect(tool(tester, 'up').onPressed, isNull);
    });

    testWidgets('a renderer\'s tree takes steps (1b-8, P123 A)', (tester) async {
      await pump(tester);
      await openCity(tester);
      expect(tool(tester, 'delete').onPressed, isNotNull);
      expect(tool(tester, 'insert').onPressed, isNotNull);
      expect(find.byIcon(Icons.lock), findsNothing);
    });

    testWidgets('the property panel lists the kind\'s properties and saves the changed ones', (tester) async {
      await pump(tester);
      await openCity(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(byTestId('pieceEditor.prop.path'), findsOneWidget);
      expect(byTestId('pieceEditor.prop.role'), findsOneWidget);
      await tester.enterText(find.descendant(of: byTestId('pieceEditor.prop.path'), matching: find.byType(TextField)), 'town');
      await tester.pump();
      await tester.tap(byTestId('pieceEditor.save'));
      await tester.pumpAndSettle();
      final save = link.calls.singleWhere((c) => c.operationName == 'SetChildValues');
      final input = save.variables['input'] as Map;
      expect(input['id'], 55);
      expect(input['values'], [
        {'typeCode': 'FieldPath', 'code': 'town', 'enumValue': null}
      ]);
      expect((save.variables['edit'] as Map)['step'], 'change city');
    });
  });

  testWidgets('the preview outlines the nodes of the selected piece', (tester) async {
    final value = RenderedValue.fromJson({
      'plain': 'Jazz · Bern',
      'filled': {
        'v': 1,
        'kind': 'EntityRenderer',
        'children': [
          {'kind': 'run', 'spans': [{'text': 'Jazz', 'pieces': ['title']}]},
          {'kind': 'Badge', 'code': 'city', 'tone': 'SUCCESS', 'pieces': ['city'], 'children': ['Bern']},
        ],
      },
    });
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: RenderedView(value, context: RenderContext.page, highlight: 'city'))));
    expect(find.byKey(const ValueKey('rendered.highlight')), findsOneWidget);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: RenderedView(value, context: RenderContext.page))));
    expect(find.byKey(const ValueKey('rendered.highlight')), findsNothing);
  });
}
