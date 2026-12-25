import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/fake_graphql.dart';
import '../support/finders.dart';

/// A select whose options depend on another field (eventForm.venue,
/// reloadOnChangeOf series; its options come filtered from the evaluation)
/// on the app screen (widgetLibrary.md WG7 "a filtered select waits for the
/// first evaluation; back from a row: one evaluation, filtered options",
/// WG4.4 "first evaluation done"; phase WB4a-0). Pins today's GraphQL call
/// sequence through FakeLink.calls.
void main() {
  const evaluateTakes = Duration(milliseconds: 200);
  const filtered = ['(none)', 'Town hall', 'Harbour']; // series 1; not Castle (series 2)

  /// The Evaluate input of event 1 as stored (series 1, venue 11).
  const event1Evaluation = {
    'dataFormCode': 'eventForm',
    'entityId': 1,
    'changedElement': null,
    'formState': [
      {'key': 'series', 'value': '1'},
      {'key': 'description', 'value': 'Summer party'},
      {'key': 'venue', 'value': '11'},
    ],
    'lockedElements': <String>[],
  };

  bool venueWaits() =>
      find.descendant(of: byTestId('field.eventForm.venue'), matching: find.byType(LinearProgressIndicator))
          .evaluate()
          .isNotEmpty;

  /// Pumps a few frames, without letting the slow evaluation answer.
  Future<void> someFrames(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  List<FakeCall> evaluationsOf(FakeLink link, String form, int from) => link.calls
      .skip(from)
      .where((c) => c.operationName == 'Evaluate' && (c.variables['input'] as Map)['dataFormCode'] == form)
      .toList();

  Future<FakeLink> openEvent1(WidgetTester tester, AppBackend backend) async {
    backend.gridRows['eventForm.registrations'] = [
      {'id': 7, 'comment': 'early', 'paid': true},
    ];
    backend.records['registrationForm'] = {
      7: {'event': 1, 'comment': 'early', 'paid': true},
    };
    final link = await pumpApp(tester, backend);
    link.delay = (op, _) => op == 'Evaluate' ? evaluateTakes : null;
    await openMenu(tester, 'events');
    return link;
  }

  testWidgets('waits for the first evaluation, then shows its filtered options', (tester) async {
    final link = await openEvent1(tester, AppBackend());
    final before = link.calls.length;
    await tester.tap(byTestId('grid.events.row.1.edit'));
    await someFrames(tester);

    // The evaluation is on its way: the select waits, nobody asks for options
    expect(opsSince(link, before), ['AppConfigFields', 'LoadFormData', 'ColumnFilterMetadata', 'GridData', 'Evaluate', 'CheckDataForm']);
    expect(venueWaits(), isTrue);

    await tester.pumpAndSettle();
    expect(venueWaits(), isFalse);
    expect(selectItems(tester, 'eventForm', 'venue'), filtered);
    // Only the plain select loads its own options, after the evaluation;
    // the filtered one never asks EntityOptions
    expect(opsSince(link, before),
        ['AppConfigFields', 'LoadFormData', 'ColumnFilterMetadata', 'GridData', 'Evaluate', 'CheckDataForm', 'EntityOptions']);
    expect(link.calls.last.variables, {'provider': 'allSeries', 'renderer': 'seriesCaption'});
    expect(evaluationsOf(link, 'eventForm', before).single.variables['input'], event1Evaluation);
  });

  testWidgets('back from a saved row: one evaluation, options still filtered', (tester) async {
    final backend = AppBackend();
    final link = await openEvent1(tester, backend);
    await tapId(tester, 'grid.events.row.1.edit');
    await tapId(tester, 'grid.eventForm.registrations.row.7.edit');
    await typeInto(tester, 'registrationForm', 'comment', 'late');

    final before = link.calls.length;
    await tester.tap(byTestId('form.registrationForm.save'));
    await someFrames(tester);
    expect(openForm(tester), 'eventForm');
    expect(venueWaits(), isTrue, reason: 'the event form is built anew and waits again');
    await tester.pumpAndSettle();

    // The row is saved with its parent link (the event has an id), then the
    // event's form is built anew: its requests once, one evaluation
    expect(opsSince(link, before),
        ['CheckDataForm', 'SaveFormData', 'ColumnFilterMetadata', 'GridData', 'Evaluate', 'CheckDataForm', 'EntityOptions']);
    expect(backend.saves.single['parent'],
        {'dataFormCode': 'eventForm', 'elementCode': 'registrations', 'entityId': 1});
    expect(evaluationsOf(link, 'eventForm', before).single.variables['input'], event1Evaluation);
    expect(selectItems(tester, 'eventForm', 'venue'), filtered);
  });

  testWidgets('back from a row by the stack path: one evaluation, options still filtered', (tester) async {
    final link = await openEvent1(tester, AppBackend());
    await tapId(tester, 'grid.events.row.1.edit');
    await tapId(tester, 'grid.eventForm.registrations.row.7.edit');

    final before = link.calls.length;
    await tapId(tester, 'path.1');

    expect(unsavedDialogShown(), isFalse);
    expect(opsSince(link, before), ['ColumnFilterMetadata', 'GridData', 'Evaluate', 'CheckDataForm', 'EntityOptions']);
    expect(evaluationsOf(link, 'eventForm', before).single.variables['input'], event1Evaluation);
    expect(selectItems(tester, 'eventForm', 'venue'), filtered);
  });

  testWidgets('a changed series evaluates once more with it as the changed element', (tester) async {
    final link = await openEvent1(tester, AppBackend());
    await tapId(tester, 'grid.events.row.1.edit');

    final before = link.calls.length;
    await choose(tester, 'eventForm', 'series', 'Winter ball');

    // The pick is checked, and the dependent venue emptied and evaluated
    expect(opsSince(link, before), ['CheckDataForm', 'Evaluate']);
    final input = evaluationsOf(link, 'eventForm', before).single.variables['input'] as Map;
    expect(input['changedElement'], 'series');
    expect(input['formState'], [
      {'key': 'series', 'value': '2'},
      {'key': 'description', 'value': 'Summer party'},
    ]);
    expect(selectItems(tester, 'eventForm', 'venue'), ['(none)', 'Castle']);
  });
}
