import 'package:cyrodracs_frontend/core/display.dart';
import 'package:cyrodracs_frontend/core/value_model.dart';
import 'package:cyrodracs_frontend/widgets/display/badge_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fields/field_test_support.dart';
import 'display_test_support.dart';

/// The Badge (widgetLibrary.md WG8.1): small bold text on the tone's box.
void main() {
  testWidgets('value in: the label above, the text on the tone\'s box', (tester) async {
    for (final t in DisplayTone.values) {
      await pumpField(tester,
          BadgeWidget(model: ValueModel<Object?>('PERSON'), tone: t, label: label('Kind'), testIdBase: 'field.f.e'));
      expect(find.text('Kind'), findsOneWidget);
      expect(boxColor(tester, partOf('display')), fillOf(t), reason: '$t');
      expect(find.descendant(of: partOf('value'), matching: find.text('PERSON')), findsOneWidget);
      expect(textColor(tester, 'PERSON'), onOf(t), reason: '$t');
      expect(tester.widget<Text>(find.text('PERSON')).style!.fontWeight, FontWeight.bold);
    }
  });

  testWidgets('a model change redraws; no value: no box', (tester) async {
    final model = ValueModel<Object?>('A');
    await pumpField(tester, BadgeWidget(model: model, testIdBase: 'field.f.e'));
    model.value = null;
    await tester.pump();
    expect(partOf('value'), findsNothing);
    model.value = 3.0;
    await tester.pump();
    expect(find.text('3'), findsOneWidget, reason: 'the plain renderer');
  });

  testWidgets('message, loading, nothing to edit', (tester) async {
    await checkStates(tester, BadgeWidget(model: ValueModel<Object?>('x'), label: label('Kind')));
    await pumpLoading(tester, BadgeWidget(model: ValueModel<Object?>('x'), loading: true));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
  });
}
