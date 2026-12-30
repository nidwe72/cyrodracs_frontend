// A form's title slot (0.9.0, decision REL-fixes2 A): read from the tree like
// a table's title, filled by the evaluation under the slot's code and drawn
// above the content (test id `form.<f>.title`), in a wizard above the step
// bar; nothing when the slot is not stored or the evaluation fills nothing;
// a FormRef's child (embedded) never draws it.
import 'dart:convert';
import 'dart:io';

import 'package:cyrodracs_frontend/basic/form_renderer_view.dart';
import 'package:cyrodracs_frontend/core/configured_forms.dart';
import 'package:cyrodracs_frontend/core/description.dart';
import 'package:cyrodracs_frontend/core/models/app_config_node.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';
import '../support/finders.dart';

Map<String, dynamic> _filled(String code, String text) => {
      'plain': text,
      'filled': {
        'v': 1,
        'kind': 'EntityRenderer',
        'code': code,
        'layout': {'kind': 'HBoxLayout'},
        'children': [
          {'kind': 'Box', 'code': code, 'layout': {'kind': 'HBoxLayout'}, 'children': [text]},
        ],
      },
    };

void main() {
  final config = (jsonDecode(File('test/fixtures/demo_forms.json').readAsStringSync()) as Map<String, dynamic>)['appConfig']
      as Map<String, dynamic>;
  final forms = ConfiguredForms(AppConfigNode.fromJson(config));

  /// The evaluation: [titles] filled under their codes, entity selects empty.
  void install(Map<String, String> titles) => installFakeGraphQl((op, vars) => switch (op) {
        'Evaluate' => {
            'evaluateDataForm': {
              'elements': [
                for (final t in titles.entries) {'key': t.key, 'value': {'visible': true, 'filled': _filled(t.key, t.value)}},
              ],
            },
          },
        'CheckDataForm' => {'checkDataForm': <dynamic>[]},
        _ => null,
      });

  Future<void> pump(WidgetTester tester, Widget view) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: view)));
    await tester.pumpAndSettle();
  }

  test("eventForm's title slot is read as a piece keyed by its code", () {
    final title = forms.form('eventForm')!.title;
    expect((title?.kind, title?.key), ('FormTitle', 'eventForm_title'));
    expect(forms.form('contactForm')!.title, isNull, reason: 'contactForm stores no title');
    final json = forms.form('eventForm')!.toJson();
    expect(FormDescription.fromJson(json).title?.key, 'eventForm_title', reason: 'round trip');
    expect(forms.form('contactForm')!.toJson().containsKey('title'), isFalse);
  });

  testWidgets("eventForm draws its title above the content", (tester) async {
    install({'eventForm_title': 'Event'});
    await pump(tester, FormRendererView(form: forms.form('eventForm')!));
    final title = byTestId('form.eventForm.title');
    expect(title, findsOneWidget);
    expect(find.descendant(of: title, matching: find.text('Event')), findsOneWidget);
    final firstField = find.byType(TextFormField).first;
    expect(tester.getTopLeft(title).dy, lessThan(tester.getTopLeft(firstField).dy));
    // the text role title: the type token title, medium weight
    final style = DefaultTextStyle.of(tester.element(find.text('Event'))).style;
    expect((style.fontSize, style.fontWeight), (16, FontWeight.w500));
  });

  testWidgets('a title the evaluation fills with nothing is not drawn', (tester) async {
    install(const {});
    await pump(tester, FormRendererView(form: forms.form('eventForm')!));
    expect(byTestId('form.eventForm.title'), findsNothing);
  });

  testWidgets('a form without a title draws none', (tester) async {
    install({'eventForm_title': 'Event'});
    await pump(tester, FormRendererView(form: forms.form('contactForm')!));
    expect(byTestId('form.contactForm.title'), findsNothing);
  });

  testWidgets("a FormRef's child (embedded) draws no title", (tester) async {
    install({'eventForm_title': 'Event'});
    await pump(tester, SingleChildScrollView(child: FormRendererView(form: forms.form('eventForm')!, embedded: true)));
    expect(byTestId('form.eventForm.title'), findsNothing);
    expect(find.text('Event'), findsNothing);
  });

  testWidgets("a wizard draws its title above the step bar", (tester) async {
    final w = forms.form('newEventWizard')!;
    final titled = FormDescription.tree(w.code,
        entityValue: w.entityValue,
        content: w.content,
        actions: w.actions,
        title: const PieceDescription(kind: 'FormTitle', key: 'newEventWizard_title'));
    install({'newEventWizard_title': 'New event'});
    await pump(tester, FormRendererView(form: titled));
    final title = byTestId('form.newEventWizard.title');
    expect(title, findsOneWidget);
    expect(tester.getTopLeft(title).dy, lessThan(tester.getTopLeft(byTestId('form.newEventWizard.wizard')).dy));
  });
}
