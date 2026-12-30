// A Wizard of Steps (renderables.md RN10, RN15.16 "3-11 built"; parley P23 A,
// P136 A; formDesigner.md DS4.10, FD14 A; phase 3-11): the step bar shows the steps,
// Next checks only the current step (a mandatory field of a later step does
// not stop it; a rule's message from the server does), Back keeps what was
// typed, a visited step opens from the bar, the last step starts with a
// summary and Finish saves; a refused Finish opens the first step with an
// error and marks it; Cancel asks after a change; on a phone the bar is one
// line "Step n of m" and the buttons stay at the bottom.
import 'package:cyrodracs_frontend/basic/form_renderer_view.dart';
import 'package:cyrodracs_frontend/core/description.dart';
import 'package:cyrodracs_frontend/models/data_form_element.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';
import '../support/finders.dart';

ElementDescription _input(String key, {bool mandatory = false}) =>
    ElementDescription(key: key, label: key, type: DataFormElementType.inputString, editable: true, mandatory: mandatory);

FormDescription _wizardForm({bool summary = true}) {
  final series = _input('series', mandatory: true);
  final year = _input('year');
  final venue = _input('venue');
  final price = _input('price', mandatory: true);
  PieceDescription step(String key, String label, List<FormNodeDescription> nodes) =>
      PieceDescription(kind: 'Step', key: key, label: label, holdsFields: true, children: nodes, layout: const PieceLayoutDescription('FormLayout'));
  final wizard = PieceDescription(kind: 'Wizard', key: 'steps', holdsFields: true, summary: summary, afterFinish: 'eventForm', children: [
    step('first', 'Series and year', [series, year]),
    step('second', 'When and where', [venue]),
    step('third', 'Price', [price]),
  ]);
  return FormDescription.tree('w',
      entityValue: 'EVENT',
      content: FormContentDescription(code: 'w_content', children: [series, year, venue, price], nodes: [wizard]));
}

