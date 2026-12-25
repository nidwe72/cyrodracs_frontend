// The tree builder for the flat node lists of the backend (library gap B3,
// `appConfig.md` AC1): views and filter nodes of any depth, here 7 levels,
// in the menu's and the Admin config tree's model (AppConfigNode).

import 'package:flutter_test/flutter_test.dart';

import 'package:cyrodracs_frontend/core/models/app_config_node.dart';
import 'package:cyrodracs_frontend/core/models/flat_tree.dart';

/// Seven nested groups g1 › … › g7 with a list on level 8, plus a second top-level list.
List<Map<String, dynamic>> _viewNodes() => [
      for (var level = 1; level <= 7; level++)
        {
          'id': 100 + level,
          'parentId': level == 1 ? null : 100 + level - 1,
          'code': 'g$level',
          'type': 'GROUP',
          'label': 'Level $level',
          'tableColumns': [],
        },
      {
        'id': 120, 'parentId': 107, 'code': 'deepList', 'type': 'ENTITY_LIST', 'label': 'Deep list',
        'entityProviderRef': 'all',
        'tableColumns': [
          {'id': 121, 'code': 'col_name', 'key': 'name', 'header': 'Name'},
        ],
      },
      {'id': 130, 'parentId': null, 'code': 'top', 'type': 'ENTITY_LIST', 'label': 'Top', 'tableColumns': []},
    ];

/// An AND group with OR groups nested 6 deep below it; the deepest holds one condition.
List<Map<String, dynamic>> _filterNodes() => [
      for (var level = 1; level <= 6; level++)
        {
          'id': 200 + level,
          'parentId': level == 1 ? null : 200 + level - 1,
          'code': 'f$level',
          'type': level == 1 ? 'AND_GROUP' : 'OR_GROUP',
          'values': [],
        },
      {
        'id': 210, 'parentId': 206, 'code': 'nameIsX', 'type': 'CONDITION', 'field': 'name',
        'operator': 'EQUALS', 'value': 'X', 'values': [],
      },
    ];

AppConfigNode _child(AppConfigNode node, String label) =>
    node.children.firstWhere((c) => c.label == label);

void main() {
  group('nestByParent', () {
    test('builds the tree of any depth, children in list order', () {
      final roots = nestByParent(_viewNodes());
      expect(roots.map((r) => r['code']), ['g1', 'top']);
      var node = roots.first;
      for (var level = 2; level <= 7; level++) {
        final children = node['children'] as List;
        expect(children.length, 1, reason: 'level $level');
        node = children.single as Map<String, dynamic>;
        expect(node['code'], 'g$level');
      }
      expect((node['children'] as List).map((c) => c['code']), ['deepList']);
    });

    test('a node whose parent is not in the list is a top-level node', () {
      final roots = nestByParent([
        {'id': 1, 'parentId': 99, 'code': 'orphan'},
        {'id': 2, 'parentId': 1, 'code': 'child'},
      ]);
      expect(roots.map((r) => r['code']), ['orphan']);
      expect((roots.single['children'] as List).single['code'], 'child');
    });

    test('the input maps are not changed', () {
      final flat = _viewNodes();
      nestByParent(flat);
      expect(flat.first.containsKey('children'), isFalse);
    });
  });

  group('AppConfigNode.fromJson with flat lists', () {
    late AppConfigNode root;

    setUp(() {
      root = AppConfigNode.fromJson({
        'id': 1,
        'code': 'default',
        'dataForms': [],
        'entityProviders': [
          {'id': 50, 'code': 'all', 'entityType': 'CONTACT', 'sortFields': [], 'filterNodes': _filterNodes()},
          {'id': 51, 'code': 'unfiltered', 'entityType': 'CONTACT', 'sortFields': [], 'filterNodes': []},
        ],
        'entityRenderers': [],
        'viewNodes': _viewNodes(),
        'expressions': [],
      });
    });

    test('the view tree keeps all 7 levels and the list on level 8', () {
      final viewTree = _child(root, 'viewTree');
      expect(viewTree.children.map((c) => c.label), ['g1', 'top']);
      var node = viewTree.children.first;
      for (var level = 2; level <= 7; level++) {
        node = _child(node, 'children').children.single;
        expect(node.label, 'g$level');
        expect(node.viewNodeLabel, 'Level $level');
      }
      final deep = _child(node, 'children').children.single;
      expect(deep.label, 'deepList');
      expect(deep.typeValue, 'ENTITY_LIST');
      expect(deep.entityProviderRef, 'all');
      expect(_child(deep, 'tableColumns').children.single.dataBinding, 'name');
    });

    test('a provider\'s filter keeps all 6 group levels and the condition', () {
      final provider = _child(_child(root, 'entityProviders'), 'all');
      final filter = _child(provider, 'filter');
      var node = filter.children.single;
      expect(node.label, 'f1');
      for (var level = 2; level <= 6; level++) {
        node = _child(node, 'children').children.single;
        expect(node.label, 'f$level');
      }
      final condition = _child(node, 'children').children.single;
      expect(condition.label, 'nameIsX');
      // an empty list: no filter node
      expect(_child(_child(_child(root, 'entityProviders'), 'unfiltered'), 'filter').children, isEmpty);
    });

    test('the nested fields of an older backend still work', () {
      final old = AppConfigNode.fromJson({
        'id': 1, 'code': 'default', 'dataForms': [], 'entityRenderers': [], 'expressions': [],
        'entityProviders': [
          {'id': 50, 'code': 'all', 'entityType': 'CONTACT', 'sortFields': [],
            'filter': {'id': 201, 'code': 'f1', 'type': 'AND_GROUP', 'values': [], 'children': []}},
        ],
        'viewTree': [
          {'id': 101, 'code': 'g1', 'type': 'GROUP', 'tableColumns': [], 'children': [
            {'id': 102, 'code': 'g2', 'type': 'GROUP', 'tableColumns': [], 'children': []},
          ]},
        ],
      });
      expect(_child(_child(_child(old, 'viewTree'), 'g1'), 'children').children.single.label, 'g2');
      expect(_child(_child(_child(old, 'entityProviders'), 'all'), 'filter').children.single.label, 'f1');
    });
  });
}
