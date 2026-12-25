import 'package:cyrodracs_frontend/core/text.dart' as core;
import 'package:cyrodracs_frontend/core/value_model.dart';
import 'package:cyrodracs_frontend/widgets/fields/rating_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'field_test_support.dart';

void main() {
  final field = find.byType(RatingField);

  testWidgets('value in: that many stars of max', (tester) async {
    await pumpField(tester, RatingField(model: ValueModel<int?>(3), label: label('Stars'), max: 5));
    expect(find.byIcon(Icons.star), findsNWidgets(3));
    expect(find.byIcon(Icons.star_border), findsNWidgets(2));
  });

  testWidgets('value out: a star sets 1..max; the current star clears (null)', (tester) async {
    final model = ValueModel<int?>(null);
    await pumpField(tester, RatingField(model: model, label: label('Stars'), max: 5));
    await tester.tap(find.byIcon(Icons.star_border).at(3));
    await tester.pump();
    expect(model.value, 4);
    await tester.tap(find.byIcon(Icons.star).at(3));
    await tester.pump();
    expect(model.value, isNull);
    expect(find.byIcon(Icons.star), findsNothing);
  });

  testWidgets('focus: stars are clicked, not a stop of Tab', (tester) async {
    await pumpField(tester, RatingField(model: ValueModel<int?>(null), label: label('Stars'), max: 5));
    await tabInto(tester);
    expect(focusInside(tester, field), isFalse);
  });

  testWidgets('read-only: no changes', (tester) async {
    final model = ValueModel<int?>(2, readOnly: true);
    await pumpField(tester, RatingField(model: model, label: label('Stars'), max: 5));
    await tester.tap(find.byIcon(Icons.star_border).first);
    await tester.pump();
    expect(model.value, 2);
    expect(find.byIcon(Icons.star), findsNWidgets(2));
  });

  testWidgets('message: shown', (tester) async {
    await pumpField(
        tester,
        RatingField(
            model: ValueModel<int?>(null, message: const core.Text.literal('Rate it.')), label: label('Stars'), max: 5));
    expect(find.text('Rate it.'), findsOneWidget);
  });
}
