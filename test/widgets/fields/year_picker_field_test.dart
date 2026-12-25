import 'package:cyrodracs_frontend/core/text.dart' as core;
import 'package:cyrodracs_frontend/core/value_model.dart';
import 'package:cyrodracs_frontend/widgets/fields/field_model.dart';
import 'package:cyrodracs_frontend/widgets/fields/year_picker_field.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/finders.dart';
import 'field_test_support.dart';

void main() {
  final field = find.byType(YearPickerField);
  Finder part(String p) => byTestId('base.$p');

  testWidgets('value in: the year is shown; parts named from the base', (tester) async {
    await pumpField(
        tester, YearPickerField(model: ValueModel<num?>(2024), label: label('Year'), testIdBase: 'base'));
    expect(fieldText(tester, field), '2024');
    for (final p in ['up', 'down', 'pick']) {
      expect(part(p), findsOneWidget, reason: p);
    }
  });

  testWidgets('value out: typed, stepped and picked, each with how it was made', (tester) async {
    final writes = <(num?, ChangedBy?)>[];
    final model = BoundValueModel<num?>(read: () => 2024, write: (v, how) => writes.add((v, how)));
    await pumpField(tester, YearPickerField(model: model, label: label('Year'), testIdBase: 'base'));
    await tester.enterText(field, '2030');
    await tester.tap(part('up'));
    await tester.pump();
    await tester.tap(part('pick'));
    await tester.pump();
    expect(part('years'), findsOneWidget);
    expect(find.descendant(of: part('decade'), matching: find.text('2030 – 2039')), findsOneWidget);
    await tester.tap(part('year.2035'));
    await tester.pump();
    expect(writes, [(2030, null), (2031, ChangedBy.step), (2035, ChangedBy.pick)]);
    expect(part('years'), findsNothing);
  });

  testWidgets('a plain value model takes the value', (tester) async {
    final model = ValueModel<num?>(null);
    await pumpField(tester, YearPickerField(model: model, label: label('Year')));
    await tester.enterText(field, '1999');
    expect(model.value, 1999);
  });

  testWidgets('focus: Tab moves into the field', (tester) async {
    await pumpField(tester, YearPickerField(model: ValueModel<num?>(null), label: label('Year')));
    await tabInto(tester);
    expect(focusInside(tester, field), isTrue);
  });

  testWidgets('read-only: disabled, the buttons do nothing', (tester) async {
    final model = ValueModel<num?>(2024, readOnly: true);
    await pumpField(tester, YearPickerField(model: model, label: label('Year'), testIdBase: 'base'));
    expect(fieldEnabled(tester, field), isFalse);
    await tester.tap(part('up'), warnIfMissed: false);
    await tester.pump();
    expect(model.value, 2024);
    expect(fieldText(tester, field), '2024');
  });

  testWidgets('message: shown', (tester) async {
    await pumpField(
        tester,
        YearPickerField(
            model: ValueModel<num?>(2200, message: const core.Text.literal('Too late.')), label: label('Year')));
    expect(find.text('Too late.'), findsOneWidget);
  });
}
