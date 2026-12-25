import 'package:cyrodracs_frontend/core/text.dart' as core;
import 'package:cyrodracs_frontend/core/value_model.dart';
import 'package:cyrodracs_frontend/widgets/fields/text_input_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'field_test_support.dart';

void main() {
  final field = find.byType(TextInputField);

  testWidgets('value in: the model\'s value is shown', (tester) async {
    await pumpField(tester, TextInputField(model: ValueModel<String?>('Nikon'), label: label('Name')));
    expect(fieldText(tester, field), 'Nikon');
    expect(find.text('Name'), findsOneWidget);
  });

  testWidgets('value out: typing writes the model', (tester) async {
    final model = ValueModel<String?>(null);
    await pumpField(tester, TextInputField(model: model, label: label('Name')));
    await tester.enterText(field, 'Canon');
    expect(model.value, 'Canon');
  });

  testWidgets('long text and e-mail variants', (tester) async {
    await pumpField(
        tester,
        TextInputField(
            model: ValueModel<String?>('a'),
            label: label('Notes'),
            maxLines: 3,
            alignLabelWithHint: true,
            keyboardType: TextInputType.emailAddress));
    final t = tester.widget<TextField>(find.descendant(of: field, matching: find.byType(TextField)));
    expect(t.maxLines, 3);
    expect(t.keyboardType, TextInputType.emailAddress);
    expect(t.decoration!.alignLabelWithHint, isTrue);
  });

  testWidgets('focus: Tab moves into the field', (tester) async {
    await pumpField(tester, TextInputField(model: ValueModel<String?>(null), label: label('Name')));
    await tabInto(tester);
    expect(focusInside(tester, field), isTrue);
  });

  testWidgets('read-only: disabled, no writes', (tester) async {
    final model = ValueModel<String?>('x', readOnly: true);
    await pumpField(tester, TextInputField(model: model, label: label('Name')));
    expect(fieldEnabled(tester, field), isFalse);
  });

  testWidgets('message: shown with the field, gone when cleared', (tester) async {
    final model = ValueModel<String?>('x');
    await pumpField(tester, TextInputField(model: model, label: label('Name')));
    model.message = const core.Text.literal('Too short.');
    await tester.pump();
    expect(find.text('Too short.'), findsOneWidget);
    model.message = null;
    await tester.pump();
    expect(find.text('Too short.'), findsNothing);
  });
}
