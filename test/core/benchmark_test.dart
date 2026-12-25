// The core benchmark of the budgets (widgetLibrary.md WG9.4): a form
// controller with 40 fields and a 200-item list model through 1000 value
// changes. Each change must reach only the changed field's listener; the
// time bound is generous (the measured time is printed).
import 'package:cyrodracs_frontend/core/events.dart';
import 'package:cyrodracs_frontend/core/form_controller.dart';
import 'package:cyrodracs_frontend/core/list_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_form_data_source.dart';

void main() {
  test('40 fields, a 200-row list, 1000 changes', () {
    final app = CoreNode(name: 'app');
    final form = FormController(
      data: FakeFormDataSource(),
      start: {for (var i = 0; i < 40; i++) 'f$i': 'value $i'},
      parent: app,
    );
    final rows = ListModel<Map<String, Object?>>(items: [
      for (var i = 0; i < 200; i++) {'id': i, 'label': 'row $i'},
    ]);
    final redraws = List.filled(40, 0);
    for (var i = 0; i < 40; i++) {
      form.record.addFieldListener('f$i', () => redraws[i]++);
    }
    var events = 0, rowRedraws = 0, dirty = 0;
    app.on<ValueChanged>((_) => events++);
    rows.addListener(() => rowRedraws++);

    final watch = Stopwatch()..start();
    for (var n = 0; n < 1000; n++) {
      final field = n % 40;
      form.setValue('f$field', 'typed $n');
      if (form.record.isDirty) dirty++;
      if (n % 10 == 0) rows.setItem(n % 200, {'id': n % 200, 'label': 'edited $n'});
    }
    watch.stop();

    // ignore: avoid_print
    print('core benchmark (WG9.4): 1000 changes in ${watch.elapsedMilliseconds} ms '
        '(${watch.elapsedMicroseconds / 1000} µs per change)');
    expect(redraws, List.filled(40, 25), reason: 'every change redraws only its own field');
    expect(events, 1000);
    expect(dirty, 1000);
    expect(rowRedraws, 100);
    expect(watch.elapsedMilliseconds, lessThan(2000));
  });
}
