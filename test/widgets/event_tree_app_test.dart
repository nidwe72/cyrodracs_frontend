import 'package:cyrodracs_frontend/basic/form_renderer_view.dart';
import 'package:cyrodracs_frontend/core/events.dart';
import 'package:cyrodracs_frontend/core/form_controller.dart';
import 'package:cyrodracs_frontend/widgets/core_node_scope.dart';
import 'package:flutter/material.dart' hide ValueChanged;
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/finders.dart';

class _Ping extends CyEvent {}

/// The event tree wired in the app (widgetLibrary.md WG11.2, WG11.4;
/// phase WB4b2): a field's change climbs element → form controller →
/// editor frame (→ parent frame) → app; `reloadOnChangeOf` reacts on the
/// form's node; a widget emits with `context.emit` on its element's node.
void main() {
  FormController controllerOnScreen(WidgetTester tester) =>
      tester.widget<FormRendererView>(find.byType(FormRendererView)).controller!;

  /// The app's node: the root above the form on screen.
  CoreNode appNode(WidgetTester tester) {
    CoreNode node = controllerOnScreen(tester);
    while (node.parent != null) {
      node = node.parent!;
    }
    return node;
  }

  List<String> path(CyEvent e, CoreNode? from) => [
        for (CoreNode? n = from; n != null; n = n.parent) n.name ?? '?',
      ];

  testWidgets('choosing a series: ValueChanged climbs to the app; venue reloads with one evaluation',
      (tester) async {
    final link = await pumpApp(tester, AppBackend());
    await openMenu(tester, 'events');
    await tapId(tester, 'grid.events.row.1.edit');
    final app = appNode(tester);
    expect(app.name, 'app');
    final seen = <List<String>>[];
    final sub = app.on<ValueChanged>((e) => seen.add([e.key, ...path(e, e.source)]));

    final from = link.calls.length;
    await choose(tester, 'eventForm', 'series', 'Winter ball');
    expect(seen, [
      ['series', 'element series', 'form eventForm', 'frame eventForm', 'app']
    ]);
    final ops = opsSince(link, from);
    expect(ops.where((o) => o == 'Evaluate'), hasLength(1), reason: 'reloadOnChangeOf evaluates once');
    expect(selectItems(tester, 'eventForm', 'venue'), ['(none)', 'Castle'],
        reason: 'venue shows the options of the new series');
    sub.cancel();
  });

  testWidgets('a row form under its parent frame; context.emit from a field reaches the app',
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
    await tapId(tester, 'grid.eventForm.registrations.row.7.edit');
    expect(openForm(tester), 'registrationForm');
    final app = appNode(tester);
    final seen = <List<String>>[];
    app.on<ValueChanged>((e) => seen.add([e.key, ...path(e, e.source)]));
    final pings = <List<String>>[];
    app.on<_Ping>((e) => pings.add(path(e, e.source)));

    await typeInto(tester, 'registrationForm', 'comment', 'late');
    await tester.pumpAndSettle();
    expect(seen.last, ['comment', 'element comment', 'form registrationForm', 'frame registrationForm',
        'frame eventForm', 'app'], reason: "the row's frame hangs under its parent frame");

    final fieldContext = tester.element(find.descendant(
        of: byTestId('field.registrationForm.comment'), matching: find.byType(EditableText)));
    expect(fieldContext.emit(_Ping()), isTrue);
    expect(pings, [
      ['element comment', 'form registrationForm', 'frame registrationForm', 'frame eventForm', 'app']
    ]);
  });

  testWidgets('10 returns from a row: event listeners and commands do not pile up', (tester) async {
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
    (int, int) counts() => (
          form.eventListenerCount,
          form.elements.values.fold(0, (n, e) => n + e.commandCount + e.eventListenerCount),
        );
    final before = counts();
    expect(before.$1, 1, reason: 'the reaction reloadOnChangeOf');
    for (var i = 0; i < 10; i++) {
      await tapId(tester, 'grid.eventForm.registrations.row.7.edit');
      expect(form.eventListenerCount, 0, reason: 'the event form is not on screen');
      await tapId(tester, 'path.1');
      expect(counts(), before, reason: 'return ${i + 1}');
    }
  });
}
