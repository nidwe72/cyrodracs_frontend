import 'dart:convert';
import 'dart:io';

import 'package:cyrodracs_frontend/app_config_editor/app_config_editor_view.dart';
import 'package:cyrodracs_frontend/app_config_editor/app_config_service.dart';
import 'package:cyrodracs_frontend/app_config_editor/designer/designer_model.dart';
import 'package:cyrodracs_frontend/basic/form_renderer_view.dart';
import 'package:cyrodracs_frontend/models/app_config_node.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';
import '../support/finders.dart';

/// The form designer (formDesigner.md DS3, DS4, DS5.4; parley FD29 A, FD30 A,
/// FD31 B, FD33 A, FD34 B; phase D1b) on the demo's forms
/// (`test/fixtures/demo_forms.json`): the Tree / Designer switch, the canvas
/// with the selection shared with the tree, the Fields tab with ✓ / ▸ and
/// pick-and-click add, a Table from a reverse link in one step, delete with
/// "who uses it", the leave dialog Save / Discard / Stay in both modes, the
/// first undo of a step on another form opening it, the Preview with its
/// record picker, and the banner of a form nothing opens.
void main() {
  final fixture = _flatContactForm((jsonDecode(File('test/fixtures/demo_forms.json').readAsStringSync()) as Map)['appConfig']
      as Map<String, dynamic>);
  final source = jsonEncode(fixture);
  Set<String> refs(String key) => {for (final m in RegExp('"$key": "(\\w+)"').allMatches(source)) m[1]!};

  Map<String, dynamic> prop(String name, String typeCode, {bool required = false, List<String>? enums}) =>
      {'name': name, 'typeCode': typeCode, 'javaType': 'java.lang.String', 'multiValued': false, 'default': null,
       'required': required, 'valueSet': null, 'enumValues': enums};
  Map<String, dynamic> rel(String name, List<String> kinds, {bool multiple = false}) =>
      {'name': name, 'multiple': multiple, 'ordered': multiple, 'allowedKinds': kinds, 'typeCode': null};
  final kindsJson = <Map<String, dynamic>>[
    {'code': 'DataForm', 'properties': [prop('entity', 'DataFormEntityType')],
     'relations': [rel('title', ['FormTitle']), rel('content', ['FormContent'])]},
    {'code': 'FormTitle', 'properties': [], 'relations': [rel('children', ['Text'], multiple: true)]},
    {'code': 'FormContent', 'properties': [],
     'relations': [rel('children', ['DataFormElement', 'Table', 'Group', 'Text', 'Field', 'Action'], multiple: true)]},
    {'code': 'DataFormElement', 'properties': [], 'relations': []},
    {'code': 'Table', 'properties': [], 'relations': []},
    {'code': 'Group', 'properties': [], 'relations': [rel('content', ['GroupContent'])]},
    {'code': 'GroupContent', 'properties': [], 'relations': [rel('children', ['DataFormElement', 'Table', 'Text'], multiple: true)]},
    // the required properties as the server's descriptors mark them (BUG-insert, phase 3-7)
    {'code': 'Text', 'properties': [prop('words', 'TextWords', required: true)], 'relations': []},
    {'code': 'Field', 'properties': [prop('path', 'FieldPath', required: true)], 'relations': []},
    {'code': 'Action', 'properties': [prop('type', 'ActionType', required: true, enums: ['SAVE', 'DELETE'])], 'relations': []},
  ];

  /// The fixture as the configuration query answers it, with the providers,
  /// renderers and expressions its forms name (else they would be red).
  Map<String, dynamic> config({String version = 'v:1', List<Map<String, dynamic>> extraOverview = const []}) {
    final c = jsonDecode(source) as Map<String, dynamic>;
    c['version'] = version;
    if (extraOverview.isNotEmpty) {
      final f = (c['dataForms'] as List).firstWhere((f) => f['code'] == 'contactOverviewForm');
      (f['tree']['content']['children'] as List).addAll(extraOverview);
    }
    var id = 90000;
    c['entityProviders'] = [for (final p in refs('entityProviderRef')) {'id': id++, 'code': p, 'entityType': 'CONTACT'}];
    c['entityRenderers'] = [for (final r in refs('entityRendererRef')) {'id': id++, 'code': r, 'entityType': 'CONTACT'}];
    c['expressions'] = [
      for (final e in refs('expressionRef'))
        {'id': id++, 'code': e, 'type': 'INJECTABLE_SNIPPET', 'baseClass': 'BOOLEAN_VALUE', 'expression': 'return true;'}
    ];
    c['viewNodes'] = [];
    return c;
  }

  late FakeLink link;
  late List<String> undoSteps;
  late List<Map<String, dynamic>> formUses;

  Map<String, dynamic> completion(String segment, {bool bound = false, String? editor, String? label}) => {
        'segment': segment, 'javaType': 'java.lang.String', 'leaf': true, 'suggestedElementType': editor,
        'referencedEntityType': null, 'bound': bound, 'suggestedLabel': label,
      };

  Future<void> pump(WidgetTester tester) async {
    undoSteps = [];
    formUses = [
      {'code': 'contactOverviewForm', 'kind': 'FORM', 'holderId': 3001, 'holderCode': 'overview', 'holderType': 'ViewNode',
       'ownerId': 3001, 'ownerCode': 'overview', 'ownerType': 'ViewNode', 'cleanedUp': false},
    ];
    link = installFakeGraphQl((name, vars) {
      switch (name) {
        case 'AppConfigFields':
          return {'appConfig': config()};
        case 'ConfigKinds':
          return {'configKinds': kindsJson};
        case 'EditSession':
          return {'configEditSession': {'copyTakenAt': '2026-12-29 10:00', 'undoSteps': undoSteps, 'redoSteps': []}};
        case 'ConfigIssues':
          return {'configIssues': [
            {'code': 'X', 'severity': 'WARNING', 'nodeId': 1663, 'message': 'name: something to look at'}
          ]};
        case 'FormBindingProposals':
          return {'bindingProposals': {
            'entityLabel': 'Contact',
            'completions': [
              completion('website', bound: true, editor: 'INPUT_STRING', label: 'Website'),
              completion('email', editor: 'INPUT_EMAIL', label: 'Email'),
              completion('foundedYear', editor: 'YEAR_PICKER', label: 'Founded year'),
            ],
            'reverseLinks': [
              {'suggestedCode': 'addresses', 'entityType': 'ADDRESS', 'entityLabel': 'Address', 'linkField': 'contact',
               'forms': ['addressForm'], 'suggestedForm': 'addressForm',
               'suggestedColumns': ['type', 'street', 'postalCode', 'city'], 'bound': false},
            ],
          }};
        case 'ConfigUses':
          if (vars['formId'] != null) {
            return {'configUses': [
              for (final h in ['firstName', 'lastName'])
                {'code': 'kind', 'kind': 'RELOAD', 'holderCode': h, 'holderType': 'DataFormElement',
                 'ownerCode': 'contactForm', 'ownerType': 'DataForm', 'cleanedUp': true},
            ]};
          }
          return {'configUses': vars['code'] == 'contactOverviewForm' ? formUses : <Map<String, dynamic>>[]};
        case 'Records':
          return {'records': {'totalCount': 2, 'items': [
            {'id': 7, 'label': 'Donau Software GmbH'},
            {'id': 8, 'label': 'Huber, Lena'},
          ]}};
        case 'Evaluate':
          return {'evaluateDataForm': {'elements': [
            {'key': 'note', 'value': {'visible': false}},
          ]}};
        case 'InsertNode':
        case 'MoveNode':
        case 'DeleteNode':
        case 'SetChildValues':
        case 'UndoEdit':
          final field = switch (name) {
            'InsertNode' => 'insertConfigNode',
            'MoveNode' => 'moveConfigNode',
            'DeleteNode' => 'deleteAppConfigNode',
            'SetChildValues' => 'setAppConfigChildValues',
            _ => 'undoConfigEdit',
          };
          if (name == 'UndoEdit') {
            if (undoSteps.isNotEmpty) undoSteps.removeAt(0);
          } else {
            undoSteps.insert(0, (vars['edit'] as Map?)?['step'] as String? ?? name);
          }
          final added = name == 'InsertNode' && (vars['input'] as Map)['code'] == 'email'
              ? [
                  {'kind': 'DataFormElement', 'id': 1700, 'code': 'email', 'editor': 'INPUT_EMAIL', 'binding': 'email',
                   'label': 'Email', 'editable': true}
                ]
              : <Map<String, dynamic>>[];
          return {field: config(version: 'v:${undoSteps.length + 1}', extraOverview: added)};
        case 'EntityTypeNames':
          return {'entityTypeNames': ['CONTACT', 'TAG']};
        default:
          return null;
      }
    });
    tester.view.physicalSize = const Size(1800, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: AppConfigEditorView())));
    await tester.pumpAndSettle();
  }

  Future<void> tapRow(WidgetTester tester, String label) async {
    await tester.tap(byTestId('configTree.node.$label').first, warnIfMissed: false);
    // the row waits for a double tap before it takes a single one
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
  }

  Future<void> expand(WidgetTester tester, String label) async {
    await tapRow(tester, label);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
  }

  Future<void> openOverview(WidgetTester tester) async {
    await expand(tester, 'default');
    await expand(tester, 'dataForms');
    await expand(tester, 'contactOverviewForm');
    await expand(tester, 'contactOverviewForm_content');
  }

  Future<void> designer(WidgetTester tester) async {
    await tester.tap(byTestId('editor.mode.designer'));
    await tester.pumpAndSettle();
  }

  test('the canvas reads a form tree: boxes, badges, red boxes and ⚠ by node id', () {
    final root = AppConfigNode.fromJson(config());
    final forms = root.children.firstWhere((c) => c.isCollection && c.label == 'dataForms');
    final contact = forms.children.firstWhere((f) => f.label == 'contactForm');
    final form = designerForm(contact, root: root, issues: const [
      ConfigIssueInfo(code: 'X', severity: 'WARNING', nodeId: 474, message: 'partOf: check it'),
    ])!;
    expect(form.contentId, 1849);
    expect(form.boxes.length, 24); // 23 until RIMG (contactForm's Input picture)
    final first = form.box(428)!;
    expect(first.title, 'Input firstName · INPUT_STRING');
    expect(first.badges, contains('👁 isPerson ← kind'));
    final jobs = form.boxes.firstWhere((b) => b.code == 'jobs');
    expect(jobs.isTable, isTrue);
    expect(jobs.badges.first, startsWith('👁 showJobs'));
    expect(form.boxes.firstWhere((b) => b.code == 'addresses').columns.map((c) => c.code), contains('col_street'));
    expect(form.box(469)!.warnings, ['partOf: check it']); // a warning on a row of the piece

    // a missing expression makes a red box
    final broken = AppConfigNode.fromJson(config()..['expressions'] = <Map<String, dynamic>>[]);
    final contact2 = broken.children.firstWhere((c) => c.isCollection && c.label == 'dataForms').children.first;
    expect(designerForm(contact2, root: broken)!.box(428)!.problems, ['expression isPerson does not exist']);
    expect(labelOf('foundedYear'), 'Founded year');
    expect(newCode('email', {'email', 'email2'}), 'email3');
  });

  test('a stored Action is a known box: "Action <code> · <type>" with its label (phase 3-7)', () {
    final root = AppConfigNode.fromJson(config());
    final forms = root.children.firstWhere((c) => c.isCollection && c.label == 'dataForms');
    final form = designerForm(forms.children.firstWhere((f) => f.label == 'tActions'), root: root)!;
    final box = form.boxes.firstWhere((b) => b.code == 'tActionsButtons');
    final action = box.children.single;
    expect(action.known, isTrue);
    expect(action.title, 'Action tActionsSaveAgain · SAVE');
    expect(action.subtitle, '"Save the address"');
  });

  testWidgets('the switch shows for a form piece; the canvas and the tree share the selection', (tester) async {
    await pump(tester);
    expect(byTestId('editor.mode.designer'), findsNothing);
    await openOverview(tester);
    await tapRow(tester, 'website');
    expect(byTestId('editor.mode.designer'), findsOneWidget);
    await designer(tester);

    // six boxes, the display pieces since V0076 (3-6), website selected
    for (final c in ['note', 'kind', 'active', 'nationality', 'name', 'website']) {
      expect(byTestId('designer.box.$c'), findsOneWidget);
    }
    expect(find.text('Alert note'), findsOneWidget);
    expect(find.text('Badge kind'), findsOneWidget);
    expect(find.textContaining('⚠ 1'), findsOneWidget); // the issue on name's binding row
    expect(byTestId('configEditor.inputLabel'), findsOneWidget); // the panel of website, with its label
    expect(byTestId('configEditor.rules'), findsOneWidget);

    // a click on a box selects its node in the tree
    await tester.tap(byTestId('designer.box.name'));
    await tester.pumpAndSettle();
    final row = tester.widget<Container>(find
        .descendant(of: byTestId('configTree.node.name').first, matching: find.byType(Container))
        .first);
    expect(row, isNotNull);
    expect(find.text('Group name'), findsWidgets);
    // record of the canvas: note hidden for the first record (dimmed)
    expect(find.byIcon(Icons.visibility_off), findsOneWidget);
  });

  testWidgets('pick and click a field: one insert with editor, binding and label (DS4.1)', (tester) async {
    await pump(tester);
    await openOverview(tester);
    await tapRow(tester, 'website');
    await designer(tester);
    // ✓ for a bound field, ▸ for one that is not
    expect(find.descendant(of: byTestId('designer.field.website'), matching: find.text('✓')), findsOneWidget);
    expect(find.descendant(of: byTestId('designer.field.email'), matching: find.text('▸')), findsOneWidget);

    await tester.tap(byTestId('designer.field.email'));
    await tester.pumpAndSettle();
    expect(byTestId('designer.toolHint'), findsOneWidget);
    await tester.tap(byTestId('designer.gap.6'));
    await tester.pumpAndSettle();

    final insert = link.calls.singleWhere((c) => c.operationName == 'InsertNode');
    final input = insert.variables['input'] as Map;
    expect(input['parentId'], 1641);
    expect(input['slot'], 'content');
    expect(input['typeCode'], 'DataFormElement');
    expect(input['code'], 'email');
    expect(input['position'], 6);
    expect(input['values'], [
      {'typeCode': 'DataFormElementType', 'code': 'email_type', 'enumValue': 'INPUT_EMAIL'},
      {'typeCode': 'DataBinding', 'code': 'email', 'enumValue': null},
      {'typeCode': 'DataFormElementLabel', 'code': 'Email', 'enumValue': null},
    ]);
    expect((insert.variables['edit'] as Map)['step'], 'insert Input email');
    // the new box is there and selected; the tool stays for more places
    expect(byTestId('designer.box.email'), findsOneWidget);
    expect(byTestId('designer.toolHint'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(byTestId('designer.toolHint'), findsNothing);
  });

  // BUG-insert (decided A, phase 3-7): the Pieces tab asks for the required
  // values of a Text or a Field before the insert and sends them with it; an
  // Action is not offered there (FD41: the form's buttons come from its flags)
  for (final (kind, field, value, sent) in [
    ('Text', 'words', 'Contact', {'typeCode': 'TextWords', 'code': 'Contact', 'enumValue': null}),
    ('Field', 'path', 'email', {'typeCode': 'FieldPath', 'code': 'email', 'enumValue': null}),
  ]) {
    testWidgets('the Pieces tab: a $kind asks for its $field and sends it with the insert', (tester) async {
      await pump(tester);
      await openOverview(tester);
      await tapRow(tester, 'website');
      await designer(tester);
      await tester.tap(byTestId('designer.tab.pieces'));
      await tester.pumpAndSettle();
      expect(tester.widget<ListTile>(find.descendant(of: byTestId('designer.piece.Action'), matching: find.byType(ListTile))).enabled,
          isFalse, reason: 'no Action in the Pieces tab (FD41)');
      await tester.tap(byTestId('designer.piece.$kind'));
      await tester.pumpAndSettle();
      await tester.tap(byTestId('designer.gap.0'));
      await tester.pumpAndSettle();
      expect(byTestId('requiredValues.value.$field'), findsOneWidget);
      FilledButton ok() =>
          tester.widget<FilledButton>(find.descendant(of: byTestId('requiredValues.ok'), matching: find.byType(FilledButton)));
      expect(ok().onPressed, isNull);
      await tester.enterText(find.descendant(of: byTestId('requiredValues.value.$field'), matching: find.byType(TextField)), value);
      await tester.pump();
      await tester.tap(byTestId('requiredValues.ok'));
      await tester.pumpAndSettle();
      final insert = link.calls.singleWhere((c) => c.operationName == 'InsertNode');
      final input = insert.variables['input'] as Map;
      expect(input['typeCode'], kind);
      expect(input['slot'], 'content');
      expect(input['position'], 0);
      expect(input['values'], [sent]);
    });
  }

  testWidgets('a reverse link becomes a Table with its link, row form and columns in one step', (tester) async {
    await pump(tester);
    await openOverview(tester);
    await tapRow(tester, 'website');
    await designer(tester);
    await tester.tap(byTestId('designer.link.addresses'));
    await tester.pumpAndSettle();
    await tester.tap(byTestId('designer.gap.0'));
    await tester.pumpAndSettle();
    final insert = link.calls.singleWhere((c) => c.operationName == 'InsertNode');
    final input = insert.variables['input'] as Map;
    expect(input['typeCode'], 'Table');
    expect(input['code'], 'addresses');
    expect(input['position'], 0);
    expect(input['values'], [
      {'typeCode': 'ParentReference', 'code': 'contact', 'enumValue': null},
      {'typeCode': 'GridDataFormRef', 'code': 'addressForm', 'enumValue': null},
    ]);
    final children = input['children'] as List;
    expect(children.map((c) => (c as Map)['code']), ['addresses_type', 'addresses_street', 'addresses_postalCode', 'addresses_city']);
    expect((children[2] as Map)['values'], [
      {'typeCode': 'GridTableColumnKey', 'code': 'postalCode', 'enumValue': null},
      {'typeCode': 'GridTableColumnHeader', 'code': 'Postal code', 'enumValue': null},
    ]);
  });

  testWidgets('delete shows who uses the piece; the reload entries go with it (DS4.4)', (tester) async {
    await pump(tester);
    await expand(tester, 'default');
    await expand(tester, 'dataForms');
    await expand(tester, 'contactForm');
    await expand(tester, 'contactForm_content');
    await tapRow(tester, 'kind');
    await tester.tap(byTestId('treeEditor.delete'));
    await tester.pumpAndSettle();
    final uses = link.calls.singleWhere((c) => c.operationName == 'ConfigUses' && c.variables['formId'] != null);
    expect(uses.variables, {'code': 'kind', 'formId': 420});
    expect(find.text('Removed together with it (2):'), findsOneWidget);
    expect(find.text('• reload entry of Input firstName of form contactForm'), findsOneWidget);
    expect(find.textContaining('Java code and UI tests may name kind'), findsOneWidget);
    await tester.tap(byTestId('treeEditor.delete.ok'));
    await tester.pumpAndSettle();
    final delete = link.calls.singleWhere((c) => c.operationName == 'DeleteNode');
    expect(delete.variables['id'], 423);
    expect((delete.variables['edit'] as Map)['step'], 'delete kind');
  });

  testWidgets('tree mode: leaving a piece with unsaved changes asks Save / Discard / Stay (FD30 A)', (tester) async {
    await pump(tester);
    await openOverview(tester);
    await tapRow(tester, 'website');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.enterText(find.descendant(of: byTestId('configEditor.inputLabel'), matching: find.byType(TextField)), 'Web site');
    await tester.pumpAndSettle();
    expect(find.text('● 1 change on website, not saved'), findsOneWidget);

    // another piece: the dialog; Stay keeps the change
    await tester.tap(byTestId('configTree.node.name').first);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(byTestId('configTree.node.name').first);
    await tester.pumpAndSettle();
    expect(find.text('Unsaved changes'), findsOneWidget);
    await tester.tap(byTestId('pendingEdits.stay'));
    await tester.pumpAndSettle();
    expect(find.text('● 1 change on website, not saved'), findsOneWidget);

    // the mode switch asks too; Save makes the change one step
    await tester.tap(byTestId('editor.mode.designer'));
    await tester.pumpAndSettle();
    expect(find.text('Unsaved changes'), findsOneWidget);
    await tester.tap(byTestId('pendingEdits.save'));
    await tester.pumpAndSettle();
    final save = link.calls.singleWhere((c) => c.operationName == 'SetChildValues');
    expect((save.variables['input'] as Map)['id'], 1667);
    expect((save.variables['input'] as Map)['values'], [
      {'typeCode': 'DataFormElementLabel', 'code': 'Web site', 'enumValue': null},
    ]);
    expect((save.variables['edit'] as Map)['step'], 'change website');
    expect(byTestId('editor.pending'), findsNothing);
    expect(byTestId('designer.form'), findsOneWidget);
  });

  testWidgets("the form's panel switches its buttons: Delete on, Save off (P97 A, phase 3-7)", (tester) async {
    await pump(tester);
    await expand(tester, 'default');
    await expand(tester, 'dataForms');
    await tapRow(tester, 'contactOverviewForm');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    CheckboxListTile box(String id) =>
        tester.widget<CheckboxListTile>(find.descendant(of: byTestId(id), matching: find.byType(CheckboxListTile)));
    expect(box('configEditor.formSave').value, isTrue);
    expect(box('configEditor.formDelete').value, isFalse);
    await tester.tap(byTestId('configEditor.formDelete'));
    await tester.tap(byTestId('configEditor.formSave'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
    await tester.pumpAndSettle();
    final save = link.calls.singleWhere((c) => c.operationName == 'SetChildValues');
    expect((save.variables['input'] as Map)['values'], [
      {'typeCode': 'DataFormSave', 'code': 'false', 'enumValue': null},
      {'typeCode': 'DataFormDelete', 'code': 'true', 'enumValue': null},
    ]);
  });

  testWidgets('designer mode: Discard drops the changes and selects the other piece', (tester) async {
    await pump(tester);
    await openOverview(tester);
    await tapRow(tester, 'website');
    await designer(tester);
    await tester.enterText(find.descendant(of: byTestId('configEditor.inputLabel'), matching: find.byType(TextField)), 'Web');
    await tester.pumpAndSettle();
    await tester.tap(byTestId('designer.box.name'));
    await tester.pumpAndSettle();
    expect(find.text('Unsaved changes'), findsOneWidget);
    await tester.tap(byTestId('pendingEdits.discard'));
    await tester.pumpAndSettle();
    expect(link.calls.where((c) => c.operationName == 'SetChildValues'), isEmpty);
    expect(byTestId('editor.pending'), findsNothing);
    // name is a Group since V0076 (3-6): its panel has no Input label
    expect(byTestId('configEditor.inputLabel'), findsNothing);
    expect(find.text('Group name'), findsWidgets);
  });

  testWidgets('the first undo of a step on another form opens it, the second undoes it (FD29 A)', (tester) async {
    await pump(tester);
    await openOverview(tester);
    await tapRow(tester, 'website');
    // a step in contactOverviewForm: website up
    await tester.tap(byTestId('treeEditor.up'));
    await tester.pumpAndSettle();
    expect(link.calls.where((c) => c.operationName == 'MoveNode'), hasLength(1));

    // then contactForm in the designer
    // the tree scrolled to the selection; its rows drag pieces, so scroll with the wheel
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(tester.getCenter(byTestId('configTree.node.tFields').first)));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, -2000)));
    await tester.pumpAndSettle();
    await expand(tester, 'contactForm');
    await expand(tester, 'contactForm_content');
    await tapRow(tester, 'firstName');
    await designer(tester);
    expect(find.text('Form contactForm · Contact'), findsOneWidget);
    final undo = tester.widget<IconButton>(find.descendant(of: byTestId('treeEditor.undo'), matching: find.byType(IconButton)));
    expect(undo.tooltip, 'Undo: move website up · contactOverviewForm');

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(link.calls.where((c) => c.operationName == 'UndoEdit'), isEmpty);
    expect(find.text('Form contactOverviewForm · Contact overview'), findsOneWidget);
    expect(find.textContaining('press again to undo'), findsOneWidget);

    await tester.tap(byTestId('treeEditor.undo'));
    await tester.pumpAndSettle();
    expect(link.calls.where((c) => c.operationName == 'UndoEdit'), hasLength(1));
  });

  testWidgets('the Preview draws the form read-only for a picked record; the banners', (tester) async {
    await pump(tester);
    await openOverview(tester);
    await tapRow(tester, 'website');
    await designer(tester);
    expect(byTestId('designer.banner.unopened'), findsNothing);
    expect(byTestId('designer.banner.shared'), findsNothing); // one place only
    await tester.tap(byTestId('designer.mode.preview'));
    await tester.pumpAndSettle();
    expect(find.text('Donau Software GmbH'), findsWidgets);
    final view = tester.widget<FormRendererView>(find.byType(FormRendererView));
    expect(view.preview, isTrue);
    expect(view.entityId, 7);
    expect(byTestId('form.contactOverviewForm.save'), findsNothing);
  });

  testWidgets('a form nothing opens shows the banner "not opened anywhere yet"', (tester) async {
    await pump(tester);
    formUses = [];
    await openOverview(tester);
    await tapRow(tester, 'website');
    await designer(tester);
    expect(byTestId('designer.banner.unopened'), findsOneWidget);
    expect(find.text('Not opened anywhere yet: no user can reach it.'), findsOneWidget);
  });

  testWidgets('no display editors for an Input (DS4.5); renderers and other nodes show no switch', (tester) async {
    await pump(tester);
    await openOverview(tester);
    await tapRow(tester, 'website');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.tap(find.text('INPUT_STRING').last);
    await tester.pumpAndSettle();
    expect(find.text('ALERT'), findsNothing);
    expect(find.text('YEAR_PICKER'), findsWidgets);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await tapRow(tester, 'dataForms');
    expect(byTestId('editor.mode.designer'), findsNothing);
  });
}

/// The demo's contactForm with its fields back in the content slot, in tree
/// order (phase 3-9): since 3-9 they stand in tabs (and in the Boxes name_row
/// and born_row), which the designer does not draw yet (FD39 B, designer
/// phase D3); these tests keep checking the canvas on the long form.
Map<String, dynamic> _flatContactForm(Map<String, dynamic> appConfig) {
  for (final f in (appConfig['dataForms'] as List).cast<Map<String, dynamic>>()) {
    if (f['code'] != 'contactForm') continue;
    final content = (f['tree'] as Map<String, dynamic>)['content'] as Map<String, dynamic>;
    final flat = <Object?>[];
    void walk(List<Object?> nodes) {
      for (final n in nodes.cast<Map<String, dynamic>>()) {
        // a FormRef (phones since phase 3-10) is a plain box of a later kind
        if (n['kind'] == 'DataFormElement' || n['kind'] == 'Table' || n['kind'] == 'FormRef') {
          flat.add(n);
        } else {
          final slot = n['content'];
          walk(((slot is Map ? slot['children'] : n['children']) as List?) ?? const []);
        }
      }
    }

    walk((content['children'] as List).cast<Object?>());
    content['children'] = flat;
  }
  return appConfig;
}
