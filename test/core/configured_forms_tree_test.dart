// Forms read from their tree (renderables.md RN15.10, phase 3-4): the
// server's `dataForms.tree` and its flat `elements` give the same form
// descriptions, on all 18 forms of the demo (with its test configuration).
// The fixture test/fixtures/demo_forms.json is the demo's answer to the
// forms part of the configuration fragment, written by the demo test
// FormTreeTransportTest with -Dform.tree.fixture=<file>.
import 'dart:convert';
import 'dart:io';

import 'package:cyrodracs_frontend/core/configured_forms.dart';
import 'package:cyrodracs_frontend/core/description.dart';
import 'package:cyrodracs_frontend/core/models/app_config_node.dart';
import 'package:cyrodracs_frontend/core/models/data_form_element.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _fixture() =>
    (jsonDecode(File('test/fixtures/demo_forms.json').readAsStringSync()) as Map<String, dynamic>)['appConfig']
        as Map<String, dynamic>;

/// The same answer without the trees: what a server before 0.8.0 sends.
Map<String, dynamic> _withoutTrees(Map<String, dynamic> config) => {
      ...config,
      'dataForms': [
        for (final f in config['dataForms'] as List) {...(f as Map<String, dynamic>)}..remove('tree'),
      ],
    };

/// A description as JSON without the node ids the flat answer does not
/// carry (the fragment asks for none; the tree brings them).
Map<String, Object?> _comparable(FormDescription d) {
  final json = d.toJson();
  final content = (json['content'] as Map<String, Object?>);
  return {
    ...json,
    'content': {
      ...content,
      'children': [
        for (final e in content['children'] as List)
          {...(e as Map<String, Object?>)}
            ..remove('dataBindingNodeId')
            ..remove('entityProviderRefNodeId')
            ..remove('entityRendererRefNodeId'),
      ],
    },
  };
}

void main() {
  final config = _fixture();
  final fromTree = ConfiguredForms(AppConfigNode.fromJson(config));
  final fromList = ConfiguredForms(AppConfigNode.fromJson(_withoutTrees(config)));
  final codes = [for (final f in config['dataForms'] as List) (f as Map)['code'] as String];

  test('the fixture: 18 forms, each with its tree', () {
    expect(codes.length, 18);
    for (final f in config['dataForms'] as List) {
      expect(((f as Map)['tree'] as Map)['v'], 1, reason: f['code'] as String);
    }
  });

  test('every demo form: the tree gives the descriptions the flat list gives', () {
    var tables = 0;
    var fields = 0;
    for (final code in codes) {
      final tree = fromTree.form(code)!;
      final list = fromList.form(code)!;
      expect(_comparable(tree), _comparable(list), reason: code);
      expect(tree.content.layout.kind, FormLayoutDescription.formLayout, reason: code);
      expect(tree.content.code, '${code}_content');
      for (final e in tree.elements) {
        e.type == DataFormElementType.grid ? tables++ : fields++;
      }
    }
    expect((fields, tables), (92, 16), reason: "108 elements, 16 of them tables (renderables.md RN15.16, 3-2)");
  });

  test('the tree brings the node ids of binding, provider and renderer', () {
    final nationality = fromTree.form('contactForm')!.elements.firstWhere((e) => e.key == 'nationality');
    expect(nationality.dataBindingNodeId, isNotNull);
    expect(nationality.entityProviderRefNodeId, isNotNull);
    expect(nationality.entityRendererRefNodeId, isNotNull);
    expect(fromList.form('contactForm')!.elements.firstWhere((e) => e.key == 'nationality').dataBindingNodeId,
        isNull, reason: 'the flat answer carries none');
  });

  test('a table reads GRID, its columns, row form and its label', () {
    final addresses = fromTree.form('contactForm')!.elements.firstWhere((e) => e.key == 'addresses');
    expect(addresses.type, DataFormElementType.grid);
    expect(addresses.dataFormRef, 'addressForm');
    expect(addresses.tableColumns, isNotEmpty);
    expect(addresses.rowFormLabel, isNotNull);
  });

  test('a piece of a kind not drawn in forms yet is left out, as the flat list leaves it out', () {
    final forms = config['dataForms'] as List;
    final form = {...(forms.firstWhere((f) => (f as Map)['code'] == 'addressForm') as Map<String, dynamic>)};
    final tree = jsonDecode(jsonEncode(form['tree'])) as Map<String, dynamic>;
    final children = (tree['content'] as Map<String, dynamic>)['children'] as List;
    children.insert(1, {'kind': 'Badge', 'id': 1, 'code': 'aBadge', 'path': 'type'});
    form['tree'] = tree;
    final root = AppConfigNode.fromJson({...config, 'dataForms': [form]});
    final d = ConfiguredForms(root).form('addressForm')!;
    expect(d.elements.map((e) => e.key), isNot(contains('aBadge')));
    expect(d.elements.length, children.length - 1);
  });

  test('a tree of another version is not read as a tree: the flat list counts', () {
    final forms = config['dataForms'] as List;
    final form = {...(forms.firstWhere((f) => (f as Map)['code'] == 'addressForm') as Map<String, dynamic>)};
    form['tree'] = {...(form['tree'] as Map<String, dynamic>), 'v': 2, 'content': {'children': []}};
    final root = AppConfigNode.fromJson({...config, 'dataForms': [form]});
    expect(ConfiguredForms(root).form('addressForm')!.elements.length, (form['elements'] as List).length);
  });

  test('v2 JSON round trip; v1 JSON is read as one content slot with a FormLayout', () {
    final d = fromTree.form('contactForm')!;
    final json = jsonDecode(jsonEncode(d.toJson())) as Map<String, dynamic>;
    expect(json['v'], 2);
    expect((json['content'] as Map)['layout'], {'kind': 'FormLayout'});
    expect(FormDescription.fromJson(json).toJson(), d.toJson());
    final v1 = {
      'v': 1,
      'code': 'contactForm',
      'entityValue': d.entityValue,
      'elements': [for (final e in d.elements) e.toJson()],
    };
    final read = FormDescription.fromJson(v1);
    expect(read.content.layout.kind, FormLayoutDescription.formLayout);
    expect(read.content.code, 'contactForm_content');
    expect(read.toJson(), d.toJson());
  });
}
