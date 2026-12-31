@Tags(['golden'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:cyrodracs_frontend/basic/form_renderer_view.dart';
import 'package:cyrodracs_frontend/core/configured_forms.dart';
import 'package:cyrodracs_frontend/core/models/app_config_node.dart';
import 'package:cyrodracs_frontend/core/tokens.dart';
import 'package:cyrodracs_frontend/theme/token_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bootstrap5/flutter_bootstrap5.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';
import '../support/finders.dart';

/// Goldens of two configured forms of the demo (renderables.md RN15.10,
/// phase 3-4), light: `forms/contactForm.png` (input fields, selects, a
/// radio group and the form's tables, among them the form as its own row
/// form) and `forms/employmentForm.png` (selects, a month picker, mandatory
/// marks, a read-only field). The forms are read by [ConfiguredForms] from
/// the demo's answer `test/fixtures/demo_forms.json` (written by the demo
/// test FormTreeTransportTest), a new record on a backend whose first
/// evaluation gives the entity selects empty option lists and nothing else.
///
/// The pictures were taken on the library before the form description
/// became a tree (commit 6b0008b, which read the flat elements) and are
/// unchanged since: the tree draws the same forms (old = new, RN15.12).
/// Fonts and theme as in `rendered_view_golden_test.dart`. Update (only for
/// an intended change of the look): `flutter test --update-goldens
/// test/goldens/form_golden_test.dart`.
void main() {
  setUpAll(() async {
    final dir = '${Directory.current.path}/test/goldens/fonts';
    Future<ByteData> bytes(String file) async =>
        ByteData.sublistView(await File('$dir/$file').readAsBytes());
    final roboto = FontLoader('Roboto');
    for (final f in ['Roboto-Light.ttf', 'Roboto-Regular.ttf', 'Roboto-Italic.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']) {
      roboto.addFont(bytes(f));
    }
    await roboto.load();
    await (FontLoader('MaterialIcons')..addFont(bytes('MaterialIcons-Regular.otf'))).load();
  });

  ThemeData theme() {
    final t = tokenThemeData(DesignTokens.standard, ScreenData.fallBack());
    const r = TextStyle(fontFamily: 'Roboto');
    const families = TextTheme(
      displayLarge: r, displayMedium: r, displaySmall: r,
      headlineLarge: r, headlineMedium: r, headlineSmall: r,
      titleLarge: r, titleMedium: r, titleSmall: r,
      bodyLarge: r, bodyMedium: r, bodySmall: r,
      labelLarge: r, labelMedium: r, labelSmall: r,
    );
    return t.copyWith(textTheme: families.merge(t.textTheme));
  }

  final config = (jsonDecode(File('test/fixtures/demo_forms.json').readAsStringSync()) as Map<String, dynamic>)['appConfig']
      as Map<String, dynamic>;
  final forms = ConfiguredForms(AppConfigNode.fromJson(config));

  // The first evaluation gives every entity select its (empty) option list,
  // as the server does for a plain select; nothing else
  Map<String, dynamic>? backend(String op, Map<String, dynamic> vars) {
    if (op != 'Evaluate') return null;
    final code = (vars['input'] as Map)['dataFormCode'] as String;
    return {
      'evaluateDataForm': {
        'elements': [
          for (final e in forms.form(code)!.elements)
            if (e.type.name == 'entitySelect') {'key': e.key, 'value': {'visible': true, 'options': <dynamic>[]}},
        ],
      },
    };
  }

  for (final code in ['contactForm', 'employmentForm']) {
    testWidgets('the demo form $code matches its golden (light)', (tester) async {
      installFakeGraphQl(backend);
      tester.view.physicalSize = const Size(1000, 3400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      const key = ValueKey('form');
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Container(key: key, color: Colors.white, child: FormRendererView(form: forms.form(code)!)),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await expectLater(find.byKey(key), matchesGoldenFile('forms/$code.png'));
    });
  }

  // eventForm with its title (0.9.0, decision REL-fixes2 A): the title slot
  // "Event" drawn above the content in the text role title, the year, date
  // and times in the Box when_grid with its GridLayout of 2 columns. New
  // picture (forms/eventForm.png); the evaluation fills the title as the
  // server renders a slot (a Box with its words). Phase D3b
  // (formDesigner.md DS4.6): the same form with `year` across both columns
  // by its span hint (forms/eventForm_yearSpan2.png): 2026 alone in row 1,
  // then the date and 10:00, then 16:30.
  Map<String, dynamic> withYearSpan(int span) {
    final c = jsonDecode(jsonEncode(config)) as Map<String, dynamic>;
    final f = (c['dataForms'] as List).firstWhere((f) => f['code'] == 'eventForm');
    void walk(Object? n) {
      if (n is Map) {
        if (n['code'] == 'year' && n['kind'] == 'DataFormElement') {
          n['hints'] = {'kind': 'LayoutHints', 'code': 'year_hints', 'stretch': 0, 'columnSpan': span};
        }
        n.values.forEach(walk);
      } else if (n is List) {
        n.forEach(walk);
      }
    }
    walk(f['tree']);
    return c;
  }

  for (final (file, eventForms) in [
    ('eventForm', forms),
    ('eventForm_yearSpan2', ConfiguredForms(AppConfigNode.fromJson(withYearSpan(2)))),
  ]) {
  testWidgets('the demo form eventForm with its title matches its golden $file (light)', (tester) async {
    installFakeGraphQl((op, vars) {
      final answer = backend(op, vars);
      if (answer == null) return null;
      final elements = (answer['evaluateDataForm'] as Map)['elements'] as List;
      elements.add({
        'key': 'eventForm_title',
        'value': {
          'visible': true,
          'filled': {
            'plain': 'Event',
            'filled': {
              'v': 1,
              'kind': 'EntityRenderer',
              'code': 'eventForm_title',
              'layout': {'kind': 'VBoxLayout', 'spacing': 'small', 'margins': 'none', 'alignment': 'start'},
              'children': [
                {
                  'kind': 'Box',
                  'code': 'eventForm_title',
                  'layout': {'kind': 'HBoxLayout', 'spacing': 'small', 'margins': 'none', 'alignment': 'center', 'wrap': false},
                  'children': ['Event'],
                },
              ],
            },
          },
        },
      });
      return answer;
    });
    tester.view.physicalSize = const Size(1000, 1100);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    const key = ValueKey('form');
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: Container(
              key: key,
              color: Colors.white,
              child: FormRendererView(
                  form: eventForms.form('eventForm')!,
                  initialValues: const {'series': 2, 'year': 2026, 'date': '2026-03-14', 'start': '10:00', 'end': '16:30'})),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(byTestId('form.eventForm.title'), findsOneWidget);
    await expectLater(find.byKey(key), matchesGoldenFile('forms/$file.png'));
  });
  }

  // contactOverviewForm on two stored contacts (phase 3-6, renderables.md
  // RN15.13): since V0076 its five display elements are pieces (an Alert, a
  // Badge, a StatusDot, a Chip and a Group card) drawn from what the demo's
  // evaluation filled for them (the fixture demo_overview_evaluation.json,
  // written by the demo test FormTreeTransportTest). The pictures before,
  // drawn by the display elements from the record's values, are kept in
  // forms/before/ (taken on the library before 3-6): the same texts, tones
  // and labels; the status dot now says "active" (its word pair, which the
  // demo app's registry gave the old status dot).
  final evaluations = jsonDecode(File('test/fixtures/demo_overview_evaluation.json').readAsStringSync())
      as Map<String, dynamic>;
  final overview = <int, Map<String, dynamic>>{
    3: {'kind': 'ORGANISATION', 'name': 'Chess Club Graz', 'active': true, 'note': 'Older than its federation', 'website': null},
    11: {'kind': 'PERSON', 'name': 'Berger, Anna', 'active': true, 'note': null, 'website': null},
  };
  for (final id in overview.keys) {
    testWidgets('the demo form contactOverviewForm on contact $id matches its golden (light)', (tester) async {
      installFakeGraphQl((op, vars) => op != 'Evaluate' ? null : evaluations['$id'] as Map<String, dynamic>);
      tester.view.physicalSize = const Size(1000, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      const key = ValueKey('form');
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Container(
                key: key,
                color: Colors.white,
                child: FormRendererView(form: forms.form('contactOverviewForm')!, entityId: id, initialValues: overview[id])),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await expectLater(find.byKey(key), matchesGoldenFile('forms/contactOverviewForm_$id.png'));
    });
  }

  // A FormRef (phase 3-10, renderables.md RN15.16 "3-10 built", P135 A): the
  // test form tFormRefs on contact 1, tRefPhones with its stored phone and
  // one added (unsaved) card, "+ Add" off at its max with "2 of at most 2";
  // tRefMin hidden by the evaluation. New picture of 3-10
  // (forms/tFormRefs.png).
  testWidgets('the test form tFormRefs with a stored and an added child matches its golden (light)', (tester) async {
    installFakeGraphQl((op, vars) => switch (op) {
          'Evaluate' => {
              'evaluateDataForm': {
                'elements': [
                  {'key': 'tRefMin', 'value': {'visible': false}},
                  if ((vars['input'] as Map)['dataFormCode'] == 'phoneNumberForm')
                    {'key': 'country', 'value': {'visible': true, 'options': <dynamic>[]}},
                ],
              },
            },
          'GridData' => {
              'gridData': {
                'items': [
                  {'id': 7}
                ],
                'totalCount': 1,
              },
            },
          'LoadFormData' => {
              'dataFormData': {
                'values': {'contact': 1, 'type': 'MOBILE', 'number': '0664 123 4567', 'preferred': true},
              },
            },
          'LoadFormDefaults' => {
              'dataFormDefaults': {'values': {'preferred': false}},
            },
          'CheckDataForm' => {'checkDataForm': <dynamic>[]},
          _ => null,
        });
    tester.view.physicalSize = const Size(1000, 1300);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    const key = ValueKey('form');
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: Container(
              key: key,
              color: Colors.white,
              child: FormRendererView(
                  form: forms.form('tFormRefs')!, entityId: 1, initialValues: const {'newsletter': true, 'note': null})),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(byTestId('form.tFormRefs.formRef.tRefPhones.add'));
    await tester.pumpAndSettle();
    await expectLater(find.byKey(key), matchesGoldenFile('forms/tFormRefs.png'));
  });
  // A Wizard (phase 3-11, renderables.md RN15.16 "3-11 built", P136 A): the
  // demo's newEventWizard on its first step (the step bar, Cancel, Back off,
  // Next) and on its last step after two Nexts (the summary of the steps
  // before, Finish). New pictures of 3-11 (forms/newEventWizard.png,
  // forms/newEventWizard_last.png).
  testWidgets('the demo wizard newEventWizard matches its goldens on its first and last step (light)', (tester) async {
    installFakeGraphQl((op, vars) => switch (op) {
          'CheckDataForm' => {'checkDataForm': <dynamic>[]},
          _ => backend(op, vars),
        });
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    const key = ValueKey('form');
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme(),
      home: Scaffold(
        body: Container(
            key: key,
            color: Colors.white,
            child: FormRendererView(
                form: forms.form('newEventWizard')!,
                initialValues: const {'series': 2, 'year': 2027, 'date': '2027-05-08', 'start': '09:30', 'end': '17:45'})),
      ),
    ));
    await tester.pumpAndSettle();
    await expectLater(find.byKey(key), matchesGoldenFile('forms/newEventWizard.png'));
    for (var i = 0; i < 2; i++) {
      await tester.tap(byTestId('form.newEventWizard.wizard.next'));
      await tester.pumpAndSettle();
    }
    expect(byTestId('form.newEventWizard.step.priceAndCapacity.content'), findsOneWidget);
    await expectLater(find.byKey(key), matchesGoldenFile('forms/newEventWizard_last.png'));
  });
}
