import 'package:cyrodracs_frontend/core/text.dart' as core;
import 'package:cyrodracs_frontend/core/value_model.dart';
import 'package:cyrodracs_frontend/widgets/fields/checkbox_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'field_test_support.dart';

void main() {
  final field = find.byType(CheckboxField);

  testWidgets('value in: on, with the label', (tester) async {
    await pumpField(tester, CheckboxField(model: ValueModel(true), label: label('Active')));
    expect(tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value, isTrue);
    expect(find.text('Active'), findsOneWidget);
  });

  testWidgets('value out: a click writes the opposite', (tester) async {
    final model = ValueModel(false);
    await pumpField(tester, CheckboxField(model: model, label: label('Active')));
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    expect(model.value, isTrue);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    expect(model.value, isFalse);
  });

  testWidgets('focus: Tab moves into the field', (tester) async {
    await pumpField(tester, CheckboxField(model: ValueModel(false), label: label('Active')));
    await tabInto(tester);
    expect(focusInside(tester, field), isTrue);
  });

  testWidgets('read-only: disabled', (tester) async {
    await pumpField(tester, CheckboxField(model: ValueModel(false, readOnly: true), label: label('Active')));
    expect(tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).onChanged, isNull);
  });

  testWidgets('message: shown', (tester) async {
    await pumpField(
        tester, CheckboxField(model: ValueModel(false, message: const core.Text.literal('Must be on.')), label: label('Active')));
    expect(find.text('Must be on.'), findsOneWidget);
  });
}
