// Unit tests for AppConfigNode.fromJson: the parser that turns the backend's
// `appConfig` GraphQL response into the config tree the app renders from.
//
// The fixture is the real `cameraProducer` form as returned by the backend
// (captured 2026-12-11 from the dev DB), trimmed to the dataForms part.

import 'package:flutter_test/flutter_test.dart';

import 'package:cyrodracs_frontend/models/app_config_node.dart';

Map<String, dynamic> _cameraProducerConfig() => {
      'id': 1,
      'code': 'default',
      'dataForms': [
        {
          'id': 12,
          'code': 'cameraProducer',
          'entity': 'CAMERA_PRODUCER',
          'elements': [
            {
              'id': 14,
              'code': 'name',
              'type': 'INPUT_STRING',
              'dataBinding': 'name',
              'mandatory': false,
              'reloadOnChangeOf': [],
              'visibilityRule': null,
              'tableColumns': [],
              'addAction': null,
            },
            {
              'id': 16,
              'code': 'foundationYear',
              'type': 'DATE_PICKER__YEAR_MONTH',
              'dataBinding': 'foundationYear',
              'mandatory': false,
              'reloadOnChangeOf': [],
              'visibilityRule': null,
              'tableColumns': [],
              'addAction': null,
            },
            {
              'id': 156,
              'code': 'lensMountMappings',
              'type': 'GRID',
              'dataBinding': null,
              'entityProviderRef': 'mountsForCurrentProducer',
              'mandatory': false,
              'reloadOnChangeOf': [],
              'visibilityRule': null,
              'tableColumns': [
                {
                  'id': 159,
                  'code': 'col_mount',
                  'key': 'cameraLensMount',
                  'header': 'Lens Mount',
                  'entityRendererRef': 'lensMountCaption',
                  'restrictByVisibleRows': true,
                },
                {
                  'id': 163,
                  'code': 'col_inventor',
                  'key': 'cameraLensMount.producer',
                  'header': 'Inventor',
                  'entityRendererRef': 'producerCaption',
                  'restrictByVisibleRows': true,
                },
                {
                  'id': 313,
                  'code': 'col_comment',
                  'key': 'comment',
                  'header': 'Comment',
                  'entityRendererRef': null,
                  'restrictByVisibleRows': true,
                },
              ],
              'addAction': {
                'id': 224,
                'code': 'addLensMountMapping',
                'targetDataFormRef': 'lensMountMappingForm',
                'childLabel': 'LensMount Assignment',
                'contextBindings': [
                  {
                    'id': 227,
                    'code': 'cameraProducerBinding',
                    'target': 'cameraProducer',
                    'source': 'ENTITY',
                  },
                ],
              },
            },
          ],
        },
      ],
    };

AppConfigNode _child(AppConfigNode node, String label) =>
    node.children.firstWhere((c) => c.label == label);

void main() {
  group('AppConfigNode.fromJson', () {
    late AppConfigNode root;
    late AppConfigNode form;

    setUp(() {
      root = AppConfigNode.fromJson(_cameraProducerConfig());
      form = _child(_child(root, 'dataForms'), 'cameraProducer');
    });

    test('root is the AppConfig with one collection per config area', () {
      expect(root.label, 'default');
      expect(root.typeCode, 'AppConfig');
      expect(root.children.map((c) => c.label), [
        'dataForms',
        'entityProviders',
        'entityRenderers',
        'viewTree',
        'expressions',
      ]);
      expect(root.children.every((c) => c.isCollection), isTrue);
    });

    test('form carries its entity type and elements in config order', () {
      expect(form.typeCode, 'DataForm');
      expect(form.entityValue, 'CAMERA_PRODUCER');
      final elements = _child(form, 'elements');
      expect(elements.isCollection, isTrue);
      expect(elements.children.map((e) => e.label),
          ['name', 'foundationYear', 'lensMountMappings']);
    });

    test('element keeps backend type value and data binding', () {
      final foundationYear =
          _child(_child(form, 'elements'), 'foundationYear');
      expect(foundationYear.typeCode, 'DataFormElement');
      expect(foundationYear.typeValue, 'DATE_PICKER__YEAR_MONTH');
      expect(foundationYear.dataBinding, 'foundationYear');
    });

    test('GRID element gets its table columns and add action', () {
      final grid = _child(_child(form, 'elements'), 'lensMountMappings');
      expect(grid.typeValue, 'GRID');
      expect(grid.entityProviderRef, 'mountsForCurrentProducer');

      final columns = _child(grid, 'tableColumns');
      expect(columns.isCollection, isTrue);
      expect(columns.children.map((c) => c.dataBinding),
          ['cameraLensMount', 'cameraLensMount.producer', 'comment']);
      expect(columns.children.first.viewNodeLabel, 'Lens Mount');
      expect(columns.children.first.entityRendererRef, 'lensMountCaption');

      final addAction = _child(grid, 'addLensMountMapping');
      expect(addAction.typeCode, 'AddAction');
      final target =
          addAction.children.firstWhere((c) => c.typeCode == 'AddActionTarget');
      expect(target.label, 'lensMountMappingForm');
      final binding = _child(addAction, 'contextBindings').children.single;
      expect(
          binding.children.map((c) => '${c.typeCode}=${c.label}'),
          ['ContextBindingTarget=cameraProducer', 'ContextBindingSource=ENTITY']);
    });

    test('non-GRID element without columns gets no tableColumns collection', () {
      final name = _child(_child(form, 'elements'), 'name');
      expect(name.children, isEmpty);
    });
  });
}
