import 'package:cyrodracs_frontend/core/text.dart' as core;
import 'package:cyrodracs_frontend/core/value_model.dart';
import 'package:cyrodracs_frontend/widgets/fields/completion_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/finders.dart';
import 'field_test_support.dart';

/// The text with completions (widgetLibrary.md WG8.1, code-only): the
/// config editor's sort field since phase WB5b.
void main() {
  final field = find.byType(CompletionTextField);
  const completions = [
    FieldCompletion('name', javaType: 'String'),
    FieldCompletion('lastName', javaType: 'String'),
    FieldCompletion('nationality', leaf: false, javaType: 'Country'),
  ];

  CompletionTextField make(ValueModel<String?> model, {List<FieldCompletion> list = completions}) =>
      CompletionTextField(
          model: model, label: label('Field'), completions: list, prefix: 'Contact.', testIdBase: 'f');

  testWidgets('value in: the text, the prefix and the matching completions', (tester) async {
    await pumpField(tester, make(ValueModel<String?>('name')));
    expect(fieldText(tester, field), 'name');
    expect(find.text('Contact.'), findsOneWidget);
    expect(byTestId('f.completion.name'), findsOneWidget);
    expect(byTestId('f.completion.lastName'), findsOneWidget);
    expect(byTestId('f.completion.nationality'), findsNothing);
  });

  testWidgets('value out: typing writes the model and narrows the list; a click takes a completion',
      (tester) async {
    final model = ValueModel<String?>(null);
    await pumpField(tester, make(model));
    expect(find.text('nationality'), findsOneWidget, reason: 'empty text: all');
    await tester.enterText(field, 'nat');
    await tester.pump();
    expect(model.value, 'nat');
    expect(find.text('name'), findsNothing);
    await tester.tap(find.text('nationality'));
    await tester.pump();
    expect(model.value, 'nationality');
    expect(fieldText(tester, field), 'nationality');
  });

  testWidgets('no completions: no prefix, no list', (tester) async {
    await pumpField(tester, make(ValueModel<String?>('x'), list: const []));
    expect(find.text('Contact.'), findsNothing);
    expect(find.byType(ListView), findsNothing);
  });

  testWidgets('focus: Tab moves into the field', (tester) async {
    await pumpField(tester, make(ValueModel<String?>(null)));
    await tabInto(tester);
    expect(focusInside(tester, field), isTrue);
  });

  testWidgets('read-only: disabled, no list', (tester) async {
    await pumpField(tester, make(ValueModel<String?>('n', readOnly: true)));
    expect(fieldEnabled(tester, field), isFalse);
    expect(find.byType(ListView), findsNothing);
  });

  testWidgets('message: shown with the field', (tester) async {
    final model = ValueModel<String?>('x');
    await pumpField(tester, make(model));
    model.message = const core.Text.literal('No attribute x.');
    await tester.pump();
    expect(find.text('No attribute x.'), findsOneWidget);
  });
}
