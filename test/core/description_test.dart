// Element and form descriptions v1 (widgetLibrary.md WG12.3): a 1:1
// mapping from today's DataForm / DataFormElement and a JSON round trip,
// over the element shapes the tests use (form_harness.dart element(), the
// events app's configuration).
import 'dart:convert';

import 'package:cyrodracs_frontend/core/description.dart';
import 'package:cyrodracs_frontend/core/models/data_form.dart';
import 'package:cyrodracs_frontend/core/models/data_form_element.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/events_app.dart';
import '../support/form_harness.dart';

/// Every field of an element, for comparing two of them.
Map<String, Object?> _fields(DataFormElement e) => {
      'key': e.key,
      'label': e.label,
      'type': e.type,
      'dataBinding': e.dataBinding,
      'dataBindingNodeId': e.dataBindingNodeId,
      'entityProviderRef': e.entityProviderRef,
      'entityProviderRefNodeId': e.entityProviderRefNodeId,
      'entityRendererRef': e.entityRendererRef,
      'entityRendererRefNodeId': e.entityRendererRefNodeId,
      'options': e.options,
      'cols': e.cols,
      'breakBefore': e.breakBefore,
      'min': e.min,
      'max': e.max,
      'rows': e.rows,
      'tableColumns': [for (final c in e.tableColumns) [c.key, c.header, c.entityRendererRef]],
      'reloadOnChangeOf': e.reloadOnChangeOf,
      'mandatory': e.mandatory,
      'editable': e.editable,
      'editabilityExpressionRef': e.editabilityExpressionRef,
      'bindingProblem': e.bindingProblem,
      'parentReference': e.parentReference,
      'dataFormRef': e.dataFormRef,
      'allowAdd': e.allowAdd,
      'rowFormLabel': e.rowFormLabel,
      'unknownType': e.unknownType,
    };

/// The element JSON shapes: the harness's, and the events app's
/// configuration (its elements carry `code`; the app uses it as key and
/// label, see app_view.dart).
List<Map<String, dynamic>> _shapes() => [
      element('name', 'INPUT_STRING', mandatory: true),
      element('producer', 'ENTITY_SELECT', provider: 'allProducers', renderer: 'producerName'),
      element('producer.country', 'INPUT_STRING', binding: 'producer.country'),
      element('year', 'YEAR_PICKER', editabilityRule: 'isOld'),
      element('mount', 'SELECT', options: ['F', 'Z'], reloadOnChangeOf: ['producer']),
      element('broken', 'INPUT_STRING', bindingProblem: 'no attribute broken'),
      element('weird', 'NO_SUCH_TYPE'),
      {...element('dims', 'SLIDER'), 'min': 1, 'max': 2.5, 'cols': 6, 'breakBefore': true, 'rows': 3},
      for (final form in eventsAppConfig()['dataForms'] as List)
        for (final e in (form as Map)['elements'] as List)
          {...(e as Map<String, dynamic>), 'key': e['code'], 'label': e['code']},
    ];

void main() {
  test('every shape: DataFormElement → description → JSON → description → DataFormElement', () {
    final shapes = _shapes();
    expect(shapes.length, greaterThan(12));
    for (final json in shapes) {
      final original = DataFormElement.fromJson(json);
      final d = ElementDescription.fromDataFormElement(original);
      final wire = jsonDecode(jsonEncode(d.toJson())) as Map<String, dynamic>;
      final back = ElementDescription.fromJson(wire);
      expect(_fields(back.toDataFormElement()), _fields(original), reason: '${json['key']}');
      expect(back.toJson(), d.toJson(), reason: '${json['key']}');
    }
  });

  test('v1 adds v, widget and renderer', () {
    final d = ElementDescription.fromDataFormElement(DataFormElement.fromJson(
        element('producer', 'ENTITY_SELECT', provider: 'allProducers', renderer: 'producerName')));
    final json = d.toJson();
    expect(json['v'], 1);
    expect(json['widget'], 'entitySelect');
    expect(json['renderer'], isNull);
    expect(json['entityRendererRef'], 'producerName');
    final grid = DataFormElement.fromJson(eventsAppConfig()['dataForms'][0]['elements'][3]
      ..['key'] = 'registrations'
      ..['label'] = 'registrations');
    final g = ElementDescription.fromDataFormElement(grid).toJson();
    expect((g['widget'], g['parentReference'], g['dataFormRef']), ('grid', 'event', 'registrationForm'));
    expect((g['tableColumns'] as List).length, 2);
  });

  test('a form: DataForm → FormDescription → JSON and back', () {
    final form = DataForm.fromJson({
      'code': 'lensForm',
      'entityValue': 'LENS',
      'elements': [for (final s in _shapes().take(6)) s],
    });
    final d = FormDescription.fromDataForm(form);
    final back = FormDescription.fromJson(
        jsonDecode(jsonEncode(d.toJson())) as Map<String, dynamic>);
    expect((back.code, back.entityValue, back.elements.length), ('lensForm', 'LENS', 6));
    final again = back.toDataForm();
    for (var i = 0; i < form.elements.length; i++) {
      expect(_fields(again.elements[i]), _fields(form.elements[i]));
    }
  });

  test('a coded description (WG6 shape)', () {
    final form = FormDescription('cyConfig_element', elements: [
      ElementDescription(key: 'type', label: 'Type', type: DataFormElementType.select,
          renderer: 'elementType'),
      ElementDescription(key: 'visible', label: 'Visible', type: DataFormElementType.toggle),
    ]);
    final json = form.toJson();
    expect(json['v'], 2, reason: 'a form description is a tree since v2');
    expect(FormDescription.fromJson(json).elements.map((e) => (e.widget, e.renderer)),
        [('select', 'elementType'), ('toggle', null)]);
  });

  test('another version or an unknown type is refused', () {
    final json = ElementDescription(key: 'a', label: 'a', type: DataFormElementType.checkbox).toJson();
    expect(() => ElementDescription.fromJson({...json, 'v': 2}), throwsFormatException);
    expect(() => ElementDescription.fromJson({...json, 'type': 'hologram'}), throwsFormatException);
    expect(() => FormDescription.fromJson({'v': 0, 'elements': []}), throwsFormatException);
  });
}
