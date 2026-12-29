// Loading a DataForm (widgetLibrary.md WG2: layer 3 → layer 2): the forms
// of a configuration tree as form descriptions (WG12.3, v2: a tree). The
// renderer draws only descriptions; the app's data source fetches the tree
// (EntityFormDataSource.loadForms, lib/basic/entity_form_data_source.dart)
// and reads its forms here.
//
// Since 0.8.0 a form is read from its tree (`dataForms.tree`,
// renderables.md RN15.9, RN15.10; phase 3-4): Form → content slot →
// FormLayout → input fields (kind DataFormElement) and tables (kind Table,
// type GRID), in tree order; pieces of other kinds are not drawn in forms
// yet (renderables.md RN15.3) and are left out, as the server's flat list
// leaves them out. A form without a tree (a server before 0.8.0, a test
// fixture) is read from its flat `elements` as before. Both give the same
// descriptions (the library test configured_forms_tree_test on the demo's
// forms); the tree also brings the node ids of the provider and renderer.
//
// The mapping is the one the app view used before (WB4b1): key and label
// are the element's code, its type resolved by
// [DataFormElement.resolveType] (an unknown type becomes a placeholder),
// the table columns from its `tableColumns` collection, and a table's
// [ElementDescription.rowFormLabel] the label of the form its rows open
// in (else that form's code). Width, line break, min/max and rows are not
// read from the tree (their defaults), as before.

import 'description.dart';
import 'models/app_config_node.dart';
import 'models/data_form_element.dart';

/// The forms of one configuration tree ([root], the answer of the
/// configuration query).
class ConfiguredForms {
  /// Creates the forms of the configuration tree [root].
  ConfiguredForms(this.root);

  /// The root node of the configuration tree.
  final AppConfigNode root;

  /// The version of the configuration the forms come from.
  String? get configVersion => root.configVersion;

  /// The description of form [dataFormCode], or null when the
  /// configuration has no such form.
  FormDescription? form(String dataFormCode) {
    for (final child in root.children) {
      if (child.isCollection && child.label == 'dataForms') {
        for (final formNode in child.children) {
          if (formNode.label == dataFormCode) return _describe(child, formNode);
        }
      }
    }
    return null;
  }

  /// [formNode], one of the [forms] collection's children: from its tree
  /// when the server sent one, else from its flat elements (v1).
  static FormDescription _describe(AppConfigNode forms, AppConfigNode formNode) {
    final tree = formNode.formTree;
    if (tree != null && tree['v'] == 1 && tree['kind'] == 'DataForm') return _fromTree(forms, formNode, tree);
    final elements = <ElementDescription>[];
    for (final c in formNode.children) {
      if (c.isCollection && c.label == 'elements') {
        for (final elem in c.children) {
          elements.add(_element(forms, elem));
        }
      }
    }
    return FormDescription(formNode.label, entityValue: formNode.entityValue, elements: elements);
  }

  static ElementDescription _element(AppConfigNode forms, AppConfigNode elem) {
    final resolved = DataFormElement.resolveType(elem.typeValue);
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
    return ElementDescription(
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
      tone: elem.toneValue,
      rowFormLabel: elem.dataFormRef == null
          ? null
          : (forms.children.where((f) => f.label == elem.dataFormRef).map((f) => f.formLabel).firstOrNull ??
              elem.dataFormRef),
    );
  }

  /// The kind of an input field in the server's tree (its type code).
  static const _inputKind = 'DataFormElement';
  /// The kind of a table in the server's tree.
  static const _tableKind = 'Table';

  /// [formNode] read from its [tree] (`dataForms.tree`, version 1).
  static FormDescription _fromTree(AppConfigNode forms, AppConfigNode formNode, Map<String, dynamic> tree) {
    final content = tree['content'];
    final slot = content is Map ? content.cast<String, dynamic>() : const <String, dynamic>{};
    final elements = <ElementDescription>[];
    for (final child in (slot['children'] as List?) ?? const []) {
      if (child is! Map) continue;
      final node = child.cast<String, dynamic>();
      final kind = node['kind'];
      if (kind == _inputKind || kind == _tableKind) elements.add(_piece(forms, node, table: kind == _tableKind));
    }
    final code = tree['code'] as String? ?? formNode.label;
    return FormDescription.tree(
      code,
      entityValue: tree['entity'] as String?,
      content: FormContentDescription(
        code: slot['code'] as String? ?? '${code}_content',
        layout: FormLayoutDescription.fromJson(slot['layout']),
        children: elements,
      ),
    );
  }

  /// One input field or table of the tree as an element description, field
  /// for field as [_element] reads the flat element.
  static ElementDescription _piece(AppConfigNode forms, Map<String, dynamic> n, {required bool table}) {
    final ids = n['ids'] is Map ? (n['ids'] as Map).cast<String, dynamic>() : const <String, dynamic>{};
    int? id(String property) => (ids[property] as num?)?.toInt();
    List<String> strings(Object? list) => [...?(list as List?)?.cast<String>()];
    final code = n['code'] as String? ?? '';
    final resolved = DataFormElement.resolveType(table ? 'GRID' : n['editor'] as String?);
    final rule = n['editabilityRule'];
    final dataFormRef = n['dataFormRef'] as String?;
    return ElementDescription(
      key: code,
      label: code,
      type: resolved.type,
      unknownType: resolved.unknownType,
      dataBinding: n['binding'] as String?,
      dataBindingNodeId: id('binding'),
      entityProviderRef: n['entityProviderRef'] as String?,
      entityProviderRefNodeId: id('entityProviderRef'),
      entityRendererRef: n['entityRendererRef'] as String?,
      entityRendererRefNodeId: id('entityRendererRef'),
      tableColumns: [
        for (final c in (n['tableColumns'] as List?) ?? const [])
          if (c is Map)
            GridTableColumn(
              key: c['key'] as String? ?? c['code'] as String,
              header: c['header'] as String? ?? c['code'] as String,
              entityRendererRef: c['entityRendererRef'] as String?,
            ),
      ],
      reloadOnChangeOf: strings(n['reloadOnChangeOf']),
      mandatory: n['mandatory'] as bool? ?? false,
      editable: n['editable'] as bool? ?? false,
      editabilityExpressionRef: rule is Map ? rule['expressionRef'] as String? : null,
      bindingProblem: n['bindingProblem'] as String?,
      options: strings(n['options']),
      parentReference: n['parentReference'] as String?,
      dataFormRef: dataFormRef,
      allowAdd: n['allowAdd'] as bool? ?? true,
      tone: n['tone'] as String?,
      rowFormLabel: dataFormRef == null
          ? null
          : (forms.children.where((f) => f.label == dataFormRef).map((f) => f.formLabel).firstOrNull ?? dataFormRef),
    );
  }
}
