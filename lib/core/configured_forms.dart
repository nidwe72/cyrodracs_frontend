// Loading a DataForm (widgetLibrary.md WG2: layer 3 → layer 2): the forms
// of a configuration tree as form descriptions (WG12.3, v2: a tree). The
// renderer draws only descriptions; the app's data source fetches the tree
// (EntityFormDataSource.loadForms, lib/basic/entity_form_data_source.dart)
// and reads its forms here.
//
// Since 0.8.0 a form is read from its tree (`dataForms.tree`,
// renderables.md RN15.9, RN15.10; phase 3-4): Form → content slot →
// FormLayout → input fields (kind DataFormElement) and tables (kind Table,
// type GRID), in tree order. Since phase 3-6 (renderables.md RN10) the
// other pieces of the content slot are read too ([PieceDescription]): a
// display piece by its kind, code, hint label and reload entries (the
// server fills what it shows), a Group or Box that holds fields
// (`holdsFields`) with its frame, layout and nodes, read recursively;
// [FormDescription.elements] are then the fields at any depth. A piece
// without a code is left out (the server answers pieces by code). Since
// phase 3-7 an Action in the content is an [ActionDescription] node, and the
// form's actions come from the tree's actions slot (the server fills it from
// the flags Save and Delete; a tree without one keeps the one Save). Since 0.9.0 (phase RFLAT)
// the tree is the only shape: the server's flat list `dataForms.elements`
// is gone, and a form without a tree has no fields here. Since phase 3-9
// (renderables.md RN15.16 "3-9 built") a Tabs is read with its Tabs (each
// with its label and content slot, FormLayout by default), the form's
// height (scroll or fill the window) from the tree's `height`, and the
// stretch hint of an Input, Table or container from its `hints`. Since
// phase 3-10 (renderables.md RN15.16 "3-10 built") a FormRef is read as a
// [FormRefDescription] with the embedded form as its children draw it
// (Inputs and display pieces, without the Input on the link). Since 0.9.0
// the form's title slot is read like a table's title, a piece keyed by the
// slot's code that the evaluation fills (an embedded form has none).
//
// The mapping is the one the app view used before (WB4b1): the key is the
// element's code, the label an Input's label (formDesigner.md DS4.5, FD31 B;
// since phase D1a) or else its code, its type resolved by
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

  /// [formNode], one of the [forms] collection's children, from its tree
  /// (`dataForms.tree`, version 1); without one, a form without fields.
  static FormDescription _describe(AppConfigNode forms, AppConfigNode formNode) {
    final tree = formNode.formTree;
    if (tree != null && tree['v'] == 1 && tree['kind'] == 'DataForm') return _fromTree(forms, formNode, tree);
    return FormDescription(formNode.label, entityValue: formNode.entityValue, elements: const []);
  }

  /// The kind of an input field in the server's tree (its type code).
  static const _inputKind = 'DataFormElement';
  /// The kind of a table in the server's tree.
  static const _tableKind = 'Table';

  /// [formNode] read from its [tree] (`dataForms.tree`, version 1).
  static FormDescription _fromTree(AppConfigNode forms, AppConfigNode formNode, Map<String, dynamic> tree) {
    final content = tree['content'];
    final slot = content is Map ? content.cast<String, dynamic>() : const <String, dynamic>{};
    final nodes = _nodes(forms, slot['children']);
    final code = tree['code'] as String? ?? formNode.label;
    final actions = tree['actions'];
    return FormDescription.tree(
      code,
      entityValue: tree['entity'] as String?,
      content: FormContentDescription(
        code: slot['code'] as String? ?? '${code}_content',
        layout: FormLayoutDescription.fromJson(slot['layout']),
        children: _elementsOf(nodes),
        nodes: nodes,
      ),
      actions: actions is Map
          ? [
              for (final a in (actions['children'] as List?) ?? const [])
                if (a is Map && a['kind'] == _actionKind) _action(a.cast<String, dynamic>(), framework: true),
            ]
          : null,
      height: tree['height'] as String? ?? FormDescription.scroll,
      title: _slotPiece(tree['title']),
    );
  }

  /// The kind of an Action in the server's tree (phase 3-7).
  static const _actionKind = 'Action';

  /// An Action of the tree: the actions slot's ([framework]) or one stored in the content.
  static ActionDescription _action(Map<String, dynamic> n, {required bool framework}) => ActionDescription(
        key: n['code'] as String,
        type: n['type'] as String? ?? '',
        label: n['label'] as String?,
        style: n['style'] as String?,
        framework: framework,
      );

  /// A table's actions or rowActions slot (phase 3-8): its Actions, the
  /// framework's (no id, from the flags) first; null when the tree has no
  /// such slot (a server before 3-8).
  static List<ActionDescription>? _slotActions(Object? slot) {
    if (slot is! Map) return null;
    return [
      for (final a in (slot['children'] as List?) ?? const [])
        if (a is Map && a['kind'] == _actionKind && a['code'] is String)
          _action(a.cast<String, dynamic>(), framework: a['id'] == null),
    ];
  }

  /// A table's stored title, empty or footer slot (phase 3-8) as a piece
  /// keyed by the slot's code: the evaluation fills it like a display piece.
  static PieceDescription? _slotPiece(Object? slot) {
    if (slot is! Map || slot['code'] is! String) return null;
    List<String> strings(Object? list) => [...?(list as List?)?.cast<String>()];
    return PieceDescription(
      kind: slot['kind'] as String? ?? 'Box',
      key: slot['code'] as String,
      reloadOnChangeOf: strings(slot['autoReloadOnChangeOf']),
    );
  }

  /// The input fields and tables of [nodes], at any depth, in tree order.
  static List<ElementDescription> _elementsOf(List<FormNodeDescription> nodes) => [
        for (final n in nodes)
          if (n is ElementDescription) n else if (n is PieceDescription) ...n.elements,
      ];

  /// The nodes of a list of tree [children] (a content slot's, a Group
  /// content's, a Box's). [embedded]: the nodes of a form drawn inside a
  /// FormRef (phase 3-10, P135 A): its Inputs and display pieces only (no
  /// Table, FormRef or Action), without the Input bound to the FormRef's
  /// [link] (the server sets it).
  static List<FormNodeDescription> _nodes(AppConfigNode forms, Object? children,
      {bool embedded = false, String? link}) {
    final nodes = <FormNodeDescription>[];
    for (final child in (children as List?) ?? const []) {
      if (child is! Map) continue;
      final node = child.cast<String, dynamic>();
      final kind = node['kind'];
      if (embedded && (kind == _tableKind || kind == _formRefKind || kind == _actionKind)) continue;
      if (kind == _inputKind || kind == _tableKind) {
        if (embedded && link != null && link.isNotEmpty && ((node['binding'] as String?) ?? node['code']) == link) continue;
        nodes.add(_piece(forms, node, table: kind == _tableKind));
      } else if (kind == _actionKind && node['code'] is String) {
        nodes.add(_action(node, framework: false));
      } else if (kind == _formRefKind && node['code'] is String) {
        nodes.add(_formRef(forms, node));
      } else if (kind is String && node['code'] is String) {
        nodes.add(_renderPiece(forms, kind, node, embedded: embedded, link: link));
      }
    }
    return nodes;
  }

  /// The kind of a FormRef in the server's tree (phase 3-10).
  static const _formRefKind = 'FormRef';

  /// The column span of a piece's layout hints (phase D3b): 1 without one.
  static int _spanOf(Object? hints) {
    final s = hints is Map ? (hints['columnSpan'] as num?)?.toInt() ?? 1 : 1;
    return s < 1 ? 1 : s;
  }

  /// A FormRef of the tree (phase 3-10): its properties and the embedded
  /// form as each child draws it ([_embedded]).
  static FormRefDescription _formRef(AppConfigNode forms, Map<String, dynamic> n) {
    List<String> strings(Object? list) => [...?(list as List?)?.cast<String>()];
    final form = n['form'] as String? ?? '';
    final link = n['link'] as String? ?? '';
    final hints = n['hints'];
    final formNode = forms.children.where((f) => f.label == form).firstOrNull;
    return FormRefDescription(
      key: n['code'] as String,
      form: form,
      link: link,
      label: n['label'] as String?,
      many: n['repeat'] != 'one',
      min: (n['min'] as num?)?.toInt() ?? 0,
      max: (n['max'] as num?)?.toInt(),
      editable: n['editable'] as bool? ?? true,
      reloadOnChangeOf: {...strings(n['reloadOnChangeOf']), ...strings(n['autoReloadOnChangeOf'])}.toList(),
      stretch: hints is Map ? (hints['stretch'] as num?)?.toInt() ?? 0 : 0,
      columnSpan: _spanOf(hints),
      embedded: formNode == null ? null : _embedded(forms, formNode, link),
      childLabel: formNode == null ? form : (formNode.formLabel ?? form),
    );
  }

  /// The form [formNode] as a FormRef's child draws it (phase 3-10): its
  /// Inputs and display pieces, without the Input on [link], without the
  /// form's actions. Nested FormRefs are left out, so a form that embeds
  /// itself (refused by the server) never recurses here.
  static FormDescription? _embedded(AppConfigNode forms, AppConfigNode formNode, String link) {
    final tree = formNode.formTree;
    if (tree == null || tree['v'] != 1 || tree['kind'] != 'DataForm') return null;
    final content = tree['content'];
    final slot = content is Map ? content.cast<String, dynamic>() : const <String, dynamic>{};
    final nodes = _nodes(forms, slot['children'], embedded: true, link: link);
    final code = tree['code'] as String? ?? formNode.label;
    return FormDescription.tree(
      code,
      entityValue: tree['entity'] as String?,
      content: FormContentDescription(
        code: slot['code'] as String? ?? '${code}_content',
        layout: FormLayoutDescription.fromJson(slot['layout']),
        children: _elementsOf(nodes),
        nodes: nodes,
      ),
      actions: const [],
    );
  }

  /// A renderer piece of the tree (phase 3-6): a display piece, or a
  /// container (a Group or Box that holds fields) with its nodes.
  static PieceDescription _renderPiece(AppConfigNode forms, String kind, Map<String, dynamic> n,
      {bool embedded = false, String? link}) {
    List<String> strings(Object? list) => [...?(list as List?)?.cast<String>()];
    final holds = n['holdsFields'] == true;
    final hints = n['hints'];
    final label = hints is Map ? hints['label'] as String? : null;
    final groupContent = n['content'];
    // a Group's, (phase 3-9) a Tab's and (phase 3-11) a Step's nodes stand in
    // their content slot; a Tabs' Tabs and a Wizard's Steps in its own children
    final slot = (kind == 'Group' || kind == 'Tab' || kind == 'Step') && groupContent is Map
        ? groupContent.cast<String, dynamic>()
        : n;
    final stretch = hints is Map ? (hints['stretch'] as num?)?.toInt() ?? 0 : 0;
    return PieceDescription(
      kind: kind,
      key: n['code'] as String,
      hintLabel: label == null || label.trim().isEmpty ? null : label,
      frame: kind == 'Group' ? n['frame'] as String? ?? 'card' : null,
      tone: n['tone'] as String?,
      collapsible: n['collapsible'] as String? ?? 'no',
      layout: PieceLayoutDescription.fromJson(
          slot['layout'], kind == 'Box' ? 'HBoxLayout' : (kind == 'Tab' || kind == 'Step' ? 'FormLayout' : 'VBoxLayout')),
      children: holds ? _nodes(forms, slot['children'], embedded: embedded, link: link) : const [],
      reloadOnChangeOf: {...strings(n['reloadOnChangeOf']), ...strings(n['autoReloadOnChangeOf'])}.toList(),
      holdsFields: holds,
      label: kind == 'Tab' || kind == 'Step' ? n['label'] as String? : null,
      stretch: stretch,
      columnSpan: _spanOf(hints),
      summary: kind == 'Wizard' ? n['summary'] as bool? ?? true : true,
      afterFinish: kind == 'Wizard' ? n['afterFinish'] as String? : null,
    );
  }

  /// One input field or table of the tree as an element description.
  static ElementDescription _piece(AppConfigNode forms, Map<String, dynamic> n, {required bool table}) {
    final ids = n['ids'] is Map ? (n['ids'] as Map).cast<String, dynamic>() : const <String, dynamic>{};
    int? id(String property) => (ids[property] as num?)?.toInt();
    List<String> strings(Object? list) => [...?(list as List?)?.cast<String>()];
    final code = n['code'] as String? ?? '';
    final resolved = DataFormElement.resolveType(table ? 'GRID' : n['editor'] as String?);
    final rule = n['editabilityRule'];
    final dataFormRef = n['dataFormRef'] as String?;
    final label = table ? null : n['label'] as String?;
    final hints = n['hints'];
    return ElementDescription(
      key: code,
      label: label == null || label.trim().isEmpty ? code : label,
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
      tableActions: table ? _slotActions(n['actions']) : null,
      tableRowActions: table ? _slotActions(n['rowActions']) : null,
      tableTitle: table ? _slotPiece(n['title']) : null,
      tableEmpty: table ? _slotPiece(n['empty']) : null,
      tableFooter: table ? _slotPiece(n['footer']) : null,
      stretch: hints is Map ? (hints['stretch'] as num?)?.toInt() ?? 0 : 0,
      columnSpan: _spanOf(hints),
      rowFormLabel: dataFormRef == null
          ? null
          : (forms.children.where((f) => f.label == dataFormRef).map((f) => f.formLabel).firstOrNull ?? dataFormRef),
    );
  }
}
