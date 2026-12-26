import 'package:cyrodracs_frontend/core/display.dart';
import 'package:cyrodracs_frontend/core/value_model.dart';
import 'package:cyrodracs_frontend/widgets/display/card_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fields/field_test_support.dart';
import 'display_test_support.dart';

/// The Card (widgetLibrary.md WG8.1): outlined surface, title, body, strip.
void main() {
  testWidgets('value in: title and body on an outlined surface, the strip in the tone\'s colour', (tester) async {
    for (final t in DisplayTone.values) {
      await pumpField(tester,
          CardWidget(model: ValueModel<Object?>('A camera.'), tone: t, label: label('About'), testIdBase: 'field.f.e'));
      final outer = tester.widget<Container>(
          find.descendant(of: partOf('display'), matching: find.byType(Container)).first);
      final d = outer.decoration! as BoxDecoration;
      expect((d.border! as Border).top.color, Color(tokens.colors.cardBorder));
      expect(d.borderRadius, BorderRadius.circular(tokens.radius.control), reason: 'square, as cards are');
      final strips = tester
          .widgetList<Container>(find.descendant(of: partOf('display'), matching: find.byType(Container)))
          .where((c) => c.color != null)
          .map((c) => c.color)
          .toList();
      expect(strips, t == DisplayTone.neutral ? isEmpty : [fillOf(t)], reason: '$t');
      expect(find.text('About'), findsOneWidget);
      expect(find.descendant(of: partOf('value'), matching: find.text('A camera.')), findsOneWidget);
      expect(textColor(tester, 'About'), Color(tokens.colors.strongText));
    }
  });

  testWidgets('a model change redraws the body', (tester) async {
    final model = ValueModel<Object?>('one');
    await pumpField(tester, CardWidget(model: model, label: label('About')));
    model.value = 'two';
    await tester.pump();
    expect(find.text('two'), findsOneWidget);
  });

  testWidgets('message, loading, nothing to edit', (tester) async {
    await checkStates(tester, CardWidget(model: ValueModel<Object?>('x'), label: label('About')));
    await pumpLoading(tester, CardWidget(model: ValueModel<Object?>('x'), loading: true));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
  });
}
