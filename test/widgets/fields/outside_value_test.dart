import 'package:cyrodracs_frontend/core/value_model.dart';
import 'package:cyrodracs_frontend/widgets/fields/completion_text_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/date_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/date_range_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/date_time_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/field_model.dart';
import 'package:cyrodracs_frontend/widgets/fields/number_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/password_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/text_input_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/time_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/year_month_field.dart';
import 'package:cyrodracs_frontend/widgets/fields/year_picker_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'field_test_support.dart';

/// The fields that keep their own text follow a value changed from
/// outside, also to empty (decision BUG-datetext A): through the model's
/// listeners (a plain [ValueModel]) and through a new model on a redraw
/// (the form renderer's [BoundValueModel]).
class _Case<T> {
  const _Case(this.name, this.build, this.start, this.startText, this.next, this.nextText);
  final String name;
  final Widget Function(ValueModel<T> model) build;
  final T start;
  final String startText;
  final T next;
  final String nextText;
}

final _cases = <_Case<Object?>>[
  _Case<String?>('text', (m) => TextInputField(model: m, label: label('Name')), 'hello', 'hello', 'world', 'world'),
  _Case<String?>('e-mail', (m) => TextInputField(model: m, label: label('E-mail'), keyboardType: TextInputType.emailAddress),
      'a@b.at', 'a@b.at', 'c@d.at', 'c@d.at'),
  _Case<String?>('long text', (m) => TextInputField(model: m, label: label('Notes'), maxLines: 3, alignLabelWithHint: true),
      'line 1\nline 2', 'line 1\nline 2', 'other', 'other'),
  _Case<String?>('password', (m) => PasswordField(model: m, label: label('Password')), 'secret', 'secret', 'other',
      'other'),
  _Case<num?>('number', (m) => NumberField(model: m, label: label('Count')), 42, '42', 7.5, '7.5'),
  _Case<String?>('date', (m) => DateField(model: m, label: label('Date')), '2026-03-14', '2026-03-14',
      '2027-01-02', '2027-01-02'),
  _Case<String?>('time', (m) => TimeField(model: m, label: label('Start')), '10:00', '10:00', '16:30', '16:30'),
  _Case<String?>('date-time', (m) => DateTimeField(model: m, label: label('At')), '2026-03-14T10:00',
      '2026-03-14 10:00', '2027-01-02T08:05', '2027-01-02 08:05'),
  _Case<String?>('date range', (m) => DateRangeField(model: m, label: label('Trip')), '2026-03-14/2026-03-20',
      '2026-03-14 – 2026-03-20', '2027-01-02/2027-01-05', '2027-01-02 – 2027-01-05'),
  _Case<String?>('year-month', (m) => YearMonthField(model: m, label: label('Month')), '2026-03', '2026-03',
      '2027-01', '2027-01'),
  _Case<num?>('year', (m) => YearPickerField(model: m, label: label('Year')), 2026, '2026', 2027, '2027'),
  _Case<String?>('completion', (m) => CompletionTextField(model: m, label: label('Sort')), 'name', 'name',
      'city', 'city'),
];

/// Runs [body] for the case's types (the generic casts stay inside).
Future<void> _run<T>(_Case<T> c, WidgetTester tester) async {
  final field = find.byWidgetPredicate((w) => w is FieldWidget);
  // listeners: the same model, its value changed
  final model = ValueModel<T>(c.start);
  await pumpField(tester, c.build(model));
  expect(fieldText(tester, field), c.startText);
  model.value = c.next;
  await tester.pump();
  expect(fieldText(tester, field), c.nextText, reason: '${c.name}: changed through the model');
  model.value = null as T;
  await tester.pump();
  expect(fieldText(tester, field), '', reason: '${c.name}: emptied through the model');

  // redraw: a new model on each build, as the form renderer passes it
  T value = c.start;
  late StateSetter redraw;
  await pumpField(
      tester,
      StatefulBuilder(builder: (context, setState) {
        redraw = setState;
        return c.build(BoundValueModel<T>(read: () => value, write: (v, _) => value = v));
      }));
  // pumpField replaced the first tree: a fresh field
  expect(fieldText(tester, field), c.startText);
  redraw(() => value = c.next);
  await tester.pump();
  expect(fieldText(tester, field), c.nextText, reason: '${c.name}: changed on a redraw');
  redraw(() => value = null as T);
  await tester.pump();
  expect(fieldText(tester, field), '', reason: '${c.name}: emptied on a redraw');
}

