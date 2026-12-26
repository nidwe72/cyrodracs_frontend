import 'package:cyrodracs_frontend/core/display.dart';
import 'package:cyrodracs_frontend/core/value_model.dart';
import 'package:cyrodracs_frontend/widgets/display/status_dot_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fields/field_test_support.dart';
import 'display_test_support.dart';

/// The status dot (widgetLibrary.md WG8.1): a dot in the tone's colour and the text.
void main() {
  testWidgets('value in: the label above, a round dot in the tone\'s colour, the text', (tester) async {
    for (final t in DisplayTone.values) {
      await pumpField(tester,
          StatusDotWidget(model: ValueModel<Object?>('active'), tone: t, label: label('State'), testIdBase: 'field.f.e'));
      final dot = tester.widget<Container>(find.descendant(of: partOf('display'), matching: find.byType(Container)).first);
      final d = dot.decoration! as BoxDecoration;
      expect(d.shape, BoxShape.circle);
      expect(d.color, fillOf(t), reason: '$t');
      expect(find.text('State'), findsOneWidget);
      expect(find.descendant(of: partOf('value'), matching: find.text('active')), findsOneWidget);
      expect(textColor(tester, 'active'), Color(tokens.colors.text));
    }
  });

  testWidgets('a model change redraws the text', (tester) async {
    final model = ValueModel<Object?>('on');
    await pumpField(tester, StatusDotWidget(model: model));
    model.value = ['a', 'b'];
    await tester.pump();
    expect(find.text('a, b'), findsOneWidget);
  });

  testWidgets('message, nothing to edit', (tester) async {
    await checkStates(tester, StatusDotWidget(model: ValueModel<Object?>('x'), label: label('State')));
  });
}
