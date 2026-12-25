import 'package:cyrodracs_frontend/core/text.dart' as core;
import 'package:cyrodracs_frontend/core/value_model.dart';
import 'package:cyrodracs_frontend/widgets/fields/field_model.dart';
import 'package:cyrodracs_frontend/widgets/fields/select_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'field_test_support.dart';

void main() {
  final field = find.byType(SelectField);
  const options = ['red', 'green'];

  testWidgets('value in: shown; a value not in the list stays as an extra entry', (tester) async {
    await pumpField(tester, SelectField(model: ValueModel<String?>('blue'), label: label('Colour'), options: options));
    expect(find.text('blue (not in the list)'), findsOneWidget);
  });

  testWidgets('value out: a picked option; "(none)" is null', (tester) async {
    final model = ValueModel<String?>(null);
    await pumpField(tester, SelectField(model: model, label: label('Colour'), options: options));
    await tester.tap(field);
    await tester.pumpAndSettle();
    await tester.tap(find.text('green').last);
    await tester.pumpAndSettle();
    expect(model.value, 'green');
    await tester.tap(field);
    await tester.pumpAndSettle();
    await tester.tap(find.text('(none)').last);
    await tester.pumpAndSettle();
    expect(model.value, isNull);
  });

  testWidgets('a bound model hears every pick, also the same option again', (tester) async {
    final writes = <String?>[];
    final model = BoundValueModel<String?>(read: () => 'red', write: (v, _) => writes.add(v));
    await pumpField(tester, SelectField(model: model, label: label('Colour'), options: options));
    for (var i = 0; i < 2; i++) {
      await tester.tap(field);
      await tester.pumpAndSettle();
      await tester.tap(find.text('green').last);
      await tester.pumpAndSettle();
    }
    expect(writes, ['green', 'green']);
  });

  testWidgets('focus: Tab moves into the field', (tester) async {
    await pumpField(tester, SelectField(model: ValueModel<String?>(null), label: label('Colour'), options: options));
    await tabInto(tester);
    expect(focusInside(tester, field), isTrue);
  });

  testWidgets('read-only: disabled', (tester) async {
    await pumpField(tester,
        SelectField(model: ValueModel<String?>('red', readOnly: true), label: label('Colour'), options: options));
    final dropdown = tester.widget<DropdownButton<String>>(find.byType(DropdownButton<String>));
    expect(dropdown.onChanged, isNull);
  });

  testWidgets('message: shown', (tester) async {
    await pumpField(
        tester,
        SelectField(
            model: ValueModel<String?>(null, message: const core.Text.literal('Pick one.')),
            label: label('Colour'),
            options: options));
    expect(find.text('Pick one.'), findsOneWidget);
  });
}