void main() {
  for (final c in _cases) {
    testWidgets('${c.name}: a value changed from outside is shown, also when emptied', (tester) async {
      // the case's real type decides the model's type
      switch (c) {
        case final _Case<String?> s:
          await _run<String?>(s, tester);
        case final _Case<num?> n:
          await _run<num?>(n, tester);
      }
    });
  }

  group('typing in progress is kept on a redraw', () {
    Future<StateSetter> pumpBound<T>(WidgetTester tester, T Function() read, void Function(T) write,
        Widget Function(ValueModel<T>) build) async {
      late StateSetter redraw;
      await pumpField(
          tester,
          StatefulBuilder(builder: (context, setState) {
            redraw = setState;
            return build(BoundValueModel<T>(read: read, write: (v, _) => write(v)));
          }));
      return redraw;
    }

    final field = find.byWidgetPredicate((w) => w is FieldWidget);

    testWidgets('year-month: half a year-month stays while the value does not change', (tester) async {
      String? value = '2026-03';
      final redraw = await pumpBound<String?>(tester, () => value, (v) => value = v,
          (m) => YearMonthField(model: m, label: label('Month')));
      await tester.enterText(field, '2027-0');
      redraw(() {});
      await tester.pump();
      expect(fieldText(tester, field), '2027-0');
      expect(value, '2026-03');
    });

    testWidgets('year: typed text that is no number stays', (tester) async {
      num? value = 2026;
      final redraw = await pumpBound<num?>(tester, () => value, (v) => value = v,
          (m) => YearPickerField(model: m, label: label('Year')));
      await tester.enterText(field, '20x');
      redraw(() {});
      await tester.pump();
      expect(fieldText(tester, field), '20x');
      await tester.enterText(field, '2031');
      redraw(() {});
      await tester.pump();
      expect((fieldText(tester, field), value), ('2031', 2031));
    });

    testWidgets('completion: blanks the form reads as empty stay', (tester) async {
      String? value = 'name';
      // the form turns blank text into no value
      final redraw = await pumpBound<String?>(tester, () => value,
          (v) => value = v == null || v.trim().isEmpty ? null : v,
          (m) => CompletionTextField(model: m, label: label('Sort')));
      await tester.enterText(field, '  ');
      redraw(() {});
      await tester.pump();
      expect((fieldText(tester, field), value), ('  ', null));
    });

    testWidgets('number: text that is no number yet stays', (tester) async {
      Object? value = 42;
      final redraw = await pumpBound<Object?>(tester, () => value, (v) => value = v,
          (m) => NumberField(model: m, label: label('Count')));
      for (final typed in ['-', '4.', '4.0', '-0']) {
        await tester.enterText(field, typed);
        redraw(() {});
        await tester.pump();
        expect(fieldText(tester, field), typed, reason: typed);
      }
      await tester.enterText(field, '4.');
      redraw(() {});
      await tester.pump();
      expect((fieldText(tester, field), value), ('4.', 4));
      // then emptied from outside
      redraw(() => value = null);
      await tester.pump();
      expect(fieldText(tester, field), '');
    });

    testWidgets('text: blanks the form reads as empty stay, a new value replaces them', (tester) async {
      String? value = 'hello';
      final redraw = await pumpBound<String?>(tester, () => value,
          (v) => value = v == null || v.trim().isEmpty ? null : v,
          (m) => TextInputField(model: m, label: label('Name')));
      await tester.enterText(field, '  ');
      redraw(() {});
      await tester.pump();
      expect((fieldText(tester, field), value), ('  ', null));
      await tester.enterText(field, 'hel');
      redraw(() {});
      await tester.pump();
      expect((fieldText(tester, field), value), ('hel', 'hel'));
      redraw(() => value = 'world');
      await tester.pump();
      expect(fieldText(tester, field), 'world');
    });

    testWidgets('date: a picked value is not replaced by its own echo', (tester) async {
      String? value = '2026-03-14';
      final redraw = await pumpBound<String?>(tester, () => value, (v) => value = v,
          (m) => DateField(model: m, label: label('Date')));
      await tester.tap(find.byIcon(Icons.clear));
      redraw(() {});
      await tester.pump();
      expect((fieldText(tester, field), value), ('', null));
    });
  });
}
