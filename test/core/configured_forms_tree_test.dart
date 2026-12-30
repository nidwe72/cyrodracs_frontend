// Forms read from their tree (renderables.md RN15.10, phases 3-4 and
// RFLAT), on all 19 forms of the demo (with its test configuration): the
// form descriptions and the configuration editor's nodes of the Inputs and
// Tables both come from `dataForms.tree`, the only shape since 0.9.0 (the
// flat `elements` are gone) and agree field for field.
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

void main() {
  final config = _fixture();
  final fromTree = ConfiguredForms(AppConfigNode.fromJson(config));
  final root = AppConfigNode.fromJson(config);
  final codes = [for (final f in config['dataForms'] as List) (f as Map)['code'] as String];

  test('the fixture: 24 forms, each with its tree', () {
    // 18 until phase 3-7 (the test form tActions), 19 until 3-8 (tTableSlots), 20 until 3-10 (tPhones, tFormRefs),
    // 22 until 3-11 (newEventWizard, tContactWizard)
    expect(codes.length, 24);
    for (final f in config['dataForms'] as List) {
      expect(((f as Map)['tree'] as Map)['v'], 1, reason: f['code'] as String);
    }
  });

  test('the fixture has no flat element list any more', () {
    for (final f in config['dataForms'] as List) {
      expect((f as Map).containsKey('elements'), isFalse, reason: f['code'] as String);
    }
  });

  test('every demo form: the descriptions and the editor nodes come from the same tree', () {
    var tables = 0;
    var fields = 0;
    final forms = root.children.firstWhere((c) => c.isCollection && c.label == 'dataForms');
    for (final code in codes) {
      final tree = fromTree.form(code)!;
      expect(tree.content.layout.kind, FormLayoutDescription.formLayout, reason: code);
      expect(tree.content.code, '${code}_content');
      final formNode = forms.children.firstWhere((f) => f.label == code);
      final nodes = formNode.children.firstWhere((c) => c.isCollection && c.label == 'elements').children;
      expect(nodes.map((n) => n.label).toList(), tree.elements.map((e) => e.key).toList(), reason: code);
      for (var i = 0; i < nodes.length; i++) {
        final n = nodes[i];
        final e = tree.elements[i];
        final where = '$code.${e.key}';
        expect(DataFormElement.resolveType(n.typeValue).type, e.type, reason: where);
        expect(n.dataBinding, e.dataBinding, reason: where);
        expect(n.dataBindingNodeId, e.dataBindingNodeId, reason: where);
        expect(n.entityProviderRef, e.entityProviderRef, reason: where);
        expect(n.entityProviderRefNodeId, e.entityProviderRefNodeId, reason: where);
        expect(n.entityRendererRef, e.entityRendererRef, reason: where);
        expect(n.mandatory, e.mandatory, reason: where);
        expect(n.editable, e.editable, reason: where);
        expect(n.options, e.options, reason: where);
        expect(n.reloadOnChangeOf, e.reloadOnChangeOf, reason: where);
        expect(n.dataFormRef, e.dataFormRef, reason: where);
        expect(n.parentReference, e.parentReference, reason: where);
        expect(n.allowAdd, e.allowAdd, reason: where);
        expect(n.editabilityExpressionRef, e.editabilityExpressionRef, reason: where);
        expect(n.inputLabel ?? n.label, e.label, reason: '$where: the label, else the code');
        if (e.type == DataFormElementType.grid) {
          tables++;
          final columns = n.children.firstWhere((c) => c.label == 'tableColumns').children;
          expect(columns.map((c) => c.dataBinding ?? c.label).toList(), e.tableColumns.map((c) => c.key).toList(),
              reason: where);
          expect(columns.every((c) => c.id != null), isTrue, reason: where);
        } else {
          fields++;
          expect(n.typeNodeId, isNotNull, reason: '$where: the editor row by its node id');
        }
      }
    }
    // 108 until V0076 (phase 3-6): contactOverviewForm's five display elements are pieces; tActions' Input since 3-7;
    // tTableSlots' Input and Table since 3-8; since 3-10 contactForm.phones is a FormRef (not an element of the
    // description, its own node), tPhones brings a Table and an Input, tFormRefs two Inputs; since 3-11
    // newEventWizard eleven Inputs in its steps and tContactWizard two (its FormRef is its own node); since RIMG
    // contactForm's Input picture (its Image avatar is a piece)
    expect((fields, tables), (106, 17), reason: "109 elements, 17 of them tables (renderables.md RN15.16, 3-2)");
  });

  // phase 3-7 (renderables.md RN15.16 "3-7 built", P97 A): the actions slot the
  // server fills from the flags, and an Action stored in the content
  test('every demo form has its Save only; tActions has Save and Delete and a stored Action', () {
    for (final code in codes) {
      final form = fromTree.form(code)!;
      final actions = [for (final a in form.actions) '${a.key} ${a.type} ${a.styleOrDefault} ${a.framework}'];
      expect(actions, [
        '${code}_save SAVE PRIMARY true',
        if (code == 'tActions') 'tActions_delete DELETE DESTRUCTIVE true',
      ], reason: code);
    }
    final box = fromTree.form('tActions')!.content.nodes[1] as PieceDescription;
    expect(box.kind, 'Box');
    expect(box.holdsFields, isTrue);
    final stored = box.children.single as ActionDescription;
    expect((stored.key, stored.type, stored.label, stored.style, stored.framework),
        ('tActionsSaveAgain', 'SAVE', 'Save the address', 'NORMAL', false));
    // the description keeps the actions as JSON (v2)
    final again = FormDescription.fromJson(fromTree.form('tActions')!.toJson());
    expect(again.actions.map((a) => a.key), ['tActions_save', 'tActions_delete']);
    expect(((again.content.nodes[1] as PieceDescription).children.single as ActionDescription).label, 'Save the address');
  });

  test('a description without actions has the one Save, as before 3-7', () {
    final v1 = FormDescription('f', elements: const []);
    expect(v1.actions.single.key, 'f_save');
    expect(FormDescription.fromJson({'v': 2, 'code': 'g', 'content': {'children': []}}).actions.single.type, 'SAVE');
  });

  // phase 3-8 (renderables.md RN15.16 "3-8 built"): a table's slots
  test('a table reads its actions slots and its title, empty and footer slots', () {
    String row(ActionDescription a) => '${a.key} ${a.type} ${a.framework}';
    final slots = fromTree.form('tTableSlots')!.elements.firstWhere((e) => e.key == 'tSlotsAddresses');
    expect(slots.tableActions!.map(row), ['tSlotsAddresses_add ADD true', 'tSlotsAddAnother ADD false']);
    expect(slots.tableActions![1].label, 'Add an address');
    expect(slots.tableRowActions!.map(row), ['tSlotsAddresses_edit EDIT true', 'tSlotsOpen EDIT false'],
        reason: 'the flag Delete is off');
    expect([slots.tableTitle!.key, slots.tableEmpty!.key, slots.tableFooter!.key],
        ['tSlotsAddresses_title', 'tSlotsAddresses_empty', 'tSlotsAddresses_footer']);
    expect(slots.tableSlots.map((p) => p.kind), ['TableTitle', 'TableEmpty', 'TableFooter']);
    final again = ElementDescription.fromJson(slots.toJson());
    expect(again.tableRowActions!.map(row), slots.tableRowActions!.map(row));
    expect(again.tableFooter!.key, 'tSlotsAddresses_footer');

    final contact = fromTree.form('contactForm')!.elements;
    final addresses = contact.firstWhere((e) => e.key == 'addresses');
    expect(addresses.tableActions!.map(row), ['addresses_add ADD true']);
    expect(addresses.tableRowActions!.map(row), ['addresses_edit EDIT true', 'addresses_delete DELETE true']);
    expect(addresses.tableTitle, isNull);
    expect(contact.firstWhere((e) => e.key == 'members').tableActions, isEmpty, reason: 'the flag Add is off');
    expect(contact.firstWhere((e) => e.key == 'registrations').tableRowActions, isEmpty, reason: 'read-only');
  });

  test('the tree brings the node ids of binding, provider and renderer', () {
    final nationality = fromTree.form('contactForm')!.elements.firstWhere((e) => e.key == 'nationality');
    expect(nationality.dataBindingNodeId, isNotNull);
    expect(nationality.entityProviderRefNodeId, isNotNull);
    expect(nationality.entityRendererRefNodeId, isNotNull);
  });

  test('a table reads GRID, its columns, row form and its label', () {
    final addresses = fromTree.form('contactForm')!.elements.firstWhere((e) => e.key == 'addresses');
    expect(addresses.type, DataFormElementType.grid);
    expect(addresses.dataFormRef, 'addressForm');
    expect(addresses.tableColumns, isNotEmpty);
    expect(addresses.rowFormLabel, isNotNull);
  });

  test('an Input shows its label, else its code (formDesigner.md DS4.5, FD31 B)', () {
    final forms = config['dataForms'] as List;
    final form = {...(forms.firstWhere((f) => (f as Map)['code'] == 'addressForm') as Map<String, dynamic>)};
    final tree = jsonDecode(jsonEncode(form['tree'])) as Map<String, dynamic>;
    final children = (tree['content'] as Map<String, dynamic>)['children'] as List;
    final street = children.firstWhere((c) => (c as Map)['code'] == 'street') as Map<String, dynamic>;
    expect(street.containsKey('label'), isFalse, reason: 'the demo stores no labels yet');
    street['label'] = 'Street and number';
    (street['ids'] as Map)['label'] = 4711;
    form['tree'] = tree;
    final root = AppConfigNode.fromJson({...config, 'dataForms': [form]});
    final d = ConfiguredForms(root).form('addressForm')!;
    expect(d.elements.firstWhere((e) => e.key == 'street').label, 'Street and number');
    expect(d.elements.firstWhere((e) => e.key == 'city').label, 'city');
    final node = root.children
        .firstWhere((c) => c.isCollection && c.label == 'dataForms')
        .children
        .single
        .children
        .firstWhere((c) => c.label == 'elements')
        .children
        .firstWhere((n) => n.label == 'street');
    expect((node.inputLabel, node.inputLabelNodeId), ('Street and number', 4711));
  });

  test('a renderer piece is read as a piece, not as a field (phase 3-6)', () {
    final forms = config['dataForms'] as List;
    final form = {...(forms.firstWhere((f) => (f as Map)['code'] == 'addressForm') as Map<String, dynamic>)};
    final tree = jsonDecode(jsonEncode(form['tree'])) as Map<String, dynamic>;
    final children = (tree['content'] as Map<String, dynamic>)['children'] as List;
    children.insert(1, {
      'kind': 'Badge', 'id': 1, 'code': 'aBadge', 'path': 'type', 'tone': 'PRIMARY',
      'hints': {'kind': 'LayoutHints', 'label': 'Type'}, 'autoReloadOnChangeOf': ['type'],
    });
    children.insert(2, {'kind': 'Literal', 'id': 2, 'value': 'no code: left out'});
    form['tree'] = tree;
    final root = AppConfigNode.fromJson({...config, 'dataForms': [form]});
    final d = ConfiguredForms(root).form('addressForm')!;
    expect(d.elements.map((e) => e.key), isNot(contains('aBadge')));
    expect(d.elements.length, children.length - 2);
    final badge = d.content.nodes[1] as PieceDescription;
    expect((badge.kind, badge.key, badge.hintLabel, badge.tone, badge.holdsFields),
        ('Badge', 'aBadge', 'Type', 'PRIMARY', false));
    expect(badge.reloadOnChangeOf, ['type']);
    expect(d.content.nodes.length, children.length - 1);
  });

  test('a Group that holds fields is a container: its fields are the form\'s fields', () {
    final forms = config['dataForms'] as List;
    final form = {...(forms.firstWhere((f) => (f as Map)['code'] == 'addressForm') as Map<String, dynamic>)};
    final tree = jsonDecode(jsonEncode(form['tree'])) as Map<String, dynamic>;
    final children = (tree['content'] as Map<String, dynamic>)['children'] as List;
    final moved = children.removeAt(0) as Map<String, dynamic>;
    children.insert(0, {
      'kind': 'Group', 'id': 5, 'code': 'where', 'frame': 'line', 'holdsFields': true,
      'reloadOnChangeOf': ['city'], 'autoReloadOnChangeOf': ['street'],
      'content': {'kind': 'GroupContent', 'code': 'where_content', 'layout': {'kind': 'GridLayout', 'columns': 3},
        'children': [moved]},
    });
    form['tree'] = tree;
    final root = AppConfigNode.fromJson({...config, 'dataForms': [form]});
    final d = ConfiguredForms(root).form('addressForm')!;
    expect(d.elements.first.key, moved['code'], reason: 'the field inside the Group stays a field, in tree order');
    final group = d.content.nodes.first as PieceDescription;
    expect((group.frame, group.layout.kind, group.layout.columns), ('line', 'GridLayout', 3));
    expect(group.reloadOnChangeOf, ['city', 'street']);
    expect(group.elements.map((e) => e.key), [moved['code']]);
    final json = jsonDecode(jsonEncode(d.toJson())) as Map<String, dynamic>;
    expect(FormDescription.fromJson(json).toJson(), d.toJson(), reason: 'the nodes travel in v2 JSON');
  });

  test('a tree of another version is not read: the form has no fields', () {
    final forms = config['dataForms'] as List;
    final form = {...(forms.firstWhere((f) => (f as Map)['code'] == 'addressForm') as Map<String, dynamic>)};
    form['tree'] = {...(form['tree'] as Map<String, dynamic>), 'v': 2, 'content': {'children': []}};
    final root = AppConfigNode.fromJson({...config, 'dataForms': [form]});
    expect(ConfiguredForms(root).form('addressForm')!.elements, isEmpty);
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
    // v1 has the fields only (contactForm's tabs and its height are v2, phase 3-9)
    expect([for (final e in read.elements) e.toJson()], [for (final e in d.elements) e.toJson()]);
    expect(read.content.hasPieces, isFalse);
  });
}
