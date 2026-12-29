// The two list sources of the core (widgetLibrary.md WG5.3, phase WB2):
// a configured element asks by element (ElementCandidates), only a coded
// element that names a renderer asks by name (ProviderList). The unit test
// the spec asks for: no configured element uses ProviderList.
import 'dart:convert';

import 'package:cyrodracs_frontend/core/configured_forms.dart';
import 'package:cyrodracs_frontend/core/description.dart';
import 'package:cyrodracs_frontend/core/list_source.dart';
import 'package:cyrodracs_frontend/core/models/app_config_node.dart';
import 'package:cyrodracs_frontend/core/models/data_form_element.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/events_app.dart';
import '../support/form_trees.dart';

void main() {
  test('no configured element uses ProviderList', () {
    // Every element type, each with a provider and a renderer, in a configuration
    final config = eventsAppConfig();
    final forms = config['dataForms'] as List;
    final template = ((forms[0] as Map)['elements'] as List)[0] as Map<String, dynamic>;
    forms.add({
      'id': 900,
      'code': 'allTypes',
      'entity': 'EVENT',
      'elements': [
        for (final (i, t) in _wireTypes.indexed)
          {
            ...template,
            'id': 901 + i,
            'code': 'e$i',
            'type': t,
            'entityProviderRef': 'cy:elementTypes',
            'entityRendererRef': 'elementType',
          },
      ],
    });
    final root = AppConfigNode.fromJson(withFormTrees(config));
    var selects = 0;
    for (final code in ['eventForm', 'registrationForm', 'allTypes']) {
      for (final e in ConfiguredForms(root).form(code)!.elements) {
        final source = e.listSource(code);
        expect(source, isNot(isA<ProviderList>()), reason: '$code.${e.key}');
        expect(e.renderer, isNull, reason: 'v1: a configured element keeps its renderer in entityRendererRef');
        if (source != null) {
          expect(source, ElementCandidates(code, e.key));
          selects++;
        }
      }
    }
    expect(selects, 3 + _wireTypes.length, reason: 'series, venue, event and every element of allTypes');

    // The same through a DataFormElement (the app's other path) and a JSON round trip
    for (final type in DataFormElementType.values) {
      final element = DataFormElement(
          key: 'k', label: 'k', type: type, entityProviderRef: 'allSeries', entityRendererRef: 'seriesCaption');
      final d = ElementDescription.fromDataFormElement(element);
      final back = ElementDescription.fromJson(jsonDecode(jsonEncode(d.toJson())) as Map<String, dynamic>);
      expect(d.listSource('f'), const ElementCandidates('f', 'k'), reason: type.name);
      expect(back.listSource('f'), const ElementCandidates('f', 'k'), reason: type.name);
    }
  });

  test('without a provider there is no list', () {
    final e = ElementDescription(key: 'name', label: 'Name', type: DataFormElementType.inputString);
    expect(e.listSource('f'), isNull);
    final empty = ElementDescription(
        key: 's', label: 'S', type: DataFormElementType.entitySelect, entityProviderRef: '');
    expect(empty.listSource('f'), isNull);
  });

  test('a coded element that names a renderer asks its list by name', () {
    final coded = ElementDescription(
        key: 'type',
        label: 'Type',
        type: DataFormElementType.select,
        entityProviderRef: 'cy:elementTypes',
        renderer: 'elementType');
    final source = coded.listSource('cyConfig_element');
    expect(source, const ProviderList('cy:elementTypes', 'elementType'));
    expect((source as ProviderList).isBuiltIn, isTrue);
    expect(const ProviderList('allSeries', 'seriesCaption').isBuiltIn, isFalse);
    expect(ProviderList.reservedPrefix, 'cy:');

    final back = ElementDescription.fromJson(jsonDecode(jsonEncode(coded.toJson())) as Map<String, dynamic>);
    expect(back.listSource('cyConfig_element'), source, reason: 'the description keeps it');
  });

  test('the page limits of the list query', () {
    expect(ListQuery.defaultPageSize, 25);
    expect(ListQuery.maxPageSize, 50, reason: 'the server caps a page at 50 (ProviderListService)');
  });
}

/// The element types as the configuration names them.
const _wireTypes = [
  'INPUT_STRING', 'INPUT_NUMBER', 'INPUT_EMAIL', 'INPUT_PASSWORD', 'TEXTAREA', 'SELECT',
  'MULTI_SELECT', 'CHECKBOX_GROUP', 'RADIO_GROUP', 'CHECKBOX', 'TOGGLE', 'DATE_PICKER',
  'TIME_PICKER', 'DATE_TIME_PICKER', 'DATE_RANGE_PICKER', 'SLIDER', 'RATING',
  'DATE_PICKER__YEAR_MONTH', 'YEAR_PICKER', 'ENTITY_SELECT', 'GRID',
];
