import 'package:cyrodracs_frontend/core/display.dart';
import 'package:cyrodracs_frontend/core/models/data_form_element.dart';
import 'package:flutter_test/flutter_test.dart';

/// The display widgets' core part (widgetLibrary.md WG8.1, WG4.2): tones,
/// renderers and the display element types.
void main() {
  test('tones parse from the configured value; none or unknown is neutral', () {
    expect(DisplayTone.parse('WARNING'), DisplayTone.warning);
    expect(DisplayTone.parse('success'), DisplayTone.success);
    expect(DisplayTone.parse(null), DisplayTone.neutral);
    expect(DisplayTone.parse('PURPLE'), DisplayTone.neutral);
    expect(DisplayTone.values.map((t) => t.name.toUpperCase()), ['NEUTRAL', 'PRIMARY', 'SUCCESS', 'WARNING', 'ERROR'],
        reason: 'the backend enum DisplayTone');
  });

  test('the plain renderer draws a value as a locked value does', () {
    expect(plainDisplay(null), '');
    expect(plainDisplay(3.0), '3');
    expect(plainDisplay(2.5), '2.5');
    expect(plainDisplay(['a', 1.0]), 'a, 1');
    expect(plainDisplay(true), 'true');
  });

  test('a template renderer: a record by its fields, any other value as {{value}}', () {
    expect(templateDisplay('{{name}} ({{year}})')({'name': 'F3', 'year': 1980}), 'F3 (1980)');
    expect(templateDisplay('Kind: {{value}}')('PERSON'), 'Kind: PERSON');
  });

  test('the five display types come from the backend values and are never written', () {
    for (final raw in ['ALERT', 'BADGE', 'CHIP', 'CARD', 'STATUS_DOT']) {
      final t = parseElementType(raw);
      expect(displayElementTypes, contains(t), reason: raw);
      final e = DataFormElement(key: 'e', label: 'e', type: t!, editable: true);
      expect(e.isWritable, isFalse, reason: raw);
    }
    expect(displayElementTypes, hasLength(5));
  });
}
