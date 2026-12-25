import 'package:cyrodracs_frontend/core/text.dart' as core;
import 'package:cyrodracs_frontend/core/value_model.dart';
import 'package:cyrodracs_frontend/widgets/fields/radio_group_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'field_test_support.dart';

void main() {
  final field = find.byType(RadioGroupField);
  const options = ['s', 'm', 'l'];
  String? group(WidgetTester tester) => tester.widget<RadioGroup<String>>(find.byType(RadioGroup<String>)).groupValue;

  testWidgets('value in: the chosen one; a value not in the list as an extra entry', (tester) async {
    await pumpField(tester, RadioGroupField(model: ValueModel<String?>('xl'), label: label('Size'), options: options));
    expect(group(tester), 'xl');
    expect(find.widgetWithText(RadioListTile<String>, 'xl'), findsOneWidget);
  });

  testWidgets('value out: a click writes the option', (tester) async {
    final model = ValueModel<String?>(null);
    await pumpField(tester, RadioGroupField(model: model, label: label('Size'), options: options));
    await tester.tap(find.widgetWithText(RadioListTile<String>, 'm'));
    await tester.pump();
    expect(model.value, 'm');
    expect(group(tester), 'm');
  });

  testWidgets('focus: Tab moves into the group', (tester) async {
    await pumpField(tester, RadioGroupField(model: ValueModel<String?>(null), label: label('Size'), options: options));
    await tabInto(tester);
    expect(focusInside(tester, field), isTrue);
  });

  testWidgets('read-only: no changes', (tester) async {
    final model = ValueModel<String?>('s', readOnly: true);
    await pumpField(tester, RadioGroupField(model: model, label: label('Size'), options: options));
    await tester.tap(find.widgetWithText(RadioListTile<String>, 'l'));
    await tester.pump();
    expect(model.value, 's');
    expect(group(tester), 's');
  });

  testWidgets('message: shown', (tester) async {
    await pumpField(
        tester,
        RadioGroupField(
            model: ValueModel<String?>(null, message: const core.Text.literal('Pick a size.')),
            label: label('Size'),
            options: options));
    expect(find.text('Pick a size.'), findsOneWidget);
  });
}
