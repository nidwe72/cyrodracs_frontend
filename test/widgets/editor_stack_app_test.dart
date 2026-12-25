import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/fake_graphql.dart';
import '../support/finders.dart';

/// The editor stack of the app screen as it is before the renderer is
/// restructured (widgetLibrary.md WG7 "editor stack", WG4.4, WG4.5;
/// phase WB4a-0). These tests pin today's behaviour of AppView's
/// `_pushEditor`, `_popEditor`, `_popToIndex` and
/// `_showUnsavedChangesDialog`, including what looks odd: the dialog asks
/// when ANY open frame has changes (not only the frames being left), and
/// Discard drops only the frames above the target; the target keeps its
/// typed values.
void main() {
  const pendingComment = 'grid.eventForm.registrations.pending.0.comment';

  /// A new event (list "+") with one pending registration (its "+",
  /// comment typed, Save).
  Future<FakeLink> newEventWithPendingRow(WidgetTester tester, AppBackend backend,
      {String comment = 'first'}) async {
    final link = await pumpApp(tester, backend);
    await openMenu(tester, 'events');
    await tapId(tester, 'grid.events.add');
    await tapId(tester, 'grid.eventForm.registrations.add');
    await typeInto(tester, 'registrationForm', 'comment', comment);
    await tapId(tester, 'form.registrationForm.save');
    return link;
  }

  group('back with pending child rows', () {
    testWidgets('asks first; Cancel keeps the form and its pending rows', (tester) async {
      final backend = AppBackend();
      await newEventWithPendingRow(tester, backend);
      expect(byTestId(pendingComment), findsOneWidget);

      await tapId(tester, 'path.0');
      expect(unsavedDialogShown(), isTrue, reason: 'pending rows count as unsaved changes');
      expect(find.text('You have unsaved changes. Discard and go back?'), findsOneWidget);
      await tapId(tester, 'dialog.cancel');

      expect(unsavedDialogShown(), isFalse);
      expect(openForm(tester), 'eventForm');
      expect(editorPath(tester), ['Events', 'New Events']);
      expect(byTestId(pendingComment), findsOneWidget);
      expect(tester.widget<Text>(find.descendant(of: byTestId(pendingComment), matching: find.byType(Text)).first).data,
          'first');
      expect(backend.saves, isEmpty);
    });

    testWidgets('Discard drops the stack with its pending rows; the list is not reloaded', (tester) async {
      final backend = AppBackend();
      final link = await newEventWithPendingRow(tester, backend);

      await tapId(tester, 'path.0');
      final before = link.calls.length;
      await tapId(tester, 'dialog.confirm');

      expect(openForm(tester), isNull);
      expect(editorPath(tester), ['Events']);
      expect(byTestId('grid.events'), findsOneWidget);
      expect(opsSince(link, before), isEmpty, reason: 'today: no request at all, the list is shown as it was');
      expect(backend.saves, isEmpty, reason: 'pending rows are never saved on their own');

      // A new event starts without them
      await tapId(tester, 'grid.events.add');
      expect(byTestId(pendingComment), findsNothing);
    });

    testWidgets('a form without changes goes back without asking', (tester) async {
      await pumpApp(tester, AppBackend());
      await openMenu(tester, 'events');
      await tapId(tester, 'grid.events.add');
      await tapId(tester, 'path.0');
      expect(unsavedDialogShown(), isFalse);
      expect(openForm(tester), isNull);
    });
  });

  group('back to a lower level via the stack path', () {
    /// Event 1 opened from the list, its registration 7 opened from the table.
    Future<FakeLink> eventAndRow(WidgetTester tester, AppBackend backend,
        {String? eventDescription}) async {
      backend.gridRows['eventForm.registrations'] = [
        {'id': 7, 'comment': 'early', 'paid': true},
      ];
      backend.records['registrationForm'] = {
        7: {'event': 1, 'comment': 'early', 'paid': true},
      };
      final link = await pumpApp(tester, backend);
      await openMenu(tester, 'events');
      await tapId(tester, 'grid.events.row.1.edit');
      if (eventDescription != null) await typeInto(tester, 'eventForm', 'description', eventDescription);
      await tapId(tester, 'grid.eventForm.registrations.row.7.edit');
      expect(openForm(tester), 'registrationForm');
      expect(editorPath(tester), ['Events', 'Events #1', 'Registration']);
      return link;
    }

    testWidgets('changes in the row form: Cancel stays in the row form with its text', (tester) async {
      final backend = AppBackend();
      await eventAndRow(tester, backend);
      await typeInto(tester, 'registrationForm', 'comment', 'late');

      await tapId(tester, 'path.1');
      expect(unsavedDialogShown(), isTrue);
      await tapId(tester, 'dialog.cancel');

      expect(openForm(tester), 'registrationForm');
      expect(editorPath(tester), ['Events', 'Events #1', 'Registration']);
      expect(fieldText(tester, 'registrationForm', 'comment'), 'late');
    });

    testWidgets('changes in the row form: Discard goes back to the event, the row form is gone',
        (tester) async {
      final backend = AppBackend();
      final link = await eventAndRow(tester, backend);
      await typeInto(tester, 'registrationForm', 'comment', 'late');

      await tapId(tester, 'path.1');
      final before = link.calls.length;
      await tapId(tester, 'dialog.confirm');

      expect(openForm(tester), 'eventForm');
      expect(editorPath(tester), ['Events', 'Events #1']);
      expect(backend.saves, isEmpty);
      expect(fieldText(tester, 'eventForm', 'description'), 'Summer party');
      // The event's form is built anew: its own requests once more
      expect(opsSince(link, before), ['ColumnFilterMetadata', 'GridData', 'Evaluate', 'CheckDataForm', 'EntityOptions']);
    });

    testWidgets('a clean row form over a changed event still asks; Discard keeps the event\'s text',
        (tester) async {
      final backend = AppBackend();
      await eventAndRow(tester, backend, eventDescription: 'Changed');

      // Nothing changed in the row form, but the event below has changes:
      // today the dialog asks anyway (hasUnsavedChanges of the whole stack)
      await tapId(tester, 'path.1');
      expect(unsavedDialogShown(), isTrue);
      await tapId(tester, 'dialog.confirm');

      expect(openForm(tester), 'eventForm');
      // "Discard" dropped only the row form: the event keeps what was typed
      expect(fieldText(tester, 'eventForm', 'description'), 'Changed');

      // Going back to the list asks again, and only then drops the text
      await tapId(tester, 'path.0');
      expect(unsavedDialogShown(), isTrue);
      await tapId(tester, 'dialog.confirm');
      expect(openForm(tester), isNull);
    });
  });

  group('a child of an unsaved (new) parent', () {
    testWidgets('its Save keeps it as a pending row of the parent; nothing is saved', (tester) async {
      final backend = AppBackend();
      final link = await pumpApp(tester, backend);
      await openMenu(tester, 'events');
      await tapId(tester, 'grid.events.add');
      expect(find.text('No entries yet. Use + to add.'), findsOneWidget);
      await tapId(tester, 'grid.eventForm.registrations.add');

      expect(openForm(tester), 'registrationForm');
      expect(editorPath(tester), ['Events', 'New Events', 'New Registration']);
      // The field bound to the parent waits for its id
      expect(find.text('(will be assigned on save)'), findsOneWidget);

      await typeInto(tester, 'registrationForm', 'comment', 'first');
      final before = link.calls.length;
      await tapId(tester, 'form.registrationForm.save');

      // The check runs (without the parent: it has no id), then the form
      // closes; no SaveFormData. The parent's form is built anew.
      expect(opsSince(link, before), ['CheckDataForm', 'ColumnFilterMetadata', 'Evaluate', 'EntityOptions']);
      final check = link.calls[before].variables['input'] as Map;
      expect(check, {
        'dataFormCode': 'registrationForm',
        'values': {'event': null, 'comment': 'first'},
      });
      expect(backend.saves, isEmpty);
      expect(openForm(tester), 'eventForm');
      expect(editorPath(tester), ['Events', 'New Events']);
      expect(byTestId(pendingComment), findsOneWidget);
      expect(find.text('pending'), findsOneWidget, reason: 'the badge on the first pending row');
      expect(find.text('(1)'), findsOneWidget, reason: 'row count badge');
    });

    testWidgets('pending rows can only be removed, not edited', (tester) async {
      final backend = AppBackend();
      await newEventWithPendingRow(tester, backend);

      expect(byTestId('grid.eventForm.registrations.pending.0.remove'), findsOneWidget);
      expect(byTestId('grid.eventForm.registrations.pending.0.edit'), findsNothing);
      expect(find.byTooltip('Edit'), findsNothing);

      await tapId(tester, 'grid.eventForm.registrations.pending.0.remove');
      expect(byTestId(pendingComment), findsNothing);
      expect(find.text('No entries yet. Use + to add.'), findsOneWidget);
      // Removing the only pending row leaves no unsaved changes
      await tapId(tester, 'path.0');
      expect(unsavedDialogShown(), isFalse);
    });

    testWidgets('the parent\'s Save sends its pending rows with it', (tester) async {
      final backend = AppBackend();
      final link = await newEventWithPendingRow(tester, backend);
      await tapId(tester, 'grid.eventForm.registrations.add');
      await typeInto(tester, 'registrationForm', 'comment', 'second');
      await tapId(tester, 'form.registrationForm.save');
      expect(byTestId('grid.eventForm.registrations.pending.1.comment'), findsOneWidget);

      await choose(tester, 'eventForm', 'series', 'Summer party');
      final before = link.calls.length;
      await tapId(tester, 'form.eventForm.save');

      expect(opsSince(link, before), ['CheckDataForm', 'SaveFormData', 'ViewData']);
      expect(backend.saves, hasLength(1));
      expect(backend.saves.single, {
        'dataFormCode': 'eventForm',
        // venue depends on series: emptied by the change, so sent (empty)
        'values': {'series': 1, 'venue': null},
        'pendingChildren': [
          {
            'dataFormCode': 'registrationForm',
            'sourceElementCode': 'registrations',
            'values': {'event': null, 'comment': 'first'},
            'pendingChildren': <dynamic>[],
          },
          {
            'dataFormCode': 'registrationForm',
            'sourceElementCode': 'registrations',
            'values': {'event': null, 'comment': 'second'},
            'pendingChildren': <dynamic>[],
          },
        ],
      });
      expect(openForm(tester), isNull, reason: 'back to the list after the save');
      expect(editorPath(tester), ['Events']);
    });
  });
}
