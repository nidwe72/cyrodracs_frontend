import 'dart:convert';
import 'dart:io';

import 'package:cyrodracs_frontend/app_config_editor/app_config_editor_view.dart';
import 'package:cyrodracs_frontend/app_config_editor/app_config_service.dart';
import 'package:cyrodracs_frontend/app_config_editor/config_kinds.dart';
import 'package:cyrodracs_frontend/app_config_editor/designer/designer_model.dart';
import 'package:cyrodracs_frontend/basic/form_renderer_view.dart';
import 'package:cyrodracs_frontend/models/app_config_node.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
  final fixture = (jsonDecode(File('test/fixtures/demo_forms.json').readAsStringSync()) as Map)['appConfig']
      as Map<String, dynamic>;
  final source = jsonEncode(fixture);
  Set<String> refs(String key) => {for (final m in RegExp('"$key": "(\\w+)"').allMatches(source)) m[1]!};

  // the server's kind descriptions, recorded by the demo's FormTreeTransportTest (phase D2b)
  final kindsJson = (jsonDecode(File('test/fixtures/config_kinds.json').readAsStringSync()) as Map)['configKinds'] as List;
  final kinds = ConfigKinds.fromJson(kindsJson.cast<Map<String, dynamic>>());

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
  late List<Map<String, dynamic>> undoTargets;
  late List<Map<String, dynamic>> formUses;
  late Map<String, dynamic> stepHurt;
  late List<Map<String, dynamic>> added;
  late Map<String, dynamic> tidyUp;
  // D4b: what a paste adds to contactOverviewForm, the answers of the D4 queries
  late List<Map<String, dynamic>> pasteAdds;
  late Map<String, dynamic> pastePlan;
  late Map<String, List<Map<String, dynamic>>> choiceLists;
  late Map<String, dynamic> wizardProposal;
  late Map<String, dynamic>? Function(String name, Map<String, dynamic> vars)? extraAnswer;
  late Map<String, dynamic> Function(Map<String, dynamic> c)? configChange;

  Map<String, dynamic> completion(String segment, {bool bound = false, String? editor, String? label}) => {
        'segment': segment, 'javaType': 'java.lang.String', 'leaf': true, 'suggestedElementType': editor,
        'referencedEntityType': null, 'bound': bound, 'suggestedLabel': label,
      };

  Future<void> pump(WidgetTester tester,
      {List<Map<String, dynamic>> start = const [], Map<String, dynamic> Function(Map<String, dynamic> c)? change}) async {
    undoSteps = [];
    undoTargets = [];
    added = [...start];
    tidyUp = {'rule': null, 'note': null, 'outRows': [], 'inRows': [], 'kept': []};
    pasteAdds = [];
    pastePlan = {'allowed': true, 'reason': null, 'pieces': [], 'removedReloads': []};
    choiceLists = {};
    wizardProposal = {'code': 'xWizard', 'label': 'New x', 'steps': [], 'leftOut': []};
    extraAnswer = null;
    configChange = change;
    stepHurt = {'rules': [], 'fields': [], 'count': 0, 'capped': false, 'exampleId': null, 'exampleLabel': null};
    formUses = [
      {'code': 'contactOverviewForm', 'kind': 'FORM', 'holderId': 3001, 'holderCode': 'overview', 'holderType': 'ViewNode',
       'ownerId': 3001, 'ownerCode': 'overview', 'ownerType': 'ViewNode', 'cleanedUp': false},
    ];
    link = installFakeGraphQl((name, vars) {
      final extra = extraAnswer?.call(name, vars);
      if (extra != null) return extra;
      switch (name) {
        case 'AppConfigFields':
          final c = config(extraOverview: added);
          return {'appConfig': configChange?.call(c) ?? c};
        case 'ConfigKinds':
          return {'configKinds': kindsJson};
        case 'EditSession':
          return {'configEditSession': {'copyTakenAt': '2026-12-29 10:00', 'undoSteps': undoSteps, 'redoSteps': [],
            'undo': undoTargets, 'redo': []}};
        case 'BindingProposals':
          return {'bindingProposals': {'entityLabel': 'Address', 'completions': [completion('street', label: 'Street')],
            'reverseLinks': []}};
        case 'StepHurt':
          return {'recordsAStepWouldHurt': stepHurt};
        case 'ConfigChoices':
          return {'configChoices': switch (vars['refersTo']) {
            'form' => ['addressForm', 'contactForm'],
            'expression' => ['isPerson', 'showJobs'],
            _ => ['allContacts'],
          }};
        case 'KindChange':
          return {'configKindChange': {'allowed': true, 'reason': null, 'removes': ['column col_street'], 'warnings': []}};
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
        case 'MoveNodes':
        case 'CopyNode':
        case 'ChangeKind':
        case 'DeleteNode':
        case 'SetChildValues':
        case 'UndoEdit':
        case 'DeleteNodes':
        case 'SetNodesValues':
        case 'WrapNodes':
        case 'UnwrapNode':
        case 'SetLayout':
        case 'SetNodeHints':
        case 'ApplyRuleTidyUp':
        case 'Paste':
        case 'DuplicateFormForPlace':
        case 'CreateListFor':
        case 'NewWizardFromForm':
          final field = switch (name) {
            'Paste' => 'pasteConfigNodes',
            'DuplicateFormForPlace' => 'duplicateFormForPlace',
            'CreateListFor' => 'createListFor',
            'NewWizardFromForm' => 'newWizardFromForm',
            'DeleteNodes' => 'deleteConfigNodes',
            'SetNodesValues' => 'setConfigNodesValues',
            'WrapNodes' => 'wrapConfigNodes',
            'UnwrapNode' => 'unwrapConfigNode',
            'SetLayout' => 'setConfigLayout',
            'SetNodeHints' => 'setConfigNodeHints',
            'ApplyRuleTidyUp' => 'applyConfigRuleTidyUp',
            'InsertNode' => 'insertConfigNode',
            'MoveNode' => 'moveConfigNode',
            'MoveNodes' => 'moveConfigNodes',
            'CopyNode' => 'copyAppConfigNode',
            'ChangeKind' => 'changeConfigNodeKind',
            'DeleteNode' => 'deleteAppConfigNode',
            'SetChildValues' => 'setAppConfigChildValues',
            _ => 'undoConfigEdit',
          };
          if (name == 'UndoEdit') {
            if (undoSteps.isNotEmpty) undoSteps.removeAt(0);
          } else {
            undoSteps.insert(0, (vars['edit'] as Map?)?['step'] as String? ?? name);
          }
          if (name == 'InsertNode' && (vars['input'] as Map)['code'] == 'email') {
            added.add({'kind': 'DataFormElement', 'id': 1700, 'code': 'email', 'editor': 'INPUT_EMAIL', 'binding': 'email',
                'label': 'Email', 'editable': true});
          }
          if (name == 'Paste') added.addAll(pasteAdds);
          if (name == 'CopyNode') {
            added.add({'kind': 'DataFormElement', 'id': 1701, 'code': 'website2', 'editor': 'INPUT_STRING', 'binding': 'website',
                'editable': true});
          }
          final changed = config(version: 'v:${undoSteps.length + 1}', extraOverview: added);
          return {field: configChange?.call(changed) ?? changed};
        case 'EntityTypeNames':
          return {'entityTypeNames': ['CONTACT', 'TAG']};
        case 'RuleTidyUp':
          return {'configRuleTidyUp': tidyUp};
        case 'ChoiceList':
          return {'configChoiceList': choiceLists['${vars['kind']}.${vars['property']}'] ?? <Map<String, dynamic>>[]};
        case 'PastePlan':
          return {'configPastePlan': pastePlan};
        case 'WizardProposal':
          return {'configWizardProposal': wizardProposal};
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

  AppConfigNode formNode(AppConfigNode root, String code) =>
      root.children.firstWhere((c) => c.isCollection && c.label == 'dataForms').children.firstWhere((f) => f.label == code);
  DesignerForm model(String code, {Map<String, dynamic>? json, List<ConfigIssueInfo> issues = const []}) {
    final root = AppConfigNode.fromJson(json ?? config());
    return designerForm(formNode(root, code), kinds: kinds, root: root, issues: issues)!;
  }

  test('the canvas reads a form tree: boxes, badges, red boxes and ⚠ by node id', () {
    final form = model('contactForm', issues: const [
      ConfigIssueInfo(code: 'X', severity: 'WARNING', nodeId: 474, message: 'partOf: check it'),
    ]);
    expect(form.contentId, 1849);
    expect(form.fillsWindow, isTrue);
    final first = form.box(428)!;
    expect(first.title, 'Input firstName · INPUT_STRING');
    expect(first.badges, contains('👁 isPerson ← kind'));
    final jobs = form.boxByCode('jobs')!;
    expect(jobs.isTable, isTrue);
    expect(jobs.badges.first, startsWith('👁 showJobs'));
    expect(form.boxByCode('addresses')!.columns.map((c) => c.code), contains('col_street'));
    expect(form.box(469)!.warnings, ['partOf: check it']); // a warning on a row of the piece

    // a missing expression makes a red box
    final broken = model('contactForm', json: config()..['expressions'] = <Map<String, dynamic>>[]);
    expect(broken.box(428)!.problems, ['expression isPerson does not exist']);
    expect(labelOf('foundedYear'), 'Founded year');
    expect(newCode('email', {'email', 'email2'}), 'email3');
  });

  test('contactForm: one Tabs with four pages, the Boxes inside, places by slot code (D2-1, DS3.6)', () {
    final form = model('contactForm');
    final tabs = form.boxByCode('contactForm_tabs')!;
    final pages = tabs.slots.single.pieces;
    expect(pages.map((p) => p.code), ['tabDetails', 'tabAddresses', 'tabJobs', 'tabTagsEvents']);
    expect(pages.first.isPage, isTrue);
    expect(pages.first.title, 'Tab tabDetails · "Details"');
    expect(tabs.slots.single.holds, PlaceHolds.tabs);
    expect(tabs.slots.single.gapId, 'designer.gap.contactForm_tabs');
    final details = pages.first.slots.single;
    expect(details.holds, PlaceHolds.fields);
    expect(details.pieces.map((p) => p.code), containsAll(['name_row', 'born_row']));
    expect(form.boxByCode('name_row')!.slots.single.pieces.map((p) => p.code), contains('firstName'));
    expect(form.content!.gapId, 'designer.gap');
  });

  test('contactOverviewForm: the Group name with its title and content slots; the form ghosts', () {
    final form = model('contactOverviewForm');
    expect(form.boxes.map((b) => b.code), ['note', 'kind', 'active', 'nationality', 'name', 'website']);
    final name = form.boxByCode('name')!;
    expect(name.slots.map((s) => s.name), ['title', 'content']);
    expect(name.slots.last.code, 'name_content');
    expect(name.slots.last.pieces.single.code, 'name_value');
    expect(name.slots.last.place, 'Group name · content');
    expect(form.actions.map((g) => g.text), ['Save · on', 'Delete · off']);
    expect(form.actions.first.testId, 'designer.ghost.contactOverviewForm.save');
  });

  test('tTableSlots: the slots of a Table and its ghosts from the flags, the off ones too (DS3.8)', () {
    final t = model('tTableSlots').boxByCode('tSlotsAddresses')!;
    expect(t.slots.map((s) => s.name), containsAll(['title', 'actions', 'rowActions', 'empty', 'footer']));
    final actions = t.slots.firstWhere((s) => s.name == 'actions');
    expect(actions.holds, PlaceHolds.actions);
    expect(actions.pieces.map((p) => p.code), ['tSlotsAddAnother'], reason: 'the server ghost has no row');
    expect(actions.ghosts.map((g) => g.text), ['Add · on']);
    final rows = t.slots.firstWhere((s) => s.name == 'rowActions');
    expect(rows.ghosts.map((g) => g.text), containsAll(['Edit · on', 'Delete · off: allowDelete off']));
  });

  test('newEventWizard: three steps, the wizard buttons and the summary ghost (DS3.9)', () {
    final form = model('newEventWizard');
    expect(form.isWizard, isTrue);
    final steps = form.boxByCode('eventSteps')!.slots.single.pieces;
    expect(steps.map((s) => s.code), ['seriesAndYear', 'whenAndWhere', 'priceAndCapacity']);
    expect(form.actions.map((g) => g.text), ['Cancel', 'Back', 'Next', 'Finish']);
    expect(steps.last.slots.single.ghosts.map((g) => g.text), ['Summary']);
    expect(steps.first.slots.single.ghosts, isEmpty);
  });

  test('the verdicts: a Wizard only alone in a form, a Tab only in a Tabs, no field inside a display piece', () {
    final form = model('contactForm');
    final details = form.boxByCode('tabDetails')!.slots.single;
    expect(placeVerdict(details, const Placing(kind: 'Wizard', label: 'Wizard')).ok, isFalse);
    expect(placeVerdict(details, const Placing(kind: 'Tab', label: 'Tab')).ok, isFalse);
    expect(placeVerdict(details, const Placing(kind: inputKind, label: 'Input email')).ok, isTrue);
    final overview = model('contactOverviewForm');
    final noteContent = overview.boxByCode('note')!.slots.last;
    final v = placeVerdict(noteContent, const Placing(kind: inputKind, label: 'Input email'));
    expect(v.ok, isFalse);
    expect(v.reason, contains('Alert note'));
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
      expect(byTestId('designer.piece.Action'), findsNothing, reason: 'no Action in the Pieces tab (FD41)');
      expect(byTestId('designer.piece.DataFormElement'), findsNothing, reason: 'Inputs come from the Fields tab');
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

  testWidgets('a reverse link becomes an empty editable Table with its link and row form in one step (b8)', (tester) async {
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
      {'typeCode': 'TableEditable', 'code': 'true', 'enumValue': null},
    ]);
    expect(input['children'], anyOf(isNull, isEmpty), reason: 'no columns: the admin adds them (DS4.1)');
  });

  testWidgets('delete shows who uses the piece; the reload entries go with it (DS4.4)', (tester) async {
    await pump(tester);
    await expand(tester, 'default');
    await expand(tester, 'dataForms');
    await expand(tester, 'contactForm');
    await expand(tester, 'contactForm_content');
    await expand(tester, 'contactForm_tabs');
    await expand(tester, 'tabDetails');
    await expand(tester, 'tabDetails_content');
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
    undoTargets = [
      {'name': 'move website up', 'targetKind': 'FORM', 'targetId': 1641, 'targetCode': 'contactOverviewForm',
       'nodeIds': [1667]},
    ];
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
    await tapRow(tester, 'contactForm_tabs');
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

  testWidgets('a field into the Alert note is refused with its reason on the line under the toolbar (DS4.2)', (tester) async {
    await pump(tester);
    await openOverview(tester);
    await tapRow(tester, 'website');
    await designer(tester);
    await tester.tap(byTestId('designer.field.email'));
    await tester.pumpAndSettle();
    await tester.tap(byTestId('designer.gap.note_content.0'));
    await tester.pumpAndSettle();
    expect(link.calls.where((c) => c.operationName == 'InsertNode'), isEmpty);
    expect(byTestId('designer.refusal'), findsOneWidget);
    final said = tester.widget<Text>(find.descendant(of: byTestId('designer.refusal'), matching: find.byType(Text)).first).data;
    expect(said, contains('Alert note'));
  });

  testWidgets('a field under a rule asks first: Cancel adds nothing, "Add anyway" adds it (DS4.19)', (tester) async {
    await pump(tester);
    stepHurt = {'rules': ['isPerson'], 'fields': ['Email'], 'count': 12, 'capped': false, 'exampleId': 7,
      'exampleLabel': 'Donau Software GmbH'};
    await openOverview(tester);
    await tapRow(tester, 'website');
    await designer(tester);
    await tester.tap(byTestId('designer.field.email'));
    await tester.pumpAndSettle();
    await tester.tap(byTestId('designer.gap.6'));
    await tester.pumpAndSettle();
    expect(byTestId('designer.ask.visibility'), findsOneWidget);
    expect(find.textContaining('12'), findsWidgets);
    expect(find.textContaining('Donau Software GmbH'), findsWidgets);
    final hurt = link.calls.singleWhere((c) => c.operationName == 'StepHurt');
    expect((hurt.variables['input'] as Map)['bindings'], ['email']);
    expect((hurt.variables['input'] as Map)['formCode'], 'contactOverviewForm');
    await tester.tap(byTestId('designer.ask.cancel'));
    await tester.pumpAndSettle();
    expect(link.calls.where((c) => c.operationName == 'InsertNode'), isEmpty);

    await tester.tap(byTestId('designer.gap.6'));
    await tester.pumpAndSettle();
    await tester.tap(byTestId('designer.ask.ok'));
    await tester.pumpAndSettle();
    expect(link.calls.where((c) => c.operationName == 'InsertNode'), hasLength(1));
  });

  testWidgets('the right-click menu: Duplicate copies without a dialog, Ctrl+D too (FD75 A, D2-16)', (tester) async {
    await pump(tester);
    await openOverview(tester);
    await tapRow(tester, 'website');
    await designer(tester);
    await tester.tap(byTestId('designer.box.website'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    for (final e in ['delete', 'duplicate', 'rename']) {
      expect(byTestId('designer.menu.$e'), findsOneWidget);
    }
    expect(byTestId('designer.menu.changeToTable'), findsNothing, reason: 'an Input changes to nothing');
    await tester.tap(byTestId('designer.menu.duplicate'));
    await tester.pumpAndSettle();
    final copy = link.calls.singleWhere((c) => c.operationName == 'CopyNode');
    expect(copy.variables['id'], 1667);
    expect(copy.variables['newCode'], isNull, reason: 'the smallest free number, from the server (D2-22)');
    expect((copy.variables['edit'] as Map)['step'], 'duplicate website');
    expect(byTestId('designer.box.website2'), findsOneWidget);

    // the tree's Copy… is the same Duplicate (FD75 A)
    expect(byTestId('treeEditor.copy'), findsNothing);
    expect(byTestId('treeEditor.duplicate'), findsOneWidget);
    await tester.tap(byTestId('designer.box.website'));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(link.calls.where((c) => c.operationName == 'CopyNode'), hasLength(2));
  });

  testWidgets('Change to inline forms: the confirmation lists what goes, then one step (DS4.17)', (tester) async {
    await pump(tester);
    await expand(tester, 'default');
    await expand(tester, 'dataForms');
    await expand(tester, 'tTableSlots');
    await expand(tester, 'tTableSlots_content');
    // a non-table piece first: a selected Table's sidebar loads the columns of its rows
    await tapRow(tester, 'tSlotsNote');
    await designer(tester);
    await tester.tap(find.text('Table tSlotsAddresses').first, buttons: kSecondaryButton);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(byTestId('designer.menu.changeToInlineForms'), findsOneWidget);
    await tester.tap(byTestId('designer.menu.changeToInlineForms'));
    await tester.pumpAndSettle();
    expect(byTestId('designer.kindChange'), findsOneWidget);
    expect(find.text('• column col_street'), findsOneWidget);
    await tester.tap(byTestId('designer.kindChange.ok'));
    await tester.pumpAndSettle();
    final change = link.calls.singleWhere((c) => c.operationName == 'ChangeKind');
    expect(change.variables['id'], 100964);
    expect(change.variables['kind'], 'FormRef');
  });

  testWidgets("a container's Rules: a new rule asks the question before it is saved (DS4.19, b10)", (tester) async {
    await pump(tester);
    stepHurt = {'rules': ['showJobs'], 'fields': ['name_value'], 'count': 3, 'capped': false, 'exampleId': 8,
      'exampleLabel': 'Huber, Lena'};
    await openOverview(tester);
    await tapRow(tester, 'name');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(byTestId('pieceEditor.rules'), findsOneWidget);
    await tester.tap(byTestId('pieceEditor.rule.expression'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('showJobs').last);
    await tester.pumpAndSettle();
    await tester.tap(byTestId('pieceEditor.save'));
    await tester.pumpAndSettle();
    expect(byTestId('designer.ask.visibility'), findsOneWidget);
    final hurt = link.calls.singleWhere((c) => c.operationName == 'StepHurt');
    expect((hurt.variables['input'] as Map)['containerId'], 1663);
    expect((hurt.variables['input'] as Map)['expressionRef'], 'showJobs');
    await tester.tap(byTestId('designer.ask.ok'));
    await tester.pumpAndSettle();
    final save = link.calls.singleWhere((c) => c.operationName == 'SetChildValues');
    expect((save.variables['input'] as Map)['values'], [
      {'typeCode': 'VisibilityRule/VisibilityExpressionRef', 'code': 'showJobs', 'enumValue': null},
      {'typeCode': 'VisibilityRule/VisibilityRulePath', 'code': null, 'enumValue': null},
      {'typeCode': 'VisibilityRule/VisibilityRuleNegate', 'code': null, 'enumValue': null},
    ]);
  });

  testWidgets("a wizard form greys Save and Delete in the Form's panel; the height is a choice (DS3.9)", (tester) async {
    await pump(tester);
    await expand(tester, 'default');
    await expand(tester, 'dataForms');
    await tapRow(tester, 'newEventWizard');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(byTestId('configEditor.formWizardButtons'), findsOneWidget);
    CheckboxListTile box(String id) =>
        tester.widget<CheckboxListTile>(find.descendant(of: byTestId(id), matching: find.byType(CheckboxListTile)));
    expect(box('configEditor.formSave').onChanged, isNull);
    expect(box('configEditor.formDelete').onChanged, isNull);
    expect(byTestId('configEditor.formHeight'), findsOneWidget);
  });

  testWidgets("the Form's panel fits the designer's sidebar: Height as wide as the panel, no overflow (FD90 A)", (tester) async {
    await pump(tester);
    await openOverview(tester);
    await tapRow(tester, 'website');
    await designer(tester);
    await tester.tap(byTestId('designer.form'));
    await tester.pumpAndSettle();
    expect(byTestId('configEditor.formHeight'), findsOneWidget);
    final dropdown = find.descendant(of: byTestId('configEditor.formHeight'), matching: find.byType(DropdownButton<String>));
    expect(tester.widget<DropdownButton<String>>(dropdown).isExpanded, isTrue);
    expect(tester.takeException(), isNull, reason: 'no overflow stripes at the sidebar width');
  });

  // ---------------------------------------------------------------------------
  // D3b (formDesigner.md DS3.10, DS3.11, DS4.3, DS4.6, DS4.13)
  // ---------------------------------------------------------------------------

  Future<void> openContactForm(WidgetTester tester) async {
    await expand(tester, 'default');
    await expand(tester, 'dataForms');
    await expand(tester, 'contactForm');
    await expand(tester, 'contactForm_content');
    await tapRow(tester, 'contactForm_tabs');
    await designer(tester);
  }

  testWidgets('pages: contactForm shows Details only; a header opens its page; the tree selection opens it (DS3.10)', (tester) async {
    await pump(tester);
    await openContactForm(tester);
    expect(byTestId('designer.pagebar.contactForm_tabs'), findsOneWidget);
    for (final p in ['tabDetails', 'tabAddresses', 'tabJobs', 'tabTagsEvents']) {
      expect(byTestId('designer.page.$p'), findsOneWidget);
    }
    expect(byTestId('designer.box.firstName'), findsOneWidget);
    expect(byTestId('designer.box.addresses'), findsNothing);
    // places between the headers keep D2's ids
    expect(byTestId('designer.gap.contactForm_tabs.0'), findsOneWidget);
    expect(byTestId('designer.gap.contactForm_tabs.4'), findsOneWidget);

    // the tree: phones on Addresses opens Addresses
    await expand(tester, 'contactForm_tabs');
    await expand(tester, 'tabAddresses');
    await expand(tester, 'tabAddresses_content');
    await tapRow(tester, 'phones');
    expect(byTestId('designer.box.phones'), findsOneWidget);
    expect(byTestId('designer.box.firstName'), findsNothing);

    // a header opens its page and selects the Tab
    await tester.tap(byTestId('designer.page.tabDetails'));
    await tester.pumpAndSettle();
    expect(byTestId('designer.box.firstName'), findsOneWidget);
    expect(byTestId('designer.box.addresses'), findsNothing);
    await tester.tap(byTestId('designer.page.tabAddresses'));
    await tester.pumpAndSettle();
    expect(byTestId('designer.box.addresses'), findsOneWidget);
    expect(byTestId('designer.box.firstName'), findsNothing);

    // a step keeps the open page: Addresses, then a duplicate saved
    await tester.tap(byTestId('designer.page.tabAddresses'));
    await tester.pumpAndSettle();
    await tester.tap(byTestId('designer.box.addresses'));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(link.calls.where((c) => c.operationName == 'CopyNode'), hasLength(1));
    expect(byTestId('designer.box.addresses'), findsOneWidget);
  });

  testWidgets('pages: the bar at phone width says what users see; ＋ adds a Tab tab1 without a label (DS3.10)', (tester) async {
    await pump(tester);
    await openContactForm(tester);
    await tester.tap(byTestId('designer.width'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('phone').last);
    await tester.pumpAndSettle();
    expect(find.descendant(of: byTestId('designer.pagebar.contactForm_tabs.phone'), matching: find.text('users see a dropdown here')),
        findsOneWidget);
    expect(find.descendant(of: byTestId('designer.width.note'), matching: find.textContaining('phone · 390 px')), findsOneWidget);

    await tester.tap(byTestId('designer.pagebar.contactForm_tabs.add'));
    await tester.pumpAndSettle();
    // the label is asked when added, with "Skip for now"
    await tester.tap(byTestId('requiredValues.skip.label'));
    await tester.pumpAndSettle();
    await tester.tap(byTestId('requiredValues.ok'));
    await tester.pumpAndSettle();
    final insert = link.calls.where((c) => c.operationName == 'InsertNode').single;
    final input = insert.variables['input'] as Map;
    expect(input['typeCode'], 'Tab');
    expect(input['code'], 'tab1');
    expect(input['position'], 4);
  });

  test('pages: the marks of a page and its open page (DS3.10)', () {
    final json = config();
    final f = (json['dataForms'] as List).firstWhere((f) => f['code'] == 'contactForm');
    final tabs = (f['tree']['content']['children'] as List).first as Map;
    final pages = tabs['children'] as List;
    (pages[3] as Map).remove('label');
    ((pages[3] as Map)['content'] as Map)['children'] = [];
    final form = model('contactForm', json: json);
    final bar = form.boxByCode('contactForm_tabs')!;
    final tags = pagesOf(bar)[3];
    final marks = pageMarks(tags, const {});
    expect(marks.noLabel, isTrue);
    expect(marks.empty, isTrue);
    final details = pageMarks(pagesOf(bar)[0], {for (final b in pagesOf(bar)[0].slots.single.pieces) b.code});
    expect(details.hidden, isTrue, reason: 'every piece hidden for the record: dimmed');
    expect(openPageOf(bar, null, const {})!.code, 'tabDetails');
    expect(openPageOf(bar, null, const {'contactForm_tabs': 'tabJobs'})!.code, 'tabJobs');
    expect(openPageOf(bar, 552, const {'contactForm_tabs': 'tabJobs'})!.code, 'tabJobs',
        reason: 'the kept page wins: a header held while dragging opens it with the piece selected');
    expect(openPageOf(bar, 552, const {})!.code, 'tabAddresses', reason: 'nothing kept: the selection opens its page');
    expect(pagesShowing(form, 552), {'contactForm_tabs': 'tabAddresses'});
    expect(newPageCode('tab', {'tab1'}), 'tab2');
  });

  testWidgets('the Preview at phone width switches tabs by its dropdown; the canvas follows (DS3.11)', (tester) async {
    await pump(tester);
    await openContactForm(tester);
    await tester.tap(byTestId('designer.mode.preview'));
    await tester.pumpAndSettle();
    await tester.tap(byTestId('designer.width'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('phone').last);
    await tester.pumpAndSettle();
    final dropdown = find.descendant(of: byTestId('form.contactForm.tabs.contactForm_tabs'), matching: find.byType(DropdownButton<String>));
    expect(tester.widget<DropdownButton<String>>(dropdown).onChanged, isNotNull, reason: 'the Preview switches tabs');
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Addresses').last);
    await tester.pumpAndSettle();
    expect(byTestId('form.contactForm.tab.tabAddresses.content'), findsOneWidget);
    await tester.tap(byTestId('designer.mode.canvas'));
    await tester.pumpAndSettle();
    expect(byTestId('designer.box.addresses'), findsOneWidget, reason: 'the open page is shared');
  });

  testWidgets('desktop is at least 1024 px: on a narrow pane the canvas scrolls sideways (FD83 A)', (tester) async {
    await pump(tester);
    tester.view.physicalSize = const Size(1400, 1100);
    await tester.pumpAndSettle();
    await openContactForm(tester);
    expect(find.descendant(of: byTestId('designer.width.note'), matching: find.text('desktop · 1024 px, scrolls')), findsOneWidget);
    expect(tester.getSize(byTestId('designer.pagebar.contactForm_tabs')).width, greaterThan(900), reason: 'drawn at 1024 px, wider than the pane of about 760 px');
  });

  testWidgets('Move to tab ▸ by the menu: one move into the page content, the page opens (DS3.10)', (tester) async {
    await pump(tester);
    await openContactForm(tester);
    await tester.ensureVisible(byTestId('designer.box.email'));
    await tester.pumpAndSettle();
    await tester.tap(byTestId('designer.box.email'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(byTestId('designer.menu.moveToPage'));
    await tester.pumpAndSettle();
    // the own page greyed
    expect(find.descendant(of: byTestId('designer.menu.moveToPage.tabDetails'), matching: find.text('it stands here')), findsOneWidget);
    await tester.tap(byTestId('designer.menu.moveToPage.tabTagsEvents'));
    await tester.pumpAndSettle();
    final move = link.calls.where((c) => c.operationName == 'MoveNodes').single.variables;
    expect(move['ids'], [505]);
    expect(move['parentId'], 1928);
    expect(move['slot'], 'content');
    expect(move['position'], isNull);
    expect(undoSteps.first, 'move email to tab tabTagsEvents');
  });

  testWidgets('dragging: held over a header the page opens; a drop on the header puts the piece at its end (DS3.10)', (tester) async {
    await pump(tester);
    await openContactForm(tester);
    final gesture = await tester.startGesture(tester.getCenter(byTestId('designer.box.kind')), kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(milliseconds: 50));
    await gesture.moveBy(const Offset(0, -20));
    await tester.pump();
    await gesture.moveTo(tester.getCenter(byTestId('designer.page.tabTagsEvents')));
    await tester.pump();
    await gesture.moveBy(const Offset(2, 0));
    await tester.pump(const Duration(milliseconds: 300));
    expect(byTestId('designer.box.tags'), findsNothing, reason: 'not yet');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(byTestId('designer.box.tags'), findsOneWidget, reason: 'the page opened after a moment');
    await gesture.moveTo(tester.getCenter(byTestId('designer.page.tabTagsEvents')));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    final move = link.calls.where((c) => c.operationName == 'MoveNodes').single.variables;
    expect(move['ids'], [423]);
    expect(move['parentId'], 1928);
    expect(move['slot'], 'content');
    expect(move['position'], 3);
  });

  Future<void> withKey(WidgetTester tester, LogicalKeyboardKey key, Future<void> Function() body) async {
    await tester.sendKeyDownEvent(key);
    await body();
    await tester.sendKeyUpEvent(key);
    await tester.pumpAndSettle();
  }

  Future<void> tapBox(WidgetTester tester, String code) async {
    await tester.tap(byTestId('designer.box.$code'));
    await tester.pumpAndSettle();
  }

  testWidgets('multi-select: Ctrl+click three, Delete: one dialog, one step "delete 3 pieces" (DS4.13)', (tester) async {
    await pump(tester);
    await openOverview(tester);
    await tapRow(tester, 'website');
    await designer(tester);
    await tapBox(tester, 'kind');
    await withKey(tester, LogicalKeyboardKey.controlLeft, () async {
      await tester.tap(byTestId('designer.box.active'));
      await tester.pump();
      await tester.tap(byTestId('designer.box.website'));
      await tester.pump();
    });
    expect(find.descendant(of: byTestId('designer.selectionBar'), matching: find.text('3 selected')), findsOneWidget);
    expect(byTestId('designer.batchPanel'), findsOneWidget);
    // Duplicate is offered for the selection since D4 (DS4.12); its test is 'Ctrl+D on a selection'
    await tester.tap(byTestId('designer.box.active'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.descendant(of: byTestId('designer.menu.duplicate'), matching: find.textContaining('comes with D4')), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    await tester.tap(byTestId('designer.selectionBar.delete'));
    await tester.pumpAndSettle();
    expect(byTestId('designer.delete.uses'), findsOneWidget);
    await tester.tap(byTestId('treeEditor.delete.ok'));
    await tester.pumpAndSettle();
    final del = link.calls.where((c) => c.operationName == 'DeleteNodes').single.variables;
    expect((del['ids'] as List).length, 3);
    expect(undoSteps.first, 'delete 3 pieces');
    expect(byTestId('designer.selectionBar'), findsNothing);
  });

  testWidgets('multi-select: Shift+click selects a range of one place; the batch panel sets Editable on all (DS4.13)', (tester) async {
    await pump(tester);
    await openOverview(tester);
    await tapRow(tester, 'website');
    await designer(tester);
    await tapBox(tester, 'kind');
    await withKey(tester, LogicalKeyboardKey.shiftLeft, () => tester.tap(byTestId('designer.box.nationality')));
    expect(find.descendant(of: byTestId('designer.selectionBar'), matching: find.text('3 selected')), findsOneWidget);
    // Mandatory is greyed: a Badge has none
    final mandatory = tester.widget<CheckboxListTile>(find.descendant(of: byTestId('designer.batch.mandatory'), matching: find.byType(CheckboxListTile)));
    expect(mandatory.onChanged, isNull);
    // Esc ends the selection
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(byTestId('designer.selectionBar'), findsNothing);
  });

  testWidgets('multi-select: a selection of two dragged into a Group moves as one step; a page change ends it (FD55 A, FD80 B)', (tester) async {
    await pump(tester);
    await openOverview(tester);
    await tapRow(tester, 'website');
    await designer(tester);
    await tapBox(tester, 'kind');
    await withKey(tester, LogicalKeyboardKey.controlLeft, () => tester.tap(byTestId('designer.box.website')));
    final gesture = await tester.startGesture(tester.getCenter(byTestId('designer.box.kind')), kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(milliseconds: 50));
    await gesture.moveBy(const Offset(0, 20));
    await tester.pump();
    await gesture.moveTo(tester.getCenter(byTestId('designer.gap.name_content.0')));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    final move = link.calls.where((c) => c.operationName == 'MoveNodes').single.variables;
    expect((move['ids'] as List).length, 2);
    expect(move['slot'], 'content');
    expect(move['position'], 0);
    expect(undoSteps.first, 'move 2 pieces into name_content');
  });

  testWidgets('multi-select: changing the page ends it (FD80 B)', (tester) async {
    await pump(tester);
    await openContactForm(tester);
    await tapBox(tester, 'kind');
    await withKey(tester, LogicalKeyboardKey.controlLeft, () => tester.tap(byTestId('designer.box.organisation')));
    expect(byTestId('designer.selectionBar'), findsOneWidget);
    await tester.tap(byTestId('designer.page.tabJobs'));
    await tester.pumpAndSettle();
    expect(byTestId('designer.selectionBar'), findsNothing);
  });

  testWidgets('multi-select in the tree: Shift+click selects the range of one place (DS4.13)', (tester) async {
    await pump(tester);
    await openOverview(tester);
    await tapRow(tester, 'kind');
    await designer(tester);
    await withKey(tester, LogicalKeyboardKey.shiftLeft, () => tapRow(tester, 'nationality'));
    expect(find.descendant(of: byTestId('designer.selectionBar'), matching: find.text('3 selected')), findsOneWidget);
    await withKey(tester, LogicalKeyboardKey.controlLeft, () => tapRow(tester, 'active'));
    expect(find.descendant(of: byTestId('designer.selectionBar'), matching: find.text('2 selected')), findsOneWidget);
  });

  testWidgets('wrap: greyed for kind + firstName (not side by side), no request (DS4.3)', (tester) async {
    await pump(tester);
    await openContactForm(tester);
    await tapBox(tester, 'kind');
    await withKey(tester, LogicalKeyboardKey.controlLeft, () => tester.tap(byTestId('designer.box.firstName')));
    await tester.tap(byTestId('designer.selectionBar.wrap'));
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: byTestId('designer.menu.wrap.Box.reason'),
            matching: find.text('not side by side in one place: kind stands in the Tab tabDetails, firstName stands in the Box name_row')),
        findsOneWidget);
    await tester.tap(byTestId('designer.menu.wrap.Box'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(link.calls.where((c) => c.operationName == 'WrapNodes'), isEmpty);
  });

  testWidgets('wrap one piece in a Group with a title: one step "wrap in Group", the code group (DS4.3)', (tester) async {
    await pump(tester);
    await openOverview(tester);
    await tapRow(tester, 'website');
    await designer(tester);
    await tester.tap(byTestId('designer.box.website'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(byTestId('designer.menu.wrap.Group'));
    await tester.pumpAndSettle();
    await tester.enterText(find.descendant(of: byTestId('designer.wrap.value'), matching: find.byType(TextField)), 'Web');
    await tester.tap(byTestId('designer.wrap.ok'));
    await tester.pumpAndSettle();
    final wrap = link.calls.where((c) => c.operationName == 'WrapNodes').single.variables;
    expect(wrap['ids'], [1667]);
    expect(wrap['kind'], 'Group');
    expect(wrap['code'], 'group');
    expect(wrap['values'], [{'typeCode': 'title', 'code': 'Web', 'enumValue': null}]);
    expect(undoSteps.first, 'wrap in Group');
  });

  testWidgets('unwrap a Group: the confirmation names its title; Ctrl+G wraps in a Group (DS4.3)', (tester) async {
    await pump(tester);
    await openOverview(tester);
    await tapRow(tester, 'website');
    await designer(tester);
    await tester.tap(byTestId('designer.box.name'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(byTestId('designer.menu.unwrap'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: byTestId('designer.unwrap'), matching: find.text('• the title "name"')), findsOneWidget);
    await tester.tap(byTestId('designer.unwrap.ok'));
    await tester.pumpAndSettle();
    final unwrap = link.calls.where((c) => c.operationName == 'UnwrapNode').single.variables;
    expect(unwrap['id'], 1663);
    expect(unwrap['keepRule'], isTrue);
    expect(undoSteps.first, 'unwrap name');

    await tapBox(tester, 'website');
    await withKey(tester, LogicalKeyboardKey.controlLeft, () => tester.sendKeyEvent(LogicalKeyboardKey.keyG));
    expect(byTestId('designer.wrap.value'), findsOneWidget);
  });

  test('unwrap: the rule tick counts the pieces without a rule; a Tab is greyed; wrap reasons (DS4.3)', () {
    final json = config();
    final f = (json['dataForms'] as List).firstWhere((f) => f['code'] == 'contactForm');
    final tabs = (f['tree']['content']['children'] as List).first as Map;
    tabs['visibilityRule'] = {'kind': 'VisibilityRule', 'code': 'contactForm_tabs_visibility', 'expressionRef': 'isPerson'};
    final form = model('contactForm', json: json);
    final info = unwrapInfo(form.boxByCode('contactForm_tabs')!);
    expect(info.goes, contains('the tabs Details, Addresses, Jobs & members, Tags & events'));
    expect(info.rule, 'isPerson');
    expect(info.ownRules, contains('jobs'), reason: 'jobs has the rule showJobs');
    expect(info.ruleTargets + info.ownRules.length, info.pieces.length);
    expect(unwrapGreyed(form.boxByCode('tabJobs')!), contains('use Move to tab or Delete'));
    expect(wrapGreyed([form.boxByCode('tabJobs')!], 'Group'), 'a tab stands only in a tab bar: tabJobs cannot be wrapped');
    expect(wrapGreyed([form.boxByCode('email')!, form.boxByCode('website')!], 'Grid'), isNull);
    final wizard = model('newEventWizard');
    final w = unwrapInfo(wizard.boxByCode('eventSteps')!);
    expect(w.goes, containsAll(['after Finish: eventForm', 'the summary of the last step']));
  });

  Future<void> openEventForm(WidgetTester tester) async {
    await expand(tester, 'default');
    await expand(tester, 'dataForms');
    await expand(tester, 'eventForm');
    await expand(tester, 'eventForm_content');
    await tapRow(tester, 'series');
    await designer(tester);
  }

  testWidgets('arrangement: name_row side by side on desktop with places between the cells, stacked on a phone (DS4.6)', (tester) async {
    await pump(tester);
    await openContactForm(tester);
    final first = tester.getTopLeft(byTestId('designer.box.firstName'));
    final last = tester.getTopLeft(byTestId('designer.box.lastName'));
    expect(first.dy, last.dy);
    expect(last.dx, greaterThan(first.dx));
    final gap = tester.getRect(byTestId('designer.gap.name_row.1'));
    expect(gap.left, greaterThanOrEqualTo(tester.getRect(byTestId('designer.box.firstName')).right - 1));
    expect(gap.width, greaterThanOrEqualTo(8));

    await tester.tap(byTestId('designer.width'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('phone').last);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(byTestId('designer.box.lastName')).dy, greaterThan(tester.getTopLeft(byTestId('designer.box.firstName')).dy));
  });

  testWidgets('handles: the span handle of year in when_grid saves one step; members height 1 → 2 (DS4.6)', (tester) async {
    await pump(tester);
    await openEventForm(tester);
    // when_grid: year and date in row 1
    expect(tester.getTopLeft(byTestId('designer.box.year')).dy, tester.getTopLeft(byTestId('designer.box.date')).dy);
    final handle = byTestId('designer.box.year.span');
    expect(find.descendant(of: handle, matching: find.text('span 1 ⇔')), findsOneWidget);
    await tester.drag(handle, const Offset(400, 0));
    await tester.pumpAndSettle();
    final hints = link.calls.where((c) => c.operationName == 'SetNodeHints').single.variables;
    expect(hints['id'], 1011);
    expect(hints['values'], [{'typeCode': 'columnSpan', 'code': '2', 'enumValue': null}]);
    expect(undoSteps.first, 'span of year');
    // no width badge in a grid, no height badge outside a filling form
    expect(byTestId('designer.box.year.width'), findsNothing);
  });

  testWidgets('handles: a table of a filling form shows its height share; a click steps 1 → 2 (DS4.6)', (tester) async {
    await pump(tester);
    await openContactForm(tester);
    await tester.tap(byTestId('designer.page.tabJobs'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: byTestId('designer.box.staff.height'), matching: find.text('height 2')), findsOneWidget);
    expect(find.descendant(of: byTestId('designer.box.members.height'), matching: find.text('height 1')), findsOneWidget);
    await tester.ensureVisible(byTestId('designer.box.members.height'));
    await tester.pumpAndSettle();
    await tester.tap(byTestId('designer.box.members.height'));
    await tester.pumpAndSettle();
    final hints = link.calls.where((c) => c.operationName == 'SetNodeHints').single.variables;
    expect(hints['values'], [{'typeCode': 'stretch', 'code': '2', 'enumValue': null}]);
    expect(undoSteps.first, 'height of members');
  });

  testWidgets('layout in the panel: name_row becomes a grid of 2 columns, one step (DS4.6)', (tester) async {
    await pump(tester);
    await openContactForm(tester);
    await tapBox(tester, 'name_row');
    final kind = byTestId('designer.layout.kind');
    await tester.ensureVisible(kind);
    await tester.pumpAndSettle();
    await tester.tap(kind);
    await tester.pumpAndSettle();
    await tester.tap(find.text('grid').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.descendant(of: byTestId('designer.layout.columns'), matching: find.byType(TextField)), '2');
    await tester.ensureVisible(byTestId('designer.layout.save'));
    await tester.pumpAndSettle();
    await tester.tap(byTestId('designer.layout.save'));
    await tester.pumpAndSettle();
    final layout = link.calls.where((c) => c.operationName == 'SetLayout').single.variables;
    expect(layout['ownerId'], 1931);
    expect(layout['slot'], isNull);
    expect(layout['kind'], 'GridLayout');
    expect(layout['values'], [{'typeCode': 'columns', 'code': '2', 'enumValue': null}]);
    expect(undoSteps.first, 'layout of name_row → grid');
  });

  testWidgets('layout in the panel: when_grid side by side confirms what goes; year greys its share (DS4.6)', (tester) async {
    await pump(tester);
    await openEventForm(tester);
    // year in a grid: the span counts, the share is ignored here
    await tapBox(tester, 'year');
    await tester.ensureVisible(byTestId('designer.hints'));
    await tester.pumpAndSettle();
    TextField field(String id) => tester.widget<TextField>(find.descendant(of: byTestId(id), matching: find.byType(TextField)));
    expect(field('designer.hints.columnSpan').enabled, isTrue);
    expect(field('designer.hints.stretch').enabled, isFalse);
    expect(find.text('ignored here: only side by side reads it'), findsOneWidget);

    await tapBox(tester, 'when_grid');
    await tester.ensureVisible(byTestId('designer.layout.kind'));
    await tester.pumpAndSettle();
    await tester.tap(byTestId('designer.layout.kind'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('side by side').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(byTestId('designer.layout.save'));
    await tester.pumpAndSettle();
    await tester.tap(byTestId('designer.layout.save'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: byTestId('designer.layout.replace'), matching: find.textContaining('These go: columns 2')),
        findsOneWidget);
    await tester.tap(byTestId('designer.layout.replace.ok'));
    await tester.pumpAndSettle();
    final layout = link.calls.where((c) => c.operationName == 'SetLayout').single.variables;
    expect(layout['ownerId'], 2039);
    expect(layout['kind'], 'HBoxLayout');
  });

  testWidgets('a path rule on an Input: "visible when email is set" saved as the rule path (FD81)', (tester) async {
    await pump(tester);
    await openOverview(tester);
    await tapRow(tester, 'website');
    await designer(tester);
    final path = byTestId('configEditor.rule.path');
    await tester.ensureVisible(path);
    await tester.pumpAndSettle();
    await tester.tap(path);
    await tester.pumpAndSettle();
    await tester.tap(find.text('email').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(byTestId('configEditor.save'));
    await tester.pumpAndSettle();
    await tester.tap(byTestId('configEditor.save'));
    await tester.pumpAndSettle();
    final save = link.calls.singleWhere((c) => c.operationName == 'SetChildValues');
    expect((save.variables['input'] as Map)['values'],
        [{'typeCode': 'VisibilityRule/VisibilityRulePath', 'code': 'email', 'enumValue': null}]);
  });

  testWidgets("the tidy-up after a container's rule: Apply is its own step (DS4.3, FD52 A)", (tester) async {
    await pump(tester);
    stepHurt = {'rules': [], 'fields': [], 'count': 0, 'capped': false, 'exampleId': null, 'exampleLabel': null};
    tidyUp = {
      'rule': 'showJobs',
      'note': null,
      'outRows': [{'piece': 'name_value', 'what': 'rule showJobs', 'reason': null}],
      'inRows': [],
      'kept': [{'piece': 'name_value', 'what': 'reload kind', 'reason': 'reloads its list'}],
    };
    await openOverview(tester);
    await tapRow(tester, 'name');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.tap(byTestId('pieceEditor.rule.expression'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('showJobs').last);
    await tester.pumpAndSettle();
    await tester.tap(byTestId('pieceEditor.save'));
    await tester.pumpAndSettle();
    if (byTestId('designer.ask.ok').evaluate().isNotEmpty) {
      await tester.tap(byTestId('designer.ask.ok'));
      await tester.pumpAndSettle();
    }
    expect(find.descendant(of: byTestId('designer.tidyUp.out'), matching: find.text('• name_value: rule showJobs')), findsOneWidget);
    expect(find.descendant(of: byTestId('designer.tidyUp.kept'), matching: find.textContaining('reloads its list')), findsOneWidget);
    await tester.tap(byTestId('designer.tidyUp.apply'));
    await tester.pumpAndSettle();
    final apply = link.calls.where((c) => c.operationName == 'ApplyRuleTidyUp').single.variables;
    expect(apply['containerId'], 1663);
    expect(undoSteps.first, 'tidy rules under Group name');
  });

  testWidgets('a Tabs has the normal Rules section: its rule is saved on the tab bar (FD86 A)', (tester) async {
    await pump(tester);
    await openContactForm(tester);
    // the bar's header (the middle of its box is a page's content)
    await tester.tapAt(tester.getTopLeft(byTestId('designer.box.contactForm_tabs')) + const Offset(30, 10));
    await tester.pumpAndSettle();
    expect(find.text('A rule on a whole tab bar comes later: give each tab its rule.'), findsNothing);
    final expression = byTestId('pieceEditor.rule.expression');
    await tester.ensureVisible(expression);
    await tester.pumpAndSettle();
    await tester.tap(expression);
    await tester.pumpAndSettle();
    await tester.tap(find.text('showJobs').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(byTestId('pieceEditor.save'));
    await tester.pumpAndSettle();
    await tester.tap(byTestId('pieceEditor.save'));
    await tester.pumpAndSettle();
    if (byTestId('designer.ask.ok').evaluate().isNotEmpty) {
      await tester.tap(byTestId('designer.ask.ok'));
      await tester.pumpAndSettle();
    }
    final save = link.calls.lastWhere((c) => c.operationName == 'SetChildValues');
    expect((save.variables['input'] as Map)['values'], [
      {'typeCode': 'VisibilityRule/VisibilityExpressionRef', 'code': 'showJobs', 'enumValue': null},
      {'typeCode': 'VisibilityRule/VisibilityRulePath', 'code': null, 'enumValue': null},
      {'typeCode': 'VisibilityRule/VisibilityRuleNegate', 'code': null, 'enumValue': null},
    ]);
  });

  testWidgets("a Group's panel: its properties, Rules, Title and Layout, and Save (D3b)", (tester) async {
    await pump(tester);
    await openOverview(tester);
    await tapRow(tester, 'website');
    await designer(tester);
    await tapBox(tester, 'name');
    expect(tester.takeException(), isNull);
    expect(byTestId('pieceEditor.rules'), findsOneWidget);
    expect(byTestId('designer.group.title'), findsOneWidget);
    expect(byTestId('designer.layout.kind'), findsOneWidget);
    expect(byTestId('pieceEditor.save'), findsOneWidget);
  });

  // ---------------------------------------------------------------------------
  // D4b (formDesigner.md DS4.9–DS4.12, DS4.21, DS4.22; phase D4b)
  // ---------------------------------------------------------------------------

  Future<void> ctrl(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(key);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
  }

  testWidgets('Ctrl+D on a selection: one paste after the last one, one step, the copies selected (DS4.12, b2)', (tester) async {
    await pump(tester);
    await openOverview(tester);
    await tapRow(tester, 'website');
    await designer(tester);
    await tapBox(tester, 'kind');
    await withKey(tester, LogicalKeyboardKey.controlLeft, () async {
      await tester.tap(byTestId('designer.box.active'));
      await tester.pump();
      await tester.tap(byTestId('designer.box.website'));
      await tester.pump();
    });
    pasteAdds = [
      for (final (i, c) in [(1801, 'kind2'), (1802, 'active2'), (1803, 'website2')])
        {'kind': 'DataFormElement', 'id': i, 'code': c, 'editor': 'INPUT_STRING', 'binding': 'website', 'editable': true},
    ];
    await ctrl(tester, LogicalKeyboardKey.keyD);
    final paste = link.calls.singleWhere((c) => c.operationName == 'Paste').variables;
    expect((paste['ids'] as List).length, 3);
    expect(paste['position'], 6, reason: 'right after website, the last of the six');
    expect((paste['edit'] as Map)['step'], 'duplicate 3 pieces');
    expect(link.calls.where((c) => c.operationName == 'CopyNode'), isEmpty);
    expect(find.descendant(of: byTestId('designer.selectionBar'), matching: find.text('3 selected')), findsOneWidget);
    for (final c in ['kind2', 'active2', 'website2']) {
      expect(byTestId('designer.box.$c'), findsOneWidget);
    }
  });

  Map<String, dynamic> withFormCopy(Map<String, dynamic> c, String from, String code, int id) {
    final forms = c['dataForms'] as List;
    final copy = jsonDecode(jsonEncode(forms.firstWhere((f) => f['code'] == from))) as Map<String, dynamic>;
    // new row ids (a copy is new rows)
    void renumber(Object? n) {
      if (n is Map) {
        if (n['id'] is int) n['id'] = (n['id'] as int) + 200000;
        if (n['ids'] is Map) (n['ids'] as Map).updateAll((_, v) => v is int ? v + 200000 : v);
        n.values.forEach(renumber);
      } else if (n is List) {
        n.forEach(renumber);
      }
    }
    renumber(copy);
    copy['id'] = id;
    copy['code'] = code;
    forms.add(copy);
    return c;
  }

  testWidgets('Duplicate for this place: per place in the banner, asks the code, the copy opens; undo opens the source (DS4.11, b3)', (tester) async {
    await pump(tester);
    formUses = [
      for (final (row, holder, owner) in [(3101, 'overview', 'menu'), (3102, 'staff', 'contactForm'), (3103, 'jobs', 'contactForm')])
        {'code': 'contactOverviewForm', 'kind': 'FORM', 'nodeId': row, 'holderId': 3001, 'holderCode': holder,
         'holderType': 'Table', 'ownerId': 420, 'ownerCode': owner, 'ownerType': 'DataForm', 'cleanedUp': false},
    ];
    await openOverview(tester);
    await tapRow(tester, 'website');
    await designer(tester);
    expect(byTestId('designer.banner.shared'), findsOneWidget);
    for (final row in [3101, 3102, 3103]) {
      expect(byTestId('designer.banner.duplicateFor.$row'), findsOneWidget);
    }
    configChange = (c) => withFormCopy(c, 'contactOverviewForm', 'contactOverviewForm2', 5000);
    // the session after the step: its undo names the new form
    undoTargets = [
      {'name': 'duplicate contactOverviewForm for staff', 'targetKind': 'FORM', 'targetId': 5000,
       'targetCode': 'contactOverviewForm2', 'nodeIds': [5000]},
    ];
    await tester.tap(byTestId('designer.banner.duplicateFor.3102'));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.descendant(of: byTestId('treeEditor.code'), matching: find.byType(TextField)));
    expect(field.controller!.text, 'contactOverviewForm2', reason: 'the smallest free number among the forms');
    await tester.tap(byTestId('treeEditor.code.ok'));
    await tester.pumpAndSettle();
    final dup = link.calls.singleWhere((c) => c.operationName == 'DuplicateFormForPlace').variables;
    expect(dup['useRowId'], 3102);
    expect(dup['newCode'], 'contactOverviewForm2');
    expect((dup['edit'] as Map)['step'], 'duplicate contactOverviewForm for staff');
    expect(find.textContaining('Form contactOverviewForm2'), findsOneWidget, reason: 'the copy opens');

    // undo while the copy is open: the source form opens again
    configChange = null;
    await tester.tap(byTestId('treeEditor.undo'));
    await tester.pumpAndSettle();
    expect(link.calls.where((c) => c.operationName == 'UndoEdit'), hasLength(1));
    expect(find.textContaining('Form contactOverviewForm2'), findsNothing);
    expect(find.textContaining('Form contactOverviewForm · '), findsOneWidget);
  });

  testWidgets('a select without a list: ⚠ on the canvas and in the panel, the choices with hints, Create list (DS4.9, FD87 D, b4)', (tester) async {
    await pump(tester, start: [
      {'kind': 'DataFormElement', 'id': 1710, 'code': 'partOf', 'editor': 'ENTITY_SELECT', 'binding': 'partOf', 'editable': true},
    ]);
    choiceLists['DataFormElement.entityProviderRef'] = [
      {'code': 'allContacts', 'offered': true, 'note': null, 'hint': 'no filter'},
      {'code': 'organisations', 'offered': true, 'note': null, 'hint': 'filter isOrganisation · used by partOf in contactForm'},
    ];
    choiceLists['DataFormElement.entityRendererRef'] = [
      {'code': 'contactName', 'offered': true, 'note': null, 'hint': 'used by partOf in contactForm'},
    ];
    await openOverview(tester);
    await tapRow(tester, 'website');
    await designer(tester);
    expect(byTestId('designer.box.partOf.noList'), findsOneWidget);
    expect(byTestId('designer.box.website.noList'), findsNothing, reason: 'no select');
    await tapBox(tester, 'partOf');
    expect(find.descendant(of: byTestId('designer.list.lacks'), matching: find.text('⚠ no list, no renderer')), findsOneWidget);
    final asked = link.calls.where((c) => c.operationName == 'ChoiceList').map((c) => c.variables).toList();
    expect(asked.map((v) => v['property']), containsAll(['entityProviderRef', 'entityRendererRef']));
    expect(asked.first['formId'], 1641);
    expect(asked.first['pieceId'], 1710);

    // all lists with their grey hints, nothing pre-selected (FD87 D)
    await tester.ensureVisible(byTestId('designer.list.provider'));
    await tester.tap(byTestId('designer.list.provider'));
    await tester.pumpAndSettle();
    expect(find.text('filter isOrganisation · used by partOf in contactForm'), findsWidgets);
    expect(find.text('no filter'), findsWidgets);
    await tester.tap(find.text('organisations').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(byTestId('designer.list.renderer'));
    await tester.tap(byTestId('designer.list.renderer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('contactName').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save').first);
    await tester.tap(find.text('Save').first);
    await tester.pumpAndSettle();
    final save = link.calls.lastWhere((c) => c.operationName == 'SetChildValues');
    expect((save.variables['input'] as Map)['values'], containsAll([
      {'typeCode': 'EntityProviderRef', 'code': 'organisations', 'enumValue': null},
      {'typeCode': 'EntityRendererRef', 'code': 'contactName', 'enumValue': null},
    ]));

    // Create list: one step named by the server
    await tapBox(tester, 'partOf');
    await tester.ensureVisible(byTestId('designer.list.create'));
    expect(find.descendant(of: byTestId('designer.list.create'), matching: find.text('Create list and renderer')), findsOneWidget);
    await tester.tap(byTestId('designer.list.create'));
    await tester.pumpAndSettle();
    final create = link.calls.singleWhere((c) => c.operationName == 'CreateListFor').variables;
    expect(create['inputId'], 1710);
    expect((create['edit'] as Map).containsKey('step'), isFalse);
  });

  testWidgets('a dropped reference field sends no list: the select asks for it (FD87 D, b4)', (tester) async {
    await pump(tester);
    extraAnswer = (name, vars) => name == 'FormBindingProposals'
        ? {'bindingProposals': {'entityLabel': 'Contact', 'completions': [
            {...completion('partOf', editor: 'ENTITY_SELECT', label: 'Part of'), 'leaf': false, 'referencedEntityType': 'CONTACT'},
          ], 'reverseLinks': []}}
        : null;
    await openOverview(tester);
    await tapRow(tester, 'website');
    await designer(tester);
    await tester.tap(byTestId('designer.field.partOf'));
    await tester.pumpAndSettle();
    await tester.tap(byTestId('designer.gap.6'));
    await tester.pumpAndSettle();
    final insert = link.calls.singleWhere((c) => c.operationName == 'InsertNode').variables['input'] as Map;
    final types = [for (final v in insert['values'] as List) (v as Map)['typeCode']];
    expect(types, isNot(contains('EntityProviderRef')));
    expect(types, isNot(contains('EntityRendererRef')));
    expect(types, isNot(contains('ReloadOnChangeOf')));
  });

  test('inline forms: the box line, the embedded form faint inside, the link "set by the server" (DS4.21, b5)', () {
    final phones = model('contactForm').boxByCode('phones')!;
    expect(phones.title, 'Inline forms · phones · phoneNumberForm · link contact · at most 3');
    expect(phones.embedded.map((p) => p.code), containsAll(['contact', 'type', 'country', 'number']));
    expect(phones.embedded.firstWhere((p) => p.code == 'contact').setByServer, isTrue);
    expect(phones.embedded.where((p) => p.setByServer).length, 1);
    expect(model('tContactWizard').boxByCode('tCwPhonesRef')!.title,
        'Inline forms · tCwPhonesRef · phoneNumberForm · link contact · at least 1');
  });

  Future<void> openPhones(WidgetTester tester) async {
    await openContactForm(tester);
    await expand(tester, 'contactForm_tabs');
    await expand(tester, 'tabAddresses');
    await expand(tester, 'tabAddresses_content');
    await tapRow(tester, 'phones');
  }

  testWidgets('inline forms: the box and the panel with form and link as choices; the limit question, Cancel sends nothing (DS4.21, b5)', (tester) async {
    await pump(tester);
    choiceLists['FormRef.form'] = [
      {'code': 'phoneNumberForm', 'offered': true, 'note': 'link contact', 'hint': null},
      {'code': 'employmentForm', 'offered': true, 'note': 'link employee or employer', 'hint': null},
      {'code': 'contactForm', 'offered': false, 'note': 'contactForm would show itself: contactForm → contactForm', 'hint': null},
    ];
    await openPhones(tester);
    expect(find.text('Inline forms · phones · phoneNumberForm · link contact · at most 3'), findsOneWidget);
    expect(find.text('contact: set by the server'), findsOneWidget);
    expect(byTestId('designer.box.phones.embedded.number'), findsOneWidget);
    final asked = link.calls.where((c) => c.operationName == 'ChoiceList').map((c) => c.variables).toList();
    expect(asked.map((v) => '${v['kind']}.${v['property']}').toSet(), {'FormRef.form'});
    expect(asked.first['pieceId'], 552);
    expect(asked.first['formId'], 420);

    // the form choices with their grey lines; a form that would show itself greyed
    await tester.ensureVisible(byTestId('pieceEditor.prop.form'));
    await tester.tap(byTestId('pieceEditor.prop.form'));
    await tester.pumpAndSettle();
    expect(find.text('link employee or employer'), findsWidgets);
    expect(find.text('contactForm would show itself: contactForm → contactForm'), findsWidgets);
    await tester.tap(find.text('employmentForm').last);
    await tester.pumpAndSettle();
    // the link: the links of the chosen form, none picked among two
    await tester.tap(byTestId('pieceEditor.prop.link'));
    await tester.pumpAndSettle();
    expect(byTestId('pieceEditor.prop.link.employee'), findsWidgets);
    expect(byTestId('pieceEditor.prop.link.employer'), findsWidgets);
    await tester.tap(find.text('employer').last);
    await tester.pumpAndSettle();

    // at most 1: the question first; Cancel saves nothing
    stepHurt = {'rules': [], 'fields': ['phones'], 'count': 4, 'capped': false, 'exampleId': 9,
      'exampleLabel': 'Austrian Chess Federation', 'exampleCount': 2};
    await tester.enterText(find.descendant(of: byTestId('pieceEditor.prop.max'), matching: find.byType(TextField)), '1');
    await tester.pumpAndSettle();
    await tester.ensureVisible(byTestId('pieceEditor.save'));
    await tester.tap(byTestId('pieceEditor.save'));
    await tester.pumpAndSettle();
    expect(byTestId('designer.ask.limit'), findsOneWidget);
    expect(find.text('phones: at most 1.'), findsOneWidget);
    expect(find.text('In this database 4 contacts have more phones, for example Austrian Chess Federation (2 phones). '
        'They cannot be saved until a phone is removed.'), findsOneWidget);
    final hurt = link.calls.singleWhere((c) => c.operationName == 'StepHurt').variables['input'] as Map;
    expect(hurt['formRefId'], 552);
    expect(hurt['max'], 1);
    expect(hurt.containsKey('min'), isFalse);
    await tester.tap(byTestId('designer.ask.cancel'));
    await tester.pumpAndSettle();
    expect(link.calls.where((c) => c.operationName == 'SetChildValues'), isEmpty);

    await tester.tap(byTestId('pieceEditor.save'));
    await tester.pumpAndSettle();
    await tester.tap(byTestId('designer.ask.ok'));
    await tester.pumpAndSettle();
    final save = link.calls.singleWhere((c) => c.operationName == 'SetChildValues');
    expect((save.variables['input'] as Map)['values'], containsAll([
      {'typeCode': 'FormRefForm', 'code': 'employmentForm', 'enumValue': null},
      {'typeCode': 'FormRefLink', 'code': 'employer', 'enumValue': null},
      {'typeCode': 'FormRefMax', 'code': '1', 'enumValue': null},
    ]));
  });

  testWidgets('adding inline forms asks form, then link; a form that would show itself is greyed, nothing sent (DS4.21, b5)', (tester) async {
    await pump(tester);
    choiceLists['FormRef.form'] = [
      {'code': 'phoneNumberForm', 'offered': true, 'note': 'link contact', 'hint': null},
      {'code': 'contactForm', 'offered': false, 'note': 'contactForm would show itself: contactForm → contactForm', 'hint': null},
      {'code': 'tContactWizard', 'offered': false, 'note': 'a wizard form opens only from ＋ Add of a list', 'hint': null},
    ];
    await openOverview(tester);
    await tapRow(tester, 'website');
    await designer(tester);
    await tester.tap(byTestId('designer.gap.6.plus'));
    await tester.pumpAndSettle();
    await tester.tap(byTestId('designer.plus.kind.FormRef'));
    await tester.pumpAndSettle();
    expect(byTestId('designer.addInlineForms'), findsOneWidget);
    expect(find.text('contactForm would show itself: contactForm → contactForm'), findsOneWidget);
    expect(find.text('a wizard form opens only from ＋ Add of a list'), findsOneWidget);
    await tester.tap(byTestId('designer.addInlineForms.form.contactForm'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.descendant(of: byTestId('designer.addInlineForms.ok'), matching: find.byType(FilledButton))).onPressed,
        isNull, reason: 'a greyed form cannot be picked');
    await tester.tap(byTestId('designer.addInlineForms.form.phoneNumberForm'));
    await tester.pumpAndSettle();
    expect(byTestId('designer.addInlineForms.link.contact'), findsOneWidget);
    await tester.tap(byTestId('designer.addInlineForms.ok'));
    await tester.pumpAndSettle();
    final insert = link.calls.singleWhere((c) => c.operationName == 'InsertNode').variables['input'] as Map;
    expect(insert['typeCode'], 'FormRef');
    expect(insert['code'], 'phoneNumber');
    expect(insert['values'], [
      {'typeCode': 'FormRefForm', 'code': 'phoneNumberForm', 'enumValue': null},
      {'typeCode': 'FormRefLink', 'code': 'contact', 'enumValue': null},
    ]);
  });

  testWidgets("the embedded form's banner: a line per use as inline forms; the link Input marked (DS4.11, b6)", (tester) async {
    await pump(tester);
    extraAnswer = (name, vars) => name == 'ConfigUses' && vars['code'] == 'phoneNumberForm' && vars['formId'] == null
        ? {'configUses': [
            for (final (holder, owner, id) in [('phones', 'contactForm', 552), ('tRefPhones', 'tFormRefs', 101033)])
              {'code': 'phoneNumberForm', 'kind': 'FORM', 'typeCode': 'FormRefForm', 'nodeId': id + 4, 'holderId': id,
               'holderCode': holder, 'holderType': 'FormRef', 'ownerId': 1, 'ownerCode': owner, 'ownerType': 'DataForm',
               'cleanedUp': false},
          ]}
        : null;
    await openPhones(tester);
    // a double-click on the inline forms opens the embedded form
    await tester.tap(byTestId('designer.box.phones'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(byTestId('designer.box.phones'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Form phoneNumberForm'), findsOneWidget);
    expect(byTestId('designer.banner.inlineForms.phones'), findsOneWidget);
    expect(byTestId('designer.banner.inlineForms.tRefPhones'), findsOneWidget);
    expect(find.text('shown as inline forms in phones (contactForm): contact is not drawn there; '
        'Tables, inline forms and buttons are left out'), findsOneWidget);
    expect(byTestId('designer.box.contact.notDrawn'), findsOneWidget);
    expect(byTestId('designer.box.number.notDrawn'), findsNothing);
  });

  /// Performs [action] on the node of test id [id] (or its first descendant
  /// offering it), as the web engine does with the accessibility layer on: a
  /// click arrives as a semantic tap (FD89), a focus action can precede it (FD91).
  void semanticAction(WidgetTester tester, String id, SemanticsAction action) {
    final node = find.semantics.byPredicate((n) => n.identifier == id).evaluate().single;
    SemanticsNode? offering(SemanticsNode n) {
      if (n.getSemanticsData().hasAction(action)) return n;
      SemanticsNode? found;
      n.visitChildren((c) {
        found ??= offering(c);
        return found == null;
      });
      return found;
    }
    final target = offering(node)!;
    tester.semantics.performAction(find.semantics.byPredicate((n) => identical(n, target)), action);
  }

  void semanticTap(WidgetTester tester, String id) => semanticAction(tester, id, SemanticsAction.tap);

  testWidgets('with the accessibility layer on, two semantic taps on inline forms open the embedded form; one only selects (FD89 A)', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);
    await openPhones(tester);
    expect(find.textContaining('Form phoneNumberForm'), findsNothing);
    semanticTap(tester, 'designer.box.phones');
    await tester.pumpAndSettle();
    expect(find.textContaining('Form phoneNumberForm'), findsNothing, reason: 'one tap selects');
    await tester.pump(const Duration(milliseconds: 50));
    semanticTap(tester, 'designer.box.phones');
    await tester.pumpAndSettle();
    expect(find.textContaining('Form phoneNumberForm'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the canvas takes the keyboard after the switch to Designer: Ctrl+C at once; back in Tree the tree has it (FD91 A)', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);
    await openOverview(tester);
    await tapRow(tester, 'website');
    // with the accessibility layer on the click gives the mode button the focus, then taps it
    void onButton(SemanticsAction action) => semanticAction(tester, 'editor.mode.designer', action);
    onButton(SemanticsAction.focus);
    await tester.pump();
    onButton(SemanticsAction.tap);
    await tester.pumpAndSettle();
    expect(byTestId('designer.form'), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'designer canvas');
    await ctrl(tester, LogicalKeyboardKey.keyC);
    expect(find.text('1 piece copied'), findsOneWidget, reason: 'no click on the canvas first');

    await tester.tap(byTestId('editor.mode.tree'));
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'config tree');
    semantics.dispose();
  });

  test("a Step's code from its label (DS4.10 G14, b7)", () {
    expect(stepCodeFrom('Notes', {'seriesAndYear'}), 'notes');
    expect(stepCodeFrom('Series and year', {}), 'seriesAndYear');
    expect(stepCodeFrom('Notes', {'notes'}), 'notes2');
    expect(stepCodeFrom(null, {'step1'}), 'step2');
    expect(stepCodeFrom('  ', {}), 'step1');
  });

  /// The demo's list Events for newEventWizard's banner (DS4.10).
  Map<String, dynamic> withEventLists(Map<String, dynamic> c, {String? addForm}) {
    c['entityProviders'] = [...(c['entityProviders'] as List), {'id': 95000, 'code': 'allEvents', 'entityType': 'EVENT'}];
    c['viewNodes'] = [
      {'id': 96000, 'code': 'events', 'type': 'ENTITY_LIST', 'label': 'Events', 'entityProviderRef': 'allEvents',
       'dataFormRef': 'eventForm', 'addFormRef': addForm},
    ];
    return c;
  }

  Future<void> openWizard(WidgetTester tester) async {
    await expand(tester, 'default');
    await expand(tester, 'dataForms');
    await expand(tester, 'newEventWizard');
    await expand(tester, 'newEventWizard_content');
    await tapRow(tester, 'eventSteps');
    await designer(tester);
  }

  testWidgets("the Wizard's panel: after Finish with 'none'; the banner 'used by ＋ Add of the list Events' (DS4.10, b7)", (tester) async {
    await pump(tester, change: (c) => withEventLists(c, addForm: 'newEventWizard'));
    choiceLists['Wizard.afterFinish'] = [{'code': 'eventForm', 'offered': true, 'note': null, 'hint': null}];
    extraAnswer = (name, vars) => name == 'ConfigUses' && vars['code'] == 'newEventWizard' && vars['formId'] == null
        ? {'configUses': [
            {'code': 'newEventWizard', 'kind': 'FORM', 'typeCode': 'ViewNodeAddFormRef', 'nodeId': 96001, 'holderId': 96000,
             'holderCode': 'events', 'holderType': 'ViewNode', 'ownerId': 96000, 'ownerCode': 'events', 'ownerType': 'ViewNode',
             'cleanedUp': false},
          ]}
        : null;
    await openWizard(tester);
    expect(find.descendant(of: byTestId('designer.banner.wizardUses'), matching: find.text('used by ＋ Add of the list Events')),
        findsOneWidget);
    expect(byTestId('designer.banner.unopened'), findsNothing);
    expect(byTestId('pieceEditor.prop.summary'), findsOneWidget);
    await tester.ensureVisible(byTestId('pieceEditor.prop.afterFinish'));
    await tester.tap(byTestId('pieceEditor.prop.afterFinish'));
    await tester.pumpAndSettle();
    expect(byTestId('pieceEditor.prop.afterFinish.none'), findsWidgets);
    expect(find.text('none: back to the list'), findsWidgets);
    expect(byTestId('pieceEditor.prop.afterFinish.newEventWizard'), findsNothing);
    await tester.tap(byTestId('pieceEditor.prop.afterFinish.none').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(byTestId('pieceEditor.save'));
    await tester.tap(byTestId('pieceEditor.save'));
    await tester.pumpAndSettle();
    final save = link.calls.singleWhere((c) => c.operationName == 'SetChildValues');
    expect((save.variables['input'] as Map)['values'], [
      {'typeCode': 'WizardAfterFinish', 'code': null, 'enumValue': null},
    ]);
  });

  testWidgets("an unused wizard form: 'use for ＋ Add of a list' names the lists of its entity (DS4.10, b7)", (tester) async {
    await pump(tester, change: (c) => withEventLists(c, addForm: 'eventForm'));
    await openWizard(tester);
    expect(byTestId('designer.banner.unopened'), findsNothing);
    expect(find.descendant(of: byTestId('designer.banner.useForAdd.events'), matching: find.text('Events (replaces eventForm)')),
        findsOneWidget);
    await tester.tap(byTestId('designer.banner.useForAdd.events'));
    await tester.pumpAndSettle();
    final set = link.calls.singleWhere((c) => c.operationName == 'SetChildValues').variables;
    expect((set['input'] as Map)['id'], 96000);
    expect((set['input'] as Map)['values'], [
      {'typeCode': 'ViewNodeAddFormRef', 'code': 'newEventWizard', 'enumValue': null},
    ]);
    expect((set['edit'] as Map)['step'], 'use newEventWizard for ＋ Add of events');
  });

  testWidgets('a new Step from the bar ＋ takes its code from the label "Notes" (DS4.10 G14, b7)', (tester) async {
    await pump(tester);
    await openWizard(tester);
    await tester.tap(byTestId('designer.pagebar.eventSteps.add'));
    await tester.pumpAndSettle();
    await tester.enterText(find.descendant(of: byTestId('requiredValues.value.label'), matching: find.byType(TextField)), 'Notes');
    await tester.pumpAndSettle();
    await tester.tap(byTestId('requiredValues.ok'));
    await tester.pumpAndSettle();
    final input = link.calls.singleWhere((c) => c.operationName == 'InsertNode').variables['input'] as Map;
    expect(input['typeCode'], 'Step');
    expect(input['code'], 'notes');
    expect(input['values'], [{'typeCode': 'StepLabel', 'code': 'Notes', 'enumValue': null}]);
  });

  testWidgets("the only Step: Delete greyed 'a wizard needs a step' in the menu and by Del (DS4.10 G14, b7)", (tester) async {
    await pump(tester, change: (c) {
      final f = (c['dataForms'] as List).firstWhere((f) => f['code'] == 'newEventWizard');
      final wizard = (f['tree']['content']['children'] as List).first as Map;
      (wizard['children'] as List).removeRange(1, 3);
      return c;
    });
    await openWizard(tester);
    await tester.tap(byTestId('designer.page.seriesAndYear'));
    await tester.pumpAndSettle();
    await tester.tap(byTestId('designer.page.seriesAndYear'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.descendant(of: byTestId('designer.menu.delete'), matching: find.text('a wizard needs a step: delete the wizard form instead')),
        findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(byTestId('designer.delete.inside'), findsNothing);
    expect(link.calls.where((c) => c.operationName == 'DeleteNode'), isEmpty);
  });

  testWidgets('New wizard from this form: the dialog from the proposal, 2 of 4 steps ticked; Create opens it, undo the source (DS4.22, b8)', (tester) async {
    await pump(tester);
    wizardProposal = {
      'code': 'contactOverviewFormWizard', 'label': 'New Contact overview',
      'steps': [
        {'label': 'Details', 'code': 'details', 'ticked': true, 'reason': null, 'pieces': [
          {'id': 1643, 'code': 'kind', 'ticked': true, 'reason': null},
          {'id': 1650, 'code': 'created', 'ticked': false, 'reason': 'set by the server'},
        ]},
        {'label': 'Addresses', 'code': 'addresses', 'ticked': true, 'reason': null, 'pieces': [
          {'id': 552, 'code': 'phones', 'ticked': true, 'reason': null},
          {'id': 560, 'code': 'addresses', 'ticked': false, 'reason': 'left out: a table needs a saved record'},
        ]},
        {'label': 'Jobs & members', 'code': 'jobsMembers', 'ticked': false, 'reason': 'only tables', 'pieces': [
          {'id': 570, 'code': 'jobs', 'ticked': false, 'reason': 'left out: a table needs a saved record'},
        ]},
        {'label': 'Tags & events', 'code': 'tagsEvents', 'ticked': false, 'reason': 'only tables', 'pieces': []},
      ],
      'leftOut': [{'piece': 'date', 'what': 'reload on year removed', 'reason': 'year not copied'}],
    };
    await openOverview(tester);
    await tapRow(tester, 'website');
    await designer(tester);
    await tester.tap(byTestId('designer.form'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(byTestId('designer.menu.newWizard'));
    await tester.pumpAndSettle();
    expect(link.calls.singleWhere((c) => c.operationName == 'WizardProposal').variables['formId'], 1641);
    expect(byTestId('designer.newWizard'), findsOneWidget);
    Checkbox tick(int i) => tester.widget<Checkbox>(find.descendant(of: byTestId('designer.newWizard.step.$i.tick'), matching: find.byType(Checkbox)));
    expect([for (var i = 0; i < 4; i++) tick(i).value], [true, true, false, false]);
    expect(find.descendant(of: byTestId('designer.newWizard.step.2.reason'), matching: find.text('only tables')), findsOneWidget);
    expect(find.text('created (set by the server)'), findsOneWidget);
    expect(find.text('addresses (left out: a table needs a saved record)'), findsOneWidget);
    expect(find.text('date: reload on year removed (year not copied)'), findsOneWidget);
    final code = tester.widget<TextField>(find.descendant(of: byTestId('designer.newWizard.code'), matching: find.byType(TextField)));
    expect(code.controller!.text, 'contactOverviewFormWizard');
    // rename step 2
    await tester.enterText(find.descendant(of: byTestId('designer.newWizard.step.1.label'), matching: find.byType(TextField)), 'Phones');
    await tester.pumpAndSettle();

    configChange = (c) => withFormCopy(c, 'contactOverviewForm', 'contactOverviewFormWizard', 5100);
    undoTargets = [
      {'name': 'new wizard contactOverviewFormWizard from contactOverviewForm', 'targetKind': 'FORM', 'targetId': 5100,
       'targetCode': 'contactOverviewFormWizard', 'nodeIds': [5100]},
    ];
    await tester.tap(byTestId('designer.newWizard.ok'));
    await tester.pumpAndSettle();
    final made = link.calls.singleWhere((c) => c.operationName == 'NewWizardFromForm').variables;
    expect(made['formId'], 1641);
    expect(made['code'], 'contactOverviewFormWizard');
    expect(made['label'], 'New Contact overview');
    expect(made['steps'], [
      {'label': 'Details', 'ids': [1643]},
      {'label': 'Phones', 'ids': [552]},
    ]);
    expect(find.textContaining('Form contactOverviewFormWizard'), findsOneWidget);

    configChange = null;
    await tester.tap(byTestId('treeEditor.undo'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Form contactOverviewForm · '), findsOneWidget);
  });

  testWidgets("the Form's panel offers New wizard from this form (DS4.22, b8)", (tester) async {
    await pump(tester);
    await expand(tester, 'default');
    await expand(tester, 'dataForms');
    await tapRow(tester, 'eventForm');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(byTestId('designer.form.newWizard'), findsOneWidget);
  });


  Future<void> scrollTreeUp(WidgetTester tester) async {
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(tester.getCenter(find.byType(ListView).first)));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, -3000)));
    await tester.pumpAndSettle();
  }

  Map<String, dynamic> withDetailsPiece(Map<String, dynamic> c, Map<String, dynamic> piece) {
    final f = (c['dataForms'] as List).firstWhere((f) => f['code'] == 'contactForm');
    final tabs = (f['tree']['content']['children'] as List).first as Map;
    final details = (tabs['children'] as List).first as Map;
    ((details['content'] as Map)['children'] as List).add(piece);
    return c;
  }

  testWidgets('copy and paste into another form: the plan, one step, the "please check" list and marks, one undo (DS4.12, b1)', (tester) async {
    await pump(tester);
    await openOverview(tester);
    await tapRow(tester, 'website');
    await designer(tester);
    await tapBox(tester, 'website');
    await ctrl(tester, LogicalKeyboardKey.keyC);
    expect(find.text('1 piece copied'), findsOneWidget);
    // the ＋ of a quiet place offers the clipboard first
    await tester.tap(byTestId('designer.gap.6.plus'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: byTestId('designer.plus.paste'), matching: find.text('Paste 1 piece here')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    // another form: contactForm, right after the selected Box born_row
    // (the tree mode on the way: the Form's panel in the designer's narrow
    // sidebar overflows, a finding of D4b)
    await tester.tap(byTestId('editor.mode.tree'));
    await tester.pumpAndSettle();
    await scrollTreeUp(tester);
    await expand(tester, 'contactForm');
    await expand(tester, 'contactForm_content');
    await tapRow(tester, 'contactForm_tabs');
    await designer(tester);
    await tapBox(tester, 'born_row');
    pastePlan = {'allowed': true, 'reason': null, 'removedReloads': ['website2: reload on kind removed (not in contactForm)'],
      'pieces': [
        {'sourceCode': 'website', 'code': 'website2', 'line': 'TWIN',
         'words': 'two pieces on one value (website): website writes it, website2 is read-only'},
      ]};
    configChange = (c) => withDetailsPiece(c,
        {'kind': 'DataFormElement', 'id': 1810, 'code': 'website2', 'editor': 'INPUT_STRING', 'binding': 'website', 'editable': true});
    await ctrl(tester, LogicalKeyboardKey.keyV);
    final plan = link.calls.singleWhere((c) => c.operationName == 'PastePlan').variables;
    expect(plan['ids'], [1667]);
    final paste = link.calls.singleWhere((c) => c.operationName == 'Paste').variables;
    expect(paste['ids'], [1667]);
    expect(paste['parentId'], plan['parentId']);
    expect(paste['position'], plan['position']);
    expect((paste['edit'] as Map).containsKey('step'), isFalse, reason: 'the server names the step');
    expect(byTestId('designer.pleaseCheck'), findsOneWidget);
    expect(byTestId('designer.pleaseCheck.website2'), findsOneWidget);
    expect(find.text('website2: reload on kind removed (not in contactForm)'), findsOneWidget);
    expect(byTestId('designer.box.website2.check'), findsOneWidget);
    // a line closes on its own
    await tester.tap(byTestId('designer.pleaseCheck.website2.close'));
    await tester.pumpAndSettle();
    expect(byTestId('designer.pleaseCheck.website2'), findsNothing);
    expect(byTestId('designer.box.website2.check'), findsNothing);

    configChange = null;
    await tester.tap(byTestId('treeEditor.undo'));
    await tester.pumpAndSettle();
    expect(link.calls.where((c) => c.operationName == 'UndoEdit'), hasLength(1));
  });

  testWidgets('Paste greyed for a Step into a Group, nothing sent; a deleted source: copy again (DS4.12, b1)', (tester) async {
    await pump(tester);
    await openOverview(tester);
    await tapRow(tester, 'website');
    await scrollTreeUp(tester);
    await expand(tester, 'newEventWizard');
    await expand(tester, 'newEventWizard_content');
    await tapRow(tester, 'eventSteps');
    await designer(tester);
    await tester.tap(byTestId('designer.page.seriesAndYear'));
    await tester.pumpAndSettle();
    await ctrl(tester, LogicalKeyboardKey.keyC);
    expect(find.text('1 piece copied'), findsOneWidget);
    await scrollTreeUp(tester);
    await tapRow(tester, 'website');
    await tester.tap(byTestId('designer.box.name'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.descendant(of: byTestId('designer.menu.paste'), matching: find.text('a step stands only in a wizard')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await ctrl(tester, LogicalKeyboardKey.keyV);
    expect(link.calls.where((c) => c.operationName == 'PastePlan'), isEmpty);
    expect(find.descendant(of: byTestId('designer.refusal'), matching: find.text('a step stands only in a wizard')), findsOneWidget);

    // a piece that fits, deleted since: nothing pasted
    await tapBox(tester, 'kind');
    await ctrl(tester, LogicalKeyboardKey.keyC);
    extraAnswer = (name, vars) => name == 'PastePlan' ? {'__errors': [{'message': 'row 1643 no longer exists'}]} : null;
    await tapBox(tester, 'website');
    await ctrl(tester, LogicalKeyboardKey.keyV);
    expect(find.descendant(of: byTestId('designer.refusal'), matching: find.text('description was deleted since you copied it: copy again')),
        findsOneWidget);
    expect(link.calls.where((c) => c.operationName == 'Paste'), isEmpty);
  });
}
