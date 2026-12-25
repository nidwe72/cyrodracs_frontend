import 'package:cyrodracs_frontend/basic/form_renderer_view.dart';
import 'package:cyrodracs_frontend/core/form_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/form_harness.dart';

/// The form controller's lifetime behind today's renderer
/// (widgetLibrary.md WG4.5, WG7 "controller lifetime"; phase WB4a): the
/// editor frame owns it, the stack disposes it, late answers are dropped,
/// and coming back from a row does not pile up listeners.
void main() {
  FormController controllerOnScreen(WidgetTester tester) =>
      tester.widget<FormRendererView>(find.byType(FormRendererView)).controller!;

  testWidgets('closing a form during a running check: the late answer is dropped, no exception',
      (tester) async {
    final backend = AppBackend()..check = (_) => const {'description': 'too short'};
    final link = await pumpApp(tester, backend);
    await openMenu(tester, 'events');
    // A stored record is checked on opening; its answer comes late
    link.delay = (op, _) => op == 'CheckDataForm' ? const Duration(seconds: 2) : null;
    await tapId(tester, 'grid.events.row.1.edit');
    final form = controllerOnScreen(tester);
    expect(link.calls.where((c) => c.operationName == 'CheckDataForm'), hasLength(1));
    expect(form.listenerCount, 1);

    await tapId(tester, 'path.0'); // back to the list: no changes, no dialog
    expect(openForm(tester), isNull);
    expect(form.isDisposed, isTrue, reason: 'the stack disposes the frame it pops');
    expect(form.listenerCount, 0, reason: 'the form widget let go of it');

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'no setState after dispose');
    expect(form.messages, isEmpty, reason: 'the answer arrived after the form was closed');
  });

  testWidgets('a form outside the stack disposes its own controller; a late answer does no harm',
      (tester) async {
    final link = await pumpForm(tester, [element('name', 'INPUT_STRING')],
        entityId: 3,
        initialValues: {'name': 'x'},
        handler: (op, vars) => op == 'CheckDataForm'
            ? {
                'checkDataForm': [
                  {'element': 'name', 'message': 'late'}
                ]
              }
            : emptyBackend(op, vars));
    expect(link.calls.where((c) => c.operationName == 'CheckDataForm'), hasLength(1));
    link.delay = (op, _) => op == 'CheckDataForm' ? const Duration(seconds: 2) : null;
    await tester.tap(find.text('Submit'));
    await tester.pump();
    expect(link.calls.where((c) => c.operationName == 'CheckDataForm'), hasLength(2));

    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
    expect(link.calls.where((c) => c.operationName == 'SaveFormData'), isEmpty,
        reason: 'the save never starts for a closed form');
  });

  testWidgets('10 returns from a row: one controller, its listener count stays the same',
      (tester) async {
    final backend = AppBackend();
    backend.gridRows['eventForm.registrations'] = [
      {'id': 7, 'comment': 'early', 'paid': true},
    ];
    backend.records['registrationForm'] = {
      7: {'event': 1, 'comment': 'early', 'paid': true},
    };
    await pumpApp(tester, backend);
    await openMenu(tester, 'events');
    await tapId(tester, 'grid.events.row.1.edit');
    final form = controllerOnScreen(tester);
    final counts = (form.listenerCount, form.record.listenerCount, form.pending.listenerCount);
    expect(form.listenerCount, 1, reason: 'the form widget on screen');

    for (var i = 0; i < 10; i++) {
      await tapId(tester, 'grid.eventForm.registrations.row.7.edit');
      expect(openForm(tester), 'registrationForm');
      final row = controllerOnScreen(tester);
      expect(form.listenerCount, 0, reason: 'the event form is not on screen');
      await tapId(tester, 'path.1');
      expect(openForm(tester), 'eventForm');
      expect(row.isDisposed, isTrue, reason: 'the row frame was popped');
      expect(row.listenerCount, 0);
      expect(identical(controllerOnScreen(tester), form), isTrue, reason: 'the frame keeps its controller');
      expect((form.listenerCount, form.record.listenerCount, form.pending.listenerCount), counts,
          reason: 'return ${i + 1}');
    }
    expect(form.isDisposed, isFalse);
  });
}
