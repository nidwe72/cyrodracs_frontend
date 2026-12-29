// Renderer pieces in a form (renderables.md RN10, RN3.4; phase 3-6): a
// display piece is drawn from what the evaluation filled for it, under its
// hint label; a Group that holds fields draws its frame, its title (filled)
// and its fields, and hidden it hides them; a change of a field a piece
// names evaluates the form again; the Preview dims a hidden piece.
import 'package:cyrodracs_frontend/basic/form_renderer_view.dart';
import 'package:cyrodracs_frontend/core/description.dart';
import 'package:cyrodracs_frontend/models/data_form_element.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';
import '../support/finders.dart';

Map<String, dynamic> _filled(String plain, Map<String, dynamic> piece) => {
      'plain': plain,
      'filled': {
        'v': 1,
        'kind': 'EntityRenderer',
        'code': piece['code'],
        'layout': {'kind': 'VBoxLayout'},
        'children': [piece],
      },
    };

final _badge = _filled('PERSON', {
  'kind': 'Badge',
  'code': 'kind',
  'tone': 'PRIMARY',
  'children': ['PERSON'],
});

final _title = _filled('Organisation', {
  'kind': 'Box',
  'code': 'org',
  'layout': {'kind': 'HBoxLayout'},
  'children': [
    {'kind': 'run', 'spans': [{'text': 'Organisation', 'role': 'title'}]},
  ],
});

FormDescription _form() {
  final website = ElementDescription(key: 'website', label: 'website', type: DataFormElementType.inputString, editable: true);
  final kind = ElementDescription(key: 'kindField', label: 'kind', type: DataFormElementType.inputString, editable: true);
  final badge = const PieceDescription(kind: 'Badge', key: 'kind', hintLabel: 'Kind', reloadOnChangeOf: ['kindField']);
  final group = PieceDescription(
      kind: 'Group', key: 'org', frame: 'card', holdsFields: true, children: [website], reloadOnChangeOf: const ['kindField']);
  return FormDescription.tree('f',
      entityValue: 'CONTACT',
      content: FormContentDescription(code: 'f_content', children: [kind, website], nodes: [kind, badge, group]));
}

void main() {
  var orgVisible = true;
  var evaluations = 0;
  FakeLink install() => installFakeGraphQl((op, vars) {
        if (op != 'Evaluate') return null;
        evaluations++;
        return {
          'evaluateDataForm': {
            'elements': [
              {'key': 'kind', 'value': {'visible': true, 'filled': _badge}},
              {'key': 'org', 'value': {'visible': orgVisible, 'filled': orgVisible ? _title : null}},
            ],
          },
        };
      });

  Future<void> pump(WidgetTester tester, {bool preview = false}) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: FormRendererView(form: _form(), entityId: 1, initialValues: const {}, preview: preview)))));
    await tester.pumpAndSettle();
  }

  setUp(() {
    orgVisible = true;
    evaluations = 0;
  });

  testWidgets('a display piece is drawn from its filled render under its hint label', (tester) async {
    install();
    await pump(tester);
    expect(byTestId('field.f.kind'), findsOneWidget);
    expect(find.text('Kind'), findsOneWidget);
    expect(find.text('PERSON', findRichText: true), findsOneWidget);
  });

  testWidgets('a Group that holds a field draws its title and the field', (tester) async {
    install();
    await pump(tester);
    expect(byTestId('field.f.org'), findsOneWidget);
    expect(find.text('Organisation', findRichText: true), findsOneWidget);
    expect(byTestId('field.f.website'), findsOneWidget);
  });

  testWidgets('a hidden Group hides its fields', (tester) async {
    orgVisible = false;
    install();
    await pump(tester);
    expect(byTestId('field.f.org'), findsNothing);
    expect(byTestId('field.f.website'), findsNothing);
    expect(byTestId('field.f.kind'), findsOneWidget);
  });

  testWidgets('a change of a field a piece names evaluates the form again', (tester) async {
    install();
    await pump(tester);
    final before = evaluations;
    await tester.enterText(find.descendant(of: byTestId('field.f.kindField'), matching: find.byType(TextField)), 'x');
    await tester.pumpAndSettle();
    expect(evaluations, greaterThan(before));
  });

  testWidgets('the Preview dims a hidden Group with the crossed-out eye', (tester) async {
    orgVisible = false;
    install();
    await pump(tester, preview: true);
    expect(byTestId('field.f.org.hidden'), findsOneWidget);
    expect(byTestId('field.f.website.hidden'), findsOneWidget, reason: 'its field is hidden with it');
  });
}