void main() {
  late List<String> ops;
  Map<String, String> serverMessages = {};
  void install() {
    ops = [];
    serverMessages = {};
    installFakeGraphQl((op, vars) {
      ops.add(op);
      return switch (op) {
        'Evaluate' => {
            'evaluateDataForm': {'elements': <dynamic>[]}
          },
        'CheckDataForm' => {
            'checkDataForm': [
              for (final m in serverMessages.entries) {'element': m.key, 'message': m.value}
            ]
          },
        'SaveFormData' => {
            'saveDataFormData': {
              'success': true,
              'error': null,
              'data': {'entityId': 42}
            }
          },
        _ => null,
      };
    });
  }

  int? finishedId;
  String? finishedForm;
  var cancelled = false;

  Future<void> pump(WidgetTester tester, FormDescription form, {double width = 1200}) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    finishedId = null;
    finishedForm = null;
    cancelled = false;
    final view = FormRendererView(
      form: form,
      initialValues: const {},
      onFinished: (id, after) {
        finishedId = id;
        finishedForm = after;
      },
      onCancel: () => cancelled = true,
    );
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: view)));
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String key, String text) async {
    await tester.enterText(find.descendant(of: byTestId('field.w.$key'), matching: find.byType(EditableText)), text);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String id) async {
    await tester.tap(byTestId(id));
    await tester.pumpAndSettle();
  }

  testWidgets('the step bar shows the steps; the first is current, Back is off, Next instead of Finish', (tester) async {
    install();
    await pump(tester, _wizardForm());
    expect(byTestId('form.w.wizard'), findsOneWidget);
    for (final s in ['first', 'second', 'third']) {
      expect(byTestId('form.w.step.$s'), findsOneWidget);
    }
    expect(byTestId('form.w.step.first.content'), findsOneWidget);
    expect(byTestId('form.w.step.second.content'), findsNothing, reason: 'later steps are offstage');
    expect(byTestId('form.w.wizard.next'), findsOneWidget);
    expect(byTestId('form.w.wizard.finish'), findsNothing);
    expect(byTestId('form.w.save'), findsNothing, reason: 'the wizard draws its own buttons');
    // a later step is not opened from the bar
    await tap(tester, 'form.w.step.third');
    expect(byTestId('form.w.step.first.content'), findsOneWidget);
  });

  testWidgets('Next checks only the current step: its mandatory field, then the server rules of its fields',
      (tester) async {
    install();
    await pump(tester, _wizardForm());
    await tap(tester, 'form.w.wizard.next');
    expect(byTestId('form.w.step.first.content'), findsOneWidget, reason: 'series is mandatory');
    expect(find.text('series is mandatory'), findsOneWidget);
    expect(find.text('price is mandatory'), findsNothing, reason: 'a later step is not checked yet');
    expect(ops, contains('CheckDataForm'), reason: 'the server check runs with Next');
    await type(tester, 'series', 'Chess open');
    serverMessages = {'year': 'Invalid value', 'price': 'later step'};
    await tap(tester, 'form.w.wizard.next');
    expect(byTestId('form.w.step.first.content'), findsOneWidget, reason: "a rule of this step's field refuses Next");
    expect(find.text('Invalid value'), findsOneWidget);
    serverMessages = {'price': 'later step'};
    await tap(tester, 'form.w.wizard.next');
    expect(byTestId('form.w.step.second.content'), findsOneWidget, reason: 'a message of a later step does not stop Next');
    expect(byTestId('form.w.step.first.done'), findsOneWidget);
  });

  testWidgets('Back keeps what was typed; a visited step opens from the bar; the last step has the summary',
      (tester) async {
    install();
    await pump(tester, _wizardForm());
    await type(tester, 'series', 'Chess open');
    await type(tester, 'year', '2027');
    await tap(tester, 'form.w.wizard.next');
    await type(tester, 'venue', 'Schachgasse 1');
    await tap(tester, 'form.w.wizard.back');
    expect(byTestId('form.w.step.first.content'), findsOneWidget);
    expect(find.text('2027'), findsWidgets);
    await tap(tester, 'form.w.step.second');
    expect(byTestId('form.w.step.second.content'), findsOneWidget, reason: 'a visited step opens at once');
    await tap(tester, 'form.w.wizard.next');
    expect(byTestId('form.w.step.third.content'), findsOneWidget);
    expect(byTestId('form.w.wizard.finish'), findsOneWidget);
    expect(byTestId('form.w.wizard.next'), findsNothing);
    final summary = byTestId('form.w.wizard.summary');
    expect(summary, findsOneWidget);
    expect(find.descendant(of: summary, matching: find.textContaining('Schachgasse 1', findRichText: true)), findsOneWidget);
    await tap(tester, 'form.w.step.first.edit');
    expect(byTestId('form.w.step.first.content'), findsOneWidget, reason: '"Edit" opens that step');
  });

  testWidgets('no summary when its flag is off', (tester) async {
    install();
    await pump(tester, _wizardForm(summary: false));
    await type(tester, 'series', 'Chess open');
    await tap(tester, 'form.w.wizard.next');
    await tap(tester, 'form.w.wizard.next');
    expect(byTestId('form.w.step.third.content'), findsOneWidget);
    expect(byTestId('form.w.wizard.summary'), findsNothing);
  });

  testWidgets('a refused Finish opens the first step with an error and marks it; Finish saves and reports the id',
      (tester) async {
    install();
    await pump(tester, _wizardForm());
    await type(tester, 'series', 'Chess open');
    await tap(tester, 'form.w.wizard.next');
    await tap(tester, 'form.w.wizard.next');
    await type(tester, 'price', '25');
    serverMessages = {'venue': 'Invalid value'};
    await tap(tester, 'form.w.wizard.finish');
    expect(ops, isNot(contains('SaveFormData')));
    expect(byTestId('form.w.step.second.content'), findsOneWidget, reason: 'the step that holds the error opens');
    expect(byTestId('form.w.step.second.error'), findsOneWidget);
    expect(byTestId('form.w.wizard.notSaved'), findsOneWidget);
    expect(find.text('Invalid value'), findsOneWidget);
    serverMessages = {};
    await tap(tester, 'form.w.step.third');
    expect(byTestId('form.w.wizard.notSaved'), findsNothing, reason: 'the red line goes with the next move');
    await tap(tester, 'form.w.wizard.finish');
    expect(ops, contains('SaveFormData'));
    expect(finishedId, 42);
    expect(finishedForm, 'eventForm');
  });

  testWidgets('a mandatory field of an earlier step refuses Finish and opens that step', (tester) async {
    install();
    await pump(tester, _wizardForm());
    await type(tester, 'series', 'Chess open');
    await tap(tester, 'form.w.wizard.next');
    await tap(tester, 'form.w.wizard.next');
    await type(tester, 'price', '25');
    await tap(tester, 'form.w.step.first');
    await type(tester, 'series', '');
    await tap(tester, 'form.w.step.third');
    await tap(tester, 'form.w.wizard.finish');
    expect(byTestId('form.w.step.first.content'), findsOneWidget);
    expect(byTestId('form.w.step.first.error'), findsOneWidget);
    expect(ops, isNot(contains('SaveFormData')));
  });

  testWidgets('Cancel closes at once without a change and asks after one', (tester) async {
    install();
    await pump(tester, _wizardForm());
    await tap(tester, 'form.w.wizard.cancel');
    expect(cancelled, isTrue);
    await pump(tester, _wizardForm());
    await type(tester, 'series', 'x');
    await tap(tester, 'form.w.wizard.cancel');
    expect(cancelled, isFalse);
    expect(find.text('Discard the new event?'), findsOneWidget);
    await tap(tester, 'dialog.confirm');
    expect(cancelled, isTrue);
  });

  testWidgets('on a phone the bar reads "Step n of m" and the buttons stay at the bottom', (tester) async {
    install();
    await pump(tester, _wizardForm(), width: 360);
    expect(find.text('Step 1 of 3 · Series and year'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(byTestId('form.w.wizard.cancel'), findsOneWidget, reason: 'the ✕ of the bar');
    final next = tester.getBottomLeft(byTestId('form.w.wizard.next'));
    expect(next.dy, greaterThan(800), reason: 'the row is fixed at the bottom of the window');
  });
}
