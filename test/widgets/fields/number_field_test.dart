import 'package:cyrodracs_frontend/core/text.dart' as core;
import 'package:cyrodracs_frontend/core/value_model.dart';
import 'package:cyrodracs_frontend/widgets/fields/number_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'field_test_support.dart';

void main() {
  final field = find.byType(NumberField);

  testWidgets('value in: a whole double without ".0"', (tester) async {
    await pumpField(tester, NumberField(model: ValueModel<Object?>(42.0), label: label('Weight')));
    expect(fieldText(tester, field), '42');
  });

  testWidgets('value out: numbers, empty is null, other text keeps the last number', (tester) async {
    final model = ValueModel<Object?>(null);
    var typing = 0;
    await pumpField(tester, NumberField(model: model, label: label('Weight'), onTyping: () => typing++));
    await tester.enterText(field, '12.5');
    expect(model.value, 12.5);
    await tester.enterText(field, '12x');
    expect(model.value, 12.5);
    await tester.enterText(field, '');
    expect(model.value, isNull);
    expect(typing, 3, reason: 'every keystroke reported, also text that is no number');
  });

  testWidgets('"Not a number" when the form validates', (tester) async {
    await pumpField(tester, NumberField(model: ValueModel<Object?>(null), label: label('Weight')));
    await tester.enterText(field, 'abc');
    Form.of(tester.element(field)).validate();
    await tester.pump();
    expect(find.text('Not a number'), findsOneWidget);
  });

  testWidgets('focus: Tab moves into the field', (tester) async {
    await pumpField(tester, NumberField(model: ValueModel<Object?>(null), label: label('Weight')));
    await tabInto(tester);
    expect(focusInside(tester, field), isTrue);
  });

  testWidgets('read-only: disabled', (tester) async {
    await pumpField(tester, NumberField(model: ValueModel<Object?>(1, readOnly: true), label: label('Weight')));
    expect(fieldEnabled(tester, field), isFalse);
  });

  testWidgets('message: shown', (tester) async {
    final model = ValueModel<Object?>(1);
    await pumpField(tester, NumberField(model: model, label: label('Weight')));
    model.message = const core.Text.literal('Too heavy.');
    await tester.pump();
    expect(find.text('Too heavy.'), findsOneWidget);
  });
}
