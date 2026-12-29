// Loading a DataForm into descriptions (widgetLibrary.md WG2, WG12.3,
// phase WB4b1): ConfiguredForms maps a configuration tree's forms to
// form descriptions exactly as the app view built its DataForm before.
// The reference is that earlier code, kept here as the oracle.
import 'package:cyrodracs_frontend/core/configured_forms.dart';
import 'package:cyrodracs_frontend/core/description.dart';
import 'package:cyrodracs_frontend/core/models/app_config_node.dart';
import 'package:cyrodracs_frontend/core/models/data_form.dart';
import 'package:cyrodracs_frontend/core/models/data_form_element.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/events_app.dart';
import '../support/form_harness.dart';
import '../support/form_trees.dart';

/// The app view's `_buildDataFormByCode` before WB4b1, unchanged.
DataForm? _before(AppConfigNode root, String dataFormCode) {
  for (final child in root.children) {
    if (child.isCollection && child.label == 'dataForms') {
      for (final formNode in child.children) {
        if (formNode.label == dataFormCode) {
          final elements = <DataFormElement>[];
          for (final c in formNode.children) {
            if (c.isCollection && c.label == 'elements') {
              for (final elem in c.children) {
                final raw = elem.typeValue;
                final resolved = DataFormElement.resolveType(raw);
                final tableColumns = <GridTableColumn>[];
                for (final elemChild in elem.children) {
                  if (elemChild.isCollection && elemChild.label == 'tableColumns') {
                    for (final colNode in elemChild.children) {
                      tableColumns.add(GridTableColumn(
                        key: colNode.dataBinding ?? colNode.label,
                        header: colNode.viewNodeLabel ?? colNode.label,
                        entityRendererRef: colNode.entityRendererRef,
                      ));
                    }
                  }
                }
                elements.add(DataFormElement(
                  key: elem.label,
                  label: elem.label,
                  type: resolved.type,
                  unknownType: resolved.unknownType,
                  dataBinding: elem.dataBinding,
                  dataBindingNodeId: elem.dataBindingNodeId,
                  entityProviderRef: elem.entityProviderRef,
                  entityRendererRef: elem.entityRendererRef,
                  tableColumns: tableColumns,
                  reloadOnChangeOf: elem.reloadOnChangeOf,
                  mandatory: elem.mandatory,
                  editable: elem.editable,
                  editabilityExpressionRef: elem.editabilityExpressionRef,
                  bindingProblem: elem.bindingProblem,
                  options: elem.options,
                  parentReference: elem.parentReference,
                  dataFormRef: elem.dataFormRef,
                  allowAdd: elem.allowAdd,
                  rowFormLabel: elem.dataFormRef == null ? null
                      : (child.children.where((f) => f.label == elem.dataFormRef)
                              .map((f) => f.formLabel).firstOrNull ?? elem.dataFormRef),
                ));
              }
            }
          }
          return DataForm(code: formNode.label, entityValue: formNode.entityValue, elements: elements);
        }
      }
    }
  }
  return null;
}

/// The events app with more shapes: an unknown type, a rule, a broken
/// binding, a table whose row form has no label, options.
Map<String, dynamic> _config() {
  final config = eventsAppConfig();
  final forms = config['dataForms'] as List;
  final registration = forms[1] as Map<String, dynamic>;
  (registration['elements'] as List).addAll(<Map<String, dynamic>>[
    {...(registration['elements'] as List)[1] as Map<String, dynamic>, 'id': 204, 'code': 'weird', 'type': 'NO_SUCH_TYPE'},
    {...(registration['elements'] as List)[1] as Map<String, dynamic>,
      'id': 205, 'code': 'size', 'type': 'SELECT', 'options': ['S', 'M'], 'editable': false,
      'editabilityRule': {'id': 9, 'code': 'isOpen', 'expressionRef': 'isOpen'}},
    {...(registration['elements'] as List)[1] as Map<String, dynamic>,
      'id': 206, 'code': 'broken', 'bindingProblem': 'no attribute broken'},
  ]);
  forms.add({
    'id': 400,
    'code': 'noteForm',
    'entity': 'NOTE',
    'elements': [
      {
        ...(registration['elements'] as List)[1] as Map<String, dynamic>,
        'id': 401, 'code': 'children', 'type': 'GRID', 'dataBinding': null,
        'dataFormRef': 'registrationForm', 'allowAdd': false, 'editable': false,
      },
      {
        ...(registration['elements'] as List)[1] as Map<String, dynamic>,
        'id': 402, 'code': 'others', 'type': 'GRID', 'dataBinding': null, 'dataFormRef': 'noteForm',
      },
    ],
  });
  return config;
}

void main() {
  final root = AppConfigNode.fromJson(withFormTrees(_config()));

  test('every form: the description equals the DataForm built before, field for field', () {
    for (final code in ['eventForm', 'registrationForm', 'noteForm']) {
      final before = _before(root, code)!;
      final now = ConfiguredForms(root).form(code)!;
      expect(now.toJson(), FormDescription.fromDataForm(before).toJson(), reason: code);
    }
    final event = ConfiguredForms(root).form('eventForm')!;
    expect(event.elements.map((e) => e.key), ['series', 'description', 'venue', 'registrations']);
    expect(event.elements[3].rowFormLabel, 'Registration');
    expect(ConfiguredForms(root).form('noteForm')!.elements[1].rowFormLabel, 'noteForm',
        reason: 'a row form without a label: its code');
  });

  test('an unknown form: null; the configuration version', () {
    expect(ConfiguredForms(root).form('nope'), isNull);
    expect(ConfiguredForms(root).configVersion, root.configVersion);
  });

  test('the element rules equal those of DataFormElement', () {
    final shapes = [
      element('name', 'INPUT_STRING'),
      element('producer.country', 'INPUT_STRING', binding: 'producer.country'),
      element('serial', 'INPUT_STRING', editable: false),
      element('year', 'YEAR_PICKER', editable: false, editabilityRule: 'isOld'),
      element('broken', 'INPUT_STRING', bindingProblem: 'no attribute broken'),
      element('weird', 'NO_SUCH_TYPE'),
      {...element('rows', 'GRID'), 'dataBinding': null},
      {...element('rows', 'GRID'), 'editable': false},
      {...element('x', 'INPUT_STRING'), 'dataBinding': ''},
    ];
    for (final json in shapes) {
      final e = DataFormElement.fromJson(json);
      final d = ElementDescription.fromDataFormElement(e);
      expect((d.bindingPath, d.isWritable, d.isReadOnlyGrid), (e.bindingPath, e.isWritable, e.isReadOnlyGrid),
          reason: '${json['key']}');
    }
    for (final entity in [null, '', 'EVENT']) {
      final f = DataForm(code: 'f', entityValue: entity, elements: const []);
      expect(FormDescription.fromDataForm(f).hasEntity, f.hasEntity);
    }
  });
}
