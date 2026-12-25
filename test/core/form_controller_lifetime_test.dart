// The form controller behind the renderer (widgetLibrary.md WG4.4, WG4.5,
// WG7 "controller lifetime"; phase WB4a): views, start values once, form
// state, pending rows, and the editor stack disposing its frames.
import 'package:cyrodracs_frontend/core/form_controller.dart';
import 'package:cyrodracs_frontend/core/form_data_source.dart';
import 'package:cyrodracs_frontend/core/models/editor_stack.dart';
import 'package:cyrodracs_frontend/core/record_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_form_data_source.dart';

PendingChild _row(String comment, {String table = 'registrations'}) => PendingChild(
      dataFormCode: 'registrationForm',
      values: {'comment': comment},
      sourceElementCode: table,
    );

void main() {
  late FakeFormDataSource data;
  late FormController form;

  setUp(() {
    data = FakeFormDataSource();
    form = FormController(data: data, entityId: 1);
  });

  group('closing a form during a running check', () {
    test('dispose: the late answer is dropped, nobody is notified', () async {
      var notified = 0;
      form.addListener(() => notified++);
      final c = form.check(showAll: true);
      form.dispose();
      data.checks.single.answer.complete({'name': 'late'});
      expect(await c, isNull);
      expect(form.messages, isEmpty);
      expect(form.shownMessages, isEmpty);
      expect(notified, 0);
    });

    test('the view ended: its answers are dropped, the controller lives on', () async {
      var notified = 0;
      form.addListener(() => notified++);
      final view = form.beginView();
      final c = form.check();
      final e = form.evaluate();
      form.endView(view);
      data.checks.single.answer.complete({'name': 'late'});
      data.evaluations.single.answer.complete({'name': const ElementEvaluation(visible: false)});
      expect(await c, isNull);
      expect(await e, isNull);
      expect(form.messages, isEmpty);
      expect(form.evaluation('name'), isNull);
      expect(form.firstEvaluationDone, isFalse);
      expect(notified, 0);
      expect(form.isDisposed, isFalse);
    });

    test('a failed evaluation of an ended view does not count as the first', () async {
      final view = form.beginView();
      final e = form.evaluate();
      form.endView(view);
      data.evaluations.single.answer.completeError(StateError('offline'));
      expect(await e, isNull);
      expect(form.firstEvaluationDone, isFalse);
    });
  });

  test('a new view starts without messages and evaluations; an old view ending later changes nothing',
      () async {
    final first = form.beginView();
    final c = form.check(showAll: true);
    data.checks.single.answer.complete({'name': 'required'});
    await c;
    final e = form.evaluate();
    data.evaluations.single.answer.complete({'name': const ElementEvaluation(editable: true)});
    expect(await e, {'name'});
    expect(form.shownMessage('name'), 'required');

    // The form is built anew (back from a row): the new widget begins its
    // view before the old one is disposed
    final second = form.beginView();
    form.endView(first);
    expect(form.messages, isEmpty);
    expect(form.shownMessages, isEmpty);
    expect(form.evaluation('name'), isNull);
    expect(form.firstEvaluationDone, isFalse);

    final again = form.check();
    data.checks.last.answer.complete({'name': 'still'});
    expect(await again, {'name': 'still'}, reason: 'the second view is still on');
    expect(form.messages, {'name': 'still'});
    form.endView(second);
  });

  test('check with the values the form sends', () async {
    form.record.replaceValues({'name': 'Zeiss', 'note': null});
    final c = form.check(values: {'name': 'Zeiss'});
    expect(data.checks.single.values, {'name': 'Zeiss'});
    data.checks.single.answer.complete({});
    await c;
  });

  test('values, start values and touched survive a new view; the start is set once', () {
    form.writableKeys = ['name', 'year'];
    form.beginView();
    form.record.replaceValues({'name': 'Zeiss', 'year': 1846, 'city': 'Jena'});
    form.startOnce(form.writableValues);
    expect(form.baseline, {'name': 'Zeiss', 'year': 1846});
    expect(form.formState, isNull, reason: 'nothing changed yet');
    form.setValue('name', 'Leitz');
    expect(form.formState, {'name': 'Leitz', 'year': 1846});
    expect(form.hasUnsavedChanges, isTrue);

    form.beginView();
    form.record.replaceValues({'name': 'Leitz', 'year': 1846});
    form.startOnce({'name': 'other'});
    expect(form.baseline, {'name': 'Zeiss', 'year': 1846}, reason: 'the first start stays');
    expect(form.record.touched, {'name'});
    form.setValue('name', 'Zeiss');
    expect(form.hasUnsavedChanges, isFalse, reason: 'back at the start');
  });

  test('a touched set from outside is the one the record model fills', () {
    final touched = <String>{};
    final f = FormController(data: data, touched: touched);
    f.setValue('active', true);
    expect(touched, {'active'});
  });

  test('pending rows: a list model of record models; they count as unsaved changes', () {
    final frame = EditorFrame(dataFormCode: 'eventForm');
    final f = FormController(data: data, pending: frame.pendingRows);
    frame.controller = f;
    frame.pendingChildren.add(_row('first'));
    expect(f.pending.length, 1);
    expect(f.pending[0], isA<RecordModel>());
    expect(f.pending[0].values, {'comment': 'first'});
    expect(frame.hasUnsavedChanges, isTrue);
    frame.pendingChildren.remove(frame.pendingChildren.single);
    expect(f.pending.length, 0);
    expect(frame.hasUnsavedChanges, isFalse);
  });

  test('the frame reads its form state, start and touched set from its controller', () {
    final frame = EditorFrame(dataFormCode: 'eventForm');
    final f = FormController(data: data, pending: frame.pendingRows)..writableKeys = ['description'];
    frame.controller = f;
    f.record.replaceValues({'description': 'a'});
    f.startOnce(f.writableValues);
    expect(frame.baseline, {'description': 'a'});
    expect(frame.formState, isNull);
    f.setValue('description', 'b');
    expect(frame.formState, {'description': 'b'});
    expect(frame.touched, {'description'});
    expect(frame.hasUnsavedChanges, isTrue);
  });

  group('the editor stack disposes its frames on every way out (WG4.5)', () {
    EditorFrame frameWith(FakeFormDataSource data) {
      final frame = EditorFrame(dataFormCode: 'f');
      frame.controller = FormController(data: data, pending: frame.pendingRows);
      return frame;
    }

    test('pop, popTo, clear', () {
      final stack = EditorStack();
      final a = frameWith(data), b = frameWith(data), c = frameWith(data), d = frameWith(data);
      stack
        ..push(a)
        ..push(b)
        ..push(c)
        ..push(d);
      expect(stack.pop(), d);
      expect(d.controller!.isDisposed, isTrue);
      expect(c.controller!.isDisposed, isFalse);
      stack.popTo(0);
      expect(b.controller!.isDisposed && c.controller!.isDisposed, isTrue);
      expect(a.controller!.isDisposed, isFalse);
      stack.clear();
      expect(a.controller!.isDisposed, isTrue);
    });

    test('a popped frame keeps its values readable (its Save hands them on)', () {
      final stack = EditorStack();
      final row = frameWith(data);
      stack.push(row);
      row.controller!.setValue('comment', 'x');
      row.pendingChildren.add(_row('nested'));
      final popped = stack.pop()!;
      expect(popped.touched, {'comment'});
      expect(List.of(popped.pendingChildren).single.values, {'comment': 'nested'});
    });
  });

  test('a record model replaced keeps start and touched; its live view follows', () {
    final r = RecordModel({'a': 1});
    final view = r.valuesView;
    r.setValue('a', 2);
    expect(view['a'], 2);
    r.replaceValues({'a': 3, 'b': 4});
    expect(view, {'a': 3, 'b': 4});
    expect(r.startValues, {'a': 1});
    expect(r.touched, {'a'});
    r.setStart({'a': 3});
    expect(r.isFieldDirty('a'), isFalse);
    expect(r.touched, {'a'});
  });
}
