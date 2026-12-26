import 'package:cyrodracs_frontend/core/description.dart';
import 'package:cyrodracs_frontend/core/display.dart';
import 'package:cyrodracs_frontend/models/data_form_element.dart';
import 'package:cyrodracs_frontend/widgets/display/alert_widget.dart';
import 'package:cyrodracs_frontend/widgets/display/badge_widget.dart';
import 'package:cyrodracs_frontend/widgets/display/card_widget.dart';
import 'package:cyrodracs_frontend/widgets/display/chip_widget.dart';
import 'package:cyrodracs_frontend/widgets/display/status_dot_widget.dart';
import 'package:cyrodracs_frontend/widgets/fields/locked_value.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/finders.dart';
import '../support/form_harness.dart';

/// Display elements in a configured form (widgetLibrary.md WG8.1, WG8.2,
/// phase WB6): the renderer draws ALERT, BADGE, CHIP, CARD and STATUS_DOT
/// from the record's values with the configured tone and never writes them,
/// even when the configuration says Editable.
void main() {
  Map<String, dynamic> display(String key, String type, {String? tone, bool editable = false}) =>
      {...element(key, type, editable: editable), if (tone != null) 'tone': tone};

  testWidgets('each display type draws its widget with its tone; none is written', (tester) async {
    Map<String, dynamic>? baseline;
    await pumpForm(
      tester,
      [
        element('name', 'inputString'),
        display('note', 'ALERT', tone: 'WARNING'),
        display('kind', 'BADGE', tone: 'PRIMARY', editable: true),
        display('brands', 'CHIP'),
        display('about', 'CARD', tone: 'SUCCESS'),
        display('state', 'STATUS_DOT', tone: 'ERROR'),
      ],
      initialValues: {
        'name': 'F3',
        'note': 'Sold under another name.',
        'kind': 'PERSON',
        'brands': ['Nikon', 'Leica'],
        'about': 'A camera.',
        'state': 'closed',
      },
      onBaselineReady: (v) => baseline = v,
    );
    expect(tester.widget<AlertWidget>(find.byType(AlertWidget)).tone, DisplayTone.warning);
    expect(tester.widget<BadgeWidget>(find.byType(BadgeWidget)).tone, DisplayTone.primary);
    expect(tester.widget<ChipWidget>(find.byType(ChipWidget)).tone, DisplayTone.neutral, reason: 'no tone');
    expect(tester.widget<CardWidget>(find.byType(CardWidget)).tone, DisplayTone.success);
    expect(tester.widget<StatusDotWidget>(find.byType(StatusDotWidget)).tone, DisplayTone.error);
    expect(find.descendant(of: byTestId('field.testForm.note.value'), matching: find.text('Sold under another name.')),
        findsOneWidget);
    expect(find.descendant(of: byTestId('field.testForm.kind.value'), matching: find.text('PERSON')), findsOneWidget,
        reason: 'a display element, not a field, also when Editable is set');
    expect(byTestId('field.testForm.brands.chip.1'), findsOneWidget);
    expect(find.text('A camera.'), findsOneWidget);
    expect(find.text('closed'), findsOneWidget);
    expect(find.byType(LockedValue), findsNothing, reason: 'not drawn as locked values');
    expect(baseline!.keys, ['name'], reason: 'display elements are never written');
  });

  test('the tone travels through the description and its JSON, only when set', () {
    final e = ElementDescription.fromDataFormElement(DataFormElement.fromJson(display('note', 'ALERT', tone: 'WARNING')));
    expect(e.tone, 'WARNING');
    expect(e.isWritable, isFalse);
    expect(ElementDescription.fromJson(e.toJson()).tone, 'WARNING');
    expect(e.toDataFormElement().tone, 'WARNING');
    final plain = ElementDescription.fromDataFormElement(DataFormElement.fromJson(element('name', 'inputString')));
    expect(plain.toJson().containsKey('tone'), isFalse, reason: 'the JSON of other elements is unchanged');
  });
}
