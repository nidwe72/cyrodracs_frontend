// "Checking" of the form controller (widgetLibrary.md WG10.5, phase WB5a):
// on from beginView until the first evaluation answered, and while any
// check, evaluation, load, save or tracked call is in flight.
import 'package:cyrodracs_frontend/core/form_controller.dart';
import 'package:cyrodracs_frontend/core/form_data_source.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_form_data_source.dart';

void main() {
  late FakeFormDataSource data;
  late FormController form;
  late int signals;

  setUp(() {
    data = FakeFormDataSource(record: {'name': 'Zeiss'});
    form = FormController(data: data, entityId: 7);
    signals = 0;
    form.checkingSignal.addListener(() => signals++);
  });

  test('a view checks until its first evaluation answered', () async {
    form.beginView();
    expect(form.checking, isTrue);
    final first = form.evaluate();
    expect(form.checking, isTrue);
    data.evaluations.single.answer.complete({});
    await first;
    expect(form.checking, isFalse);
    expect(signals, greaterThan(0));
  });

  test('a failed first evaluation ends checking too', () async {
    form.beginView();
    final first = form.evaluate();
    data.evaluations.single.answer.completeError(StateError('down'));
    await first;
    expect(form.checking, isFalse);
  });

  test('a check in flight: checking until its answer, also two overlapping', () async {
    form.beginView();
    final e = form.evaluate();
    data.evaluations.single.answer.complete({});
    await e;
    final a = form.check();
    final b = form.check();
    expect(form.checking, isTrue);
    data.checks[1].answer.complete({});
    await b;
    expect(form.checking, isTrue, reason: 'the older check is still in flight');
    data.checks[0].answer.complete({});
    await a;
    expect(form.checking, isFalse);
  });

  test('a later evaluation and a tracked call count as in flight', () async {
    form.beginView();
    final e = form.evaluate();
    data.evaluations.single.answer.complete({});
    await e;
    final later = form.evaluate(changedElement: 'name');
    expect(form.checking, isTrue);
    data.evaluations.last.answer.complete({'name': const ElementEvaluation()});
    await later;
    expect(form.checking, isFalse);
    var inside = false;
    await form.track(() async => inside = form.checking);
    expect(inside, isTrue);
    expect(form.checking, isFalse);
  });

  test('a tracked call that throws still ends', () async {
    form.beginView();
    final e = form.evaluate();
    data.evaluations.single.answer.complete({});
    await e;
    await expectLater(form.track<void>(() async => throw StateError('refused')), throwsStateError);
    expect(form.checking, isFalse);
  });

  test('a new view checks again until its own first evaluation', () async {
    form.beginView();
    final e = form.evaluate();
    data.evaluations.single.answer.complete({});
    await e;
    expect(form.checking, isFalse);
    form.beginView(); // back from a row's form
    expect(form.checking, isTrue);
  });
}
