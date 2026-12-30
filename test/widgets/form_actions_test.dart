// A form's actions (renderables.md RN10, RN15.16 "3-7 built"; parley P20 A,
// P97 A; phase 3-7): the actions slot the server fills from the flags Save
// (on by default) and Delete (off by default) and an Action stored in the
// content are drawn by one button path: Save validates and saves, Delete asks
// first and then calls the caller's delete (the list's), a stored Action runs
// what its type says with its own word and look.
import 'package:cyrodracs_frontend/basic/form_renderer_view.dart';
import 'package:cyrodracs_frontend/core/description.dart';
import 'package:cyrodracs_frontend/models/data_form_element.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';
import '../support/finders.dart';

FormDescription _form({List<ActionDescription>? actions, bool storedAction = false}) {
  final street = ElementDescription(key: 'street', label: 'street', type: DataFormElementType.inputString, editable: true);
  const stored = ActionDescription(key: 'saveAgain', type: 'SAVE', label: 'Save the address', style: 'NORMAL');
  return FormDescription.tree('f',
      entityValue: 'ADDRESS',
      content: FormContentDescription(
          code: 'f_content', children: [street], nodes: [street, if (storedAction) stored]),
      actions: actions);
}

const _save = ActionDescription(key: 'f_save', type: 'SAVE', style: 'PRIMARY', framework: true);
const _delete = ActionDescription(key: 'f_delete', type: 'DELETE', style: 'DESTRUCTIVE', framework: true);

void main() {
  late FakeLink link;
  setUp(() => link = installFakeGraphQl((op, vars) => op == 'SaveFormData'
      ? {'saveDataFormData': {'entityId': 1, 'success': true, 'message': null, 'issues': []}}
      : null));

  Future<void> pump(WidgetTester tester, FormDescription form,
      {int? entityId = 1, Future<String?> Function()? onDelete, bool preview = false}) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: FormRendererView(
                    form: form, entityId: entityId, initialValues: const {}, onDelete: onDelete, preview: preview)))));
    await tester.pumpAndSettle();
  }

  testWidgets('a form without actions in its description keeps its one Save ("Submit")', (tester) async {
    await pump(tester, _form());
    expect(byTestId('form.f.save'), findsOneWidget);
    expect(find.text('Submit'), findsOneWidget);
    expect(byTestId('form.f.delete'), findsNothing);
  });

  testWidgets('the flag Delete adds Delete; it asks first and then calls the delete', (tester) async {
    var deleted = 0;
    await pump(tester, _form(actions: const [_save, _delete]), onDelete: () async {
      deleted++;
      return null;
    });
    expect(byTestId('form.f.save'), findsOneWidget);
    expect(byTestId('form.f.delete'), findsOneWidget);
    await tester.tap(byTestId('form.f.delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete this record? It cannot be undone.'), findsOneWidget);
    await tester.tap(byTestId('dialog.cancel'));
    await tester.pumpAndSettle();
    expect(deleted, 0, reason: 'cancelled: nothing deleted');
    await tester.tap(byTestId('form.f.delete'));
    await tester.pumpAndSettle();
    await tester.tap(byTestId('dialog.confirm'));
    await tester.pumpAndSettle();
    expect(deleted, 1);
  });

  testWidgets('a refused delete shows why under the buttons', (tester) async {
    await pump(tester, _form(actions: const [_save, _delete]), onDelete: () async => 'still used by 2 rows');
    await tester.tap(byTestId('form.f.delete'));
    await tester.pumpAndSettle();
    await tester.tap(byTestId('dialog.confirm'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Not deleted: still used by 2 rows'), findsOneWidget);
  });

  testWidgets('no Delete for a new record, without a delete or in the Preview', (tester) async {
    Future<String?> ok() async => null;
    await pump(tester, _form(actions: const [_save, _delete]), entityId: null, onDelete: ok);
    expect(byTestId('form.f.delete'), findsNothing, reason: 'a new record');
    await pump(tester, _form(actions: const [_save, _delete]));
    expect(byTestId('form.f.delete'), findsNothing, reason: 'opened without a list or table');
    await pump(tester, _form(actions: const [_save, _delete]), onDelete: ok, preview: true);
    expect(byTestId('form.f.delete'), findsNothing, reason: 'the Preview');
    expect(byTestId('form.f.save'), findsNothing, reason: 'the Preview has no Save (DS3.5)');
  });

  testWidgets('the flag Save off: no Save button', (tester) async {
    await pump(tester, _form(actions: const []));
    expect(byTestId('form.f.save'), findsNothing);
    expect(find.text('Submit'), findsNothing);
  });

  testWidgets('a stored Action is drawn in the content with its word and runs its type (Save)', (tester) async {
    await pump(tester, _form(storedAction: true));
    expect(byTestId('form.f.action.saveAgain'), findsOneWidget);
    expect(find.text('Save the address'), findsOneWidget);
    final button = tester.widget<TextButton>(
        find.descendant(of: byTestId('form.f.action.saveAgain'), matching: find.byType(TextButton)));
    expect(button, isNotNull, reason: 'style NORMAL: a flat button');
    await tester.tap(byTestId('form.f.action.saveAgain'));
    await tester.pumpAndSettle();
    expect(link.calls.where((c) => c.operationName == 'SaveFormData'), isNotEmpty, reason: 'it saved');
  });
}
