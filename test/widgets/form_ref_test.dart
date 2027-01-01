// FormRef, one form inside another (renderables.md RN15.16 "3-10 built";
// parley P33, P44, P135 A; phase 3-10), on the demo's test form tFormRefs
// from the fixture `test/fixtures/demo_forms.json`: tRefPhones embeds
// phoneNumberForm (many, at most 2), tRefMin the same form (at least 1).
// A stored child is loaded through the FormRef's rows and the child form's
// own load; "+ Add" puts an unsaved card in, off at the limit max with
// "2 of at most 2"; ✕ on a stored child strikes it through ("Undo") and
// it goes with Save as a removal; the outer Save sends the children as
// pendingChildren with their entityId; a hidden FormRef sends nothing; a
// FormRef below its min blocks Save with its message.
import 'dart:convert';
import 'dart:io';

import 'package:cyrodracs_frontend/core/models/app_config_node.dart';
import 'package:cyrodracs_frontend/basic/form_renderer_view.dart';
import 'package:cyrodracs_frontend/core/configured_forms.dart';
import 'package:cyrodracs_frontend/core/description.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';
import '../support/finders.dart';

void main() {
  final config = (jsonDecode(File('test/fixtures/demo_forms.json').readAsStringSync()) as Map<String, dynamic>)['appConfig']
      as Map<String, dynamic>;
  final forms = ConfiguredForms(AppConfigNode.fromJson(config));

  /// The fake backend: contact 1 has the phone 7 (in both FormRefs: one link);
  /// [hidden] the FormRefs the evaluation hides.
  FakeLink install({Set<String> hidden = const {}, bool minHasRow = true}) => installFakeGraphQl((op, vars) {
        switch (op) {
          case 'Evaluate':
            return {
              'evaluateDataForm': {
                'elements': [
                  for (final h in hidden) {'key': h, 'value': {'visible': false}},
                ],
              },
            };
          case 'GridData':
            final input = vars['input'] as Map;
            final withRow = input['elementCode'] == 'tRefPhones' || minHasRow;
            return {
              'gridData': {
                'items': withRow ? [{'id': 7}] : <Map<String, dynamic>>[],
                'totalCount': withRow ? 1 : 0,
              },
            };
          case 'LoadFormData':
            return {
              'dataFormData': {
                'values': {'contact': 1, 'type': 'MOBILE', 'number': '0664 1', 'preferred': false},
              },
            };
          case 'LoadFormDefaults':
            return {
              'dataFormDefaults': {'values': {'preferred': false}},
            };
          case 'CheckDataForm':
            return {'checkDataForm': <Map<String, dynamic>>[]};
          case 'SaveFormData':
            return {
              'saveDataFormData': {'success': true, 'error': null, 'data': {'entityId': 1}},
            };
        }
        return null;
      });

  Future<void> pump(WidgetTester tester, {bool preview = false, int? entityId = 1}) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: FormRendererView(
              form: forms.form('tFormRefs')!,
              entityId: entityId,
              preview: preview,
              initialValues: const {'newsletter': true, 'note': 'n'}),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Finder textFieldOf(String id) => find.descendant(of: byTestId(id), matching: find.byType(TextField)).first;

  testWidgets('the description: a FormRef with the embedded form, no link field, its limits', (tester) async {
    final form = forms.form('tFormRefs')!;
    expect(form.elements.map((e) => e.key), isNot(contains('tRefPhones')), reason: 'a FormRef is a node, not an input');
    final refs = form.content.nodes.whereType<FormRefDescription>().toList();
    expect(refs.map((r) => r.key), ['tRefPhones', 'tRefMin']);
    final phones = refs.first;
    expect((phones.form, phones.link, phones.many, phones.min, phones.maxOrNull), ('phoneNumberForm', 'contact', true, 0, 2));
    expect(refs.last.min, 1);
    expect(phones.embedded!.elements.map((e) => e.key), isNot(contains('contact')), reason: 'the link Input is left out');
    expect(phones.embedded!.elements.map((e) => e.key), contains('number'));
  });

  testWidgets('a stored child, + Add up to max, ✕ strikes a stored child through, Save sends them all',
      (tester) async {
    final link = install(hidden: {'tRefMin'});
    await pump(tester);
    const ref = 'form.tFormRefs.formRef.tRefPhones';
    expect(byTestId(ref), findsOneWidget);
    expect(byTestId('$ref.child.0'), findsOneWidget, reason: 'the stored phone 7');
    expect(byTestId('field.tFormRefs.tRefPhones.0.number'), findsOneWidget);
    expect(byTestId('form.tFormRefs.tRefPhones.0'), findsOneWidget, reason: "the child's form by its test scope");
    expect(byTestId('field.tFormRefs.tRefPhones.0.contact'), findsNothing, reason: 'the link is not drawn');
    expect(byTestId('form.tFormRefs.formRef.tRefMin'), findsNothing, reason: 'hidden');

    await tester.tap(byTestId('$ref.add'));
    await tester.pumpAndSettle();
    expect(byTestId('$ref.child.1'), findsOneWidget);
    expect(find.descendant(of: byTestId('$ref.child.1'), matching: find.text('unsaved')), findsOneWidget);
    expect(find.text('2 of at most 2'), findsOneWidget);
    final add = tester.widget<TextButton>(find.descendant(of: byTestId('$ref.add'), matching: find.byWidgetPredicate((w) => w is TextButton)));
    expect(add.onPressed, isNull, reason: 'off at the limit max');

    await tester.enterText(textFieldOf('field.tFormRefs.tRefPhones.1.number'), '0664 2');
    await tester.pumpAndSettle();
    await tester.tap(byTestId('$ref.child.0.remove'));
    await tester.pumpAndSettle();
    expect(byTestId('$ref.child.0.undo'), findsOneWidget, reason: 'struck through, deleted with Save');

    // the new phone has no type yet (mandatory): its card shows the message, a line under Save names it
    await tester.tap(byTestId('form.tFormRefs.save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('an entry has a message'), findsOneWidget);
    expect(link.calls.where((c) => c.operationName == 'SaveFormData'), isEmpty);
    await tester.tap(find.descendant(of: byTestId('field.tFormRefs.tRefPhones.1.type'), matching: find.byWidgetPredicate((w) => w is Radio)).first);
    await tester.pumpAndSettle();

    await tester.tap(byTestId('form.tFormRefs.save'));
    await tester.pumpAndSettle();
    final save = link.calls.where((c) => c.operationName == 'SaveFormData').lastOrNull;
    expect(save, isNotNull, reason: '${link.calls.map((c) => c.operationName).toList()} '
        '${find.textContaining('Not saved').evaluate().map((e) => (e.widget as Text).data).toList()}');
    final children = ((save!.variables['input'] as Map)['pendingChildren'] as List).cast<Map>();
    expect(children.length, 2, reason: children.toString());
    final removed = children.firstWhere((c) => c['entityId'] == 7);
    expect(removed['remove'], isTrue);
    expect(removed['sourceElementCode'], 'tRefPhones');
    final added = children.firstWhere((c) => c['entityId'] == null);
    expect(added['dataFormCode'], 'phoneNumberForm');
    expect((added['values'] as Map)['number'], '0664 2');
  });

  testWidgets('a FormRef below its min blocks Save with its message; a hidden one sends nothing', (tester) async {
    final link = install(hidden: {'tRefPhones'}, minHasRow: false);
    await pump(tester);
    expect(byTestId('form.tFormRefs.formRef.tRefMin'), findsOneWidget);
    expect(find.text('No entries.'), findsOneWidget);
    await tester.tap(byTestId('form.tFormRefs.save'));
    await tester.pumpAndSettle();
    expect(byTestId('form.tFormRefs.formRef.tRefMin.message'), findsOneWidget);
    expect(link.calls.where((c) => c.operationName == 'SaveFormData'), isEmpty);
  });

  testWidgets("the designer's Preview of a saved record shows its stored children read-only; a new record loads none (FD88 A)",
      (tester) async {
    var link = install(hidden: {'tRefMin'});
    await pump(tester, preview: true);
    const ref = 'form.tFormRefs.formRef.tRefPhones';
    expect(byTestId('$ref.child.0'), findsOneWidget, reason: 'the stored phone 7');
    expect(find.descendant(of: byTestId('$ref.child.0'), matching: find.textContaining('0664 1')), findsWidgets);
    expect(find.descendant(of: byTestId('$ref.child.0'), matching: find.byType(TextField)), findsNothing,
        reason: 'read-only in the Preview');
    expect(byTestId('$ref.add'), findsNothing, reason: 'the Preview never saves');
    expect(byTestId('$ref.child.0.remove'), findsNothing);
    expect(link.calls.where((c) => c.operationName == 'GridData'), isNotEmpty);

    // a new record: nothing to fetch, the title only
    link = install(hidden: {'tRefMin'});
    await tester.pumpWidget(const SizedBox());
    await pump(tester, preview: true, entityId: null);
    expect(byTestId(ref), findsOneWidget);
    expect(byTestId('$ref.child.0'), findsNothing);
    expect(link.calls.where((c) => c.operationName == 'GridData'), isEmpty);
  });
}
