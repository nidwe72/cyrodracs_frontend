import 'package:cyrodracs_frontend/core/description.dart';
import 'package:cyrodracs_frontend/core/events.dart';
import 'package:cyrodracs_frontend/core/form_controller.dart';
import 'package:cyrodracs_frontend/core/models/data_form_element.dart';
import 'package:cyrodracs_frontend/core/models/editor_stack.dart';
import 'package:cyrodracs_frontend/core/reactions.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_form_data_source.dart';

/// The event tree wired (widgetLibrary.md WG11.2) and `reloadOnChangeOf`
/// as the first configured reaction on it (WG11.4; phase WB4b2).
void main() {
  ElementDescription el(String key, {List<String> reloadOnChangeOf = const [], bool editable = true}) =>
      ElementDescription(
          key: key,
          label: key,
          type: DataFormElementType.entitySelect,
          reloadOnChangeOf: reloadOnChangeOf,
          editable: editable);

  final elements = [
    el('series'),
    el('venue', reloadOnChangeOf: ['series']),
    el('venue.city', reloadOnChangeOf: ['series'], editable: false), // a dotted relay
    el('room', reloadOnChangeOf: ['venue', 'series']),
    el('note'),
  ];

  late FakeFormDataSource data;
  late FormController form;
  late List<String> evaluated;
  late Subscription reaction;

  setUp(() {
    data = FakeFormDataSource();
    form = FormController(data: data, start: {
      'series': 1,
      'venue': 11,
      'venue.city': 'Bern',
      'room': 3,
      'note': 'x',
    });
    evaluated = [];
    reaction = ReloadOnChangeOf.attach(form, elements, evaluate: evaluated.add);
  });

  test('a change of series empties its writable dependents, keeps the relay, evaluates once', () {
    final reloads = <String>[];
    for (final k in ['venue', 'venue.city', 'room']) {
      form.element(k).onCommand('reload', (_) => reloads.add(k));
    }
    form.setValue('series', 2);
    expect(form.record['venue'], isNull);
    expect(form.record['room'], isNull);
    expect(form.record['venue.city'], 'Bern', reason: 'read-only: keeps its value until the evaluation answers');
    expect(form.record.touched, containsAll(['series', 'venue', 'room']));
    expect(form.record.touched, isNot(contains('venue.city')));
    expect(reloads, ['venue', 'room'], reason: 'the command "reload" goes to each emptied element, in form order');
    expect(evaluated, ['series'], reason: 'one evaluation with series as the changed element');
  });

  test('a change without dependents does nothing more; an emptied dependent does not cascade', () {
    form.setValue('note', 'y');
    expect(evaluated, isEmpty);
    form.setValue('venue', 12);
    expect(form.record['room'], isNull);
    expect(form.record['series'], 1);
    expect(evaluated, ['venue']);
  });

  test('a listener on the element that handles the event stops the reaction; cancel ends it', () {
    final sub = form.element('series').on<ValueChanged>((e) => e.stop());
    form.setValue('series', 2);
    expect(form.record['venue'], 11);
    expect(evaluated, isEmpty);
    sub.cancel();
    reaction.cancel();
    form.setValue('series', 3);
    expect(form.record['venue'], 11);
    expect(evaluated, isEmpty);
    expect(form.eventListenerCount, 0);
  });

  test('with emit false the event waits for valueChanged (the renderer checks first)', () {
    form.setValue('series', 2, emit: false);
    expect(form.record['venue'], 11);
    form.valueChanged('series', oldValue: 1, newValue: 2);
    expect(form.record['venue'], isNull);
    expect(evaluated, ['series']);
  });

  test('the tree: element → form controller → frame → parent frame → app', () {
    final stack = EditorStack();
    final parent = EditorFrame(dataFormCode: 'eventForm', entityId: 1);
    final child = EditorFrame(dataFormCode: 'registrationForm');
    stack.push(parent);
    stack.push(child);
    final rowForm = FormController(data: data, pending: child.pendingRows, name: 'form');
    child.controller = rowForm;
    expect(parent.node.parent, same(stack.app));
    expect(child.node.parent, same(parent.node), reason: "a child row's frame hangs under its parent frame");
    expect(rowForm.parent, same(child.node));
    expect(rowForm.element('comment').parent, same(rowForm));

    final path = <String>[];
    for (final n in <CoreNode>[rowForm.element('comment'), rowForm, child.node, parent.node, stack.app]) {
      n.on<ValueChanged>((e) => path.add(n.name ?? '?'));
    }
    CoreNode? source;
    stack.app.on<ValueChanged>((e) => source = e.source);
    rowForm.setValue('comment', 'late');
    expect(path, ['element comment', 'form', 'frame registrationForm', 'frame eventForm', 'app']);
    expect(source, same(rowForm.element('comment')));
  });
}
