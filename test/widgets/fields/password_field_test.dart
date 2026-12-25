import 'package:cyrodracs_frontend/core/text.dart' as core;
import 'package:cyrodracs_frontend/core/value_model.dart';
import 'package:cyrodracs_frontend/widgets/fields/password_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'field_test_support.dart';

void main() {
  final field = find.byType(PasswordField);
  TextField input(WidgetTester tester) =>
      tester.widget<TextField>(find.descendant(of: field, matching: find.byType(TextField)));

  testWidgets('value in: hidden until the eye is clicked', (tester) async {
    await pumpField(tester, PasswordField(model: ValueModel<String?>('secret'), label: label('Password')));
    expect(fieldText(tester, field), 'secret');
    expect(input(tester).obscureText, isTrue);
    await tester.tap(find.byIcon(Icons.visibility));
    await tester.pump();
    expect(input(tester).obscureText, isFalse);
  });

  testWidgets('value out: typing writes the model', (tester) async {
    final model = ValueModel<String?>(null);
    await pumpField(tester, PasswordField(model: model, label: label('Password')));
    await tester.enterText(field, 'abc');
    expect(model.value, 'abc');
  });

  testWidgets('focus: Tab moves into the field', (tester) async {
    await pumpField(tester, PasswordField(model: ValueModel<String?>(null), label: label('Password')));
    await tabInto(tester);
    expect(focusInside(tester, field), isTrue);
  });

  testWidgets('read-only: disabled', (tester) async {
    await pumpField(
        tester, PasswordField(model: ValueModel<String?>('x', readOnly: true), label: label('Password')));
    expect(fieldEnabled(tester, field), isFalse);
  });

  testWidgets('message: shown', (tester) async {
    await pumpField(
        tester,
        PasswordField(
            model: ValueModel<String?>('x', message: const core.Text.literal('Too weak.')),
            label: label('Password')));
    expect(find.text('Too weak.'), findsOneWidget);
  });
}
