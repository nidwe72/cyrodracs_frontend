import 'package:cyrodracs_frontend/widgets/fields/field_message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/finders.dart';
import 'field_test_support.dart';

/// The message place under a field (display): always there, the message
/// in part `<base>.invalid`, the field red while there is one.
void main() {
  Widget withMessage(String? message) => FieldMessage(
      testIdBase: 'field.f.name',
      message: message,
      child: const TextField(decoration: InputDecoration(labelText: 'Name')));

  testWidgets('no message: an empty place, the field as it is', (tester) async {
    await pumpField(tester, withMessage(null));
    final text = tester.widget<Text>(find.descendant(of: byTestId('field.f.name.invalid'), matching: find.byType(Text)));
    expect(text.data, '');
  });

  testWidgets('message: shown under the field in the error colour, the field outlined red', (tester) async {
    await pumpField(tester, withMessage('Too short.'));
    final text = tester.widget<Text>(find.text('Too short.'));
    final theme = Theme.of(tester.element(find.byType(FieldMessage)));
    expect(text.style!.color, theme.colorScheme.error);
    final inner = Theme.of(tester.element(find.byType(TextField).last));
    expect(inner.inputDecorationTheme.enabledBorder!.borderSide.color, theme.colorScheme.error);
  });

  testWidgets('a message coming keeps the field (focus and text stay)', (tester) async {
    await pumpField(tester, withMessage(null));
    await tester.enterText(find.byType(TextField).last, 'ab');
    final before = tester.state(find.byType(EditableText).last);
    await pumpField(tester, withMessage('Too short.'));
    expect(identical(tester.state(find.byType(EditableText).last), before), isTrue);
  });
}
