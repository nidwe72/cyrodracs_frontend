// The form controller (widgetLibrary.md WG4.4, WG4.5, WG7): today's
// sequence rules, messages, first evaluation, dispose.
import 'package:cyrodracs_frontend/core/events.dart';
import 'package:cyrodracs_frontend/core/form_controller.dart';
import 'package:cyrodracs_frontend/core/form_data_source.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_form_data_source.dart';

void main() {
  late FakeFormDataSource data;
  late FormController form;

  setUp(() {
    data = FakeFormDataSource(record: {'name': 'Zeiss', 'year': 1846});
    form = FormController(data: data, entityId: 7);
  });

  test('load fills the record model; nothing dirty, nothing touched', () async {
    await form.load();
    expect(form.record.values, {'name': 'Zeiss', 'year': 1846});
    expect(form.record.isDirty, isFalse);
    expect(form.record.touched, isEmpty);
  });

  test('two overlapping evaluations, the older answer arrives last: ignored (WG7)', () async {
    final first = form.evaluate(changedElement: 'series');
    final second = form.evaluate(changedElement: 'series');
    expect(form.evaluateSequence, 2);

    data.evaluations[1].answer.complete({
      'venue': const ElementEvaluation(visible: true, hasValue: true, value: 'new'),
    });
    await second;
    data.evaluations[0].answer.complete({
      'venue': const ElementEvaluation(visible: false, hasValue: true, value: 'old'),
      'other': const ElementEvaluation(visible: false),
    });
    await first;

    expect(form.record['venue'], 'new', reason: 'the newer answer wins');
    expect(form.record.fieldState('venue').visible, isTrue);
    expect(form.evaluations['venue']!.value, 'new');
    // An answer covers only the elements its change affects: an element
    // the newer answer did not set still takes the older answer (LB2).
    expect(form.record.fieldState('other').visible, isFalse);
    expect(form.record.touched, isEmpty, reason: 'evaluated values are not touched');
  });

  test('check: only the latest answer is shown, the older is still returned', () async {
    final first = form.check();
    final second = form.check();
    data.checks[1].answer.complete({'name': 'newer'});
    expect(await second, {'name': 'newer'});
    data.checks[0].answer.complete({'name': 'older'});
    expect(await first, {'name': 'older'}, reason: 'returned to its caller (Save)');
    expect(form.messages, {'name': 'newer'});
  });

  test('messages show for touched fields, all after a check with showAll', () async {
    final c = form.check();
    data.checks.single.answer.complete({'name': 'required', 'year': 'too old'});
    await c;
    expect(form.shownMessage('name'), isNull);
    form.setValue('name', '');
    expect(form.shownMessage('name'), 'required');
    expect(form.shownMessage('year'), isNull);
    final all = form.check(showAll: true);
    data.checks.last.answer.complete({'name': 'required', 'year': 'too old'});
    await all;
    expect(form.shownMessage('year'), 'too old');
  });

  test('first evaluation done: after an answer, and after a failed call', () async {
    expect(form.firstEvaluationDone, isFalse);
    final e = form.evaluate();
    data.evaluations.single.answer.completeError(StateError('offline'));
    await e;
    expect(form.firstEvaluationDone, isTrue);
  });

  test('dispose drops later answers (WG4.5)', () async {
    final e = form.evaluate();
    final c = form.check();
    form.dispose();
    data.evaluations.single.answer.complete({'name': const ElementEvaluation(visible: false)});
    data.checks.single.answer.complete({'name': 'late'});
    await e;
    expect(await c, isNull);
    expect(form.isDisposed, isTrue);
    expect(form.firstEvaluationDone, isFalse);
    expect(form.record.fieldState('name').visible, isTrue);
    expect(form.messages, isEmpty);
  });

  test('setValue settles the model, then emits ValueChanged (WG11.3)', () {
    final app = CoreNode(name: 'app');
    final f = FormController(data: data, start: {'name': 'a'}, parent: app);
    final seen = <String>[];
    app.on<ValueChanged>((e) {
      seen.add('${e.key}:${e.oldValue}->${e.newValue} dirty=${f.record.isDirty}');
    });
    f.setValue('name', 'b');
    expect(seen, ['name:a->b dirty=true']);
    expect(f.record.touched, {'name'});
  });

  test('save: checks first; messages block, none saves and resets the start', () async {
    await form.load();
    form.setValue('name', 'Leitz');
    var s = form.save();
    await Future<void>.delayed(Duration.zero);
    data.checks.last.answer.complete({'name': 'taken'});
    expect(await s, isNull);
    expect(data.saved, isEmpty);

    s = form.save();
    await Future<void>.delayed(Duration.zero);
    data.checks.last.answer.complete({});
    expect(await s, {'name': 'Leitz', 'year': 1846});
    expect(form.record.isDirty, isFalse);
  });
}
