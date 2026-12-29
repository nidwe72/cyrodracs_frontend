import 'flat_tree.dart';

/// The two kinds of [AppConfigNode].
enum AppConfigNodeKind {
  /// A concrete configuration object with a DB id.
  instance,

  /// A named grouping of instance children.
  collection,
}

/// A node in the client-side AppConfig tree.
///
/// Two kinds exist:
/// * [AppConfigNodeKind.instance] – a concrete Coded object (AppConfig, DataForm,
///   DataFormElement).  Carries a DB [id], a [typeCode], and optionally a
///   [typeValue] / [typeNodeId] for DataFormElement nodes.
/// * [AppConfigNodeKind.collection] – a named grouping of instance children
///   (e.g. "dataForms", "elements").  Carries [childTypeCode] (the type to create
///   when adding a child) and [parentId] (the DB id of the enclosing instance node).
class AppConfigNode {
  /// The node's label: an instance's code or a collection's name.
  final String label;
  /// Whether the node is an instance or a collection.
  final AppConfigNodeKind kind;

  // instance-node fields
  /// The DB id of an instance node.
  final int? id;
  /// The type code of an instance node (`DataForm`).
  final String? typeCode;
  /// The rendered type value of a DataFormElement.
  final String? typeValue;       // rendered enum value on DataFormElement
  /// The DB id of the DataFormElementType child object.
  final int? typeNodeId;         // DB id of the DataFormElementType child object
  /// The entity attribute path of a DataFormElement.
  final String? dataBinding;     // entity attribute path on DataFormElement
  /// The DB id of the DataBinding child object.
  final int? dataBindingNodeId;  // DB id of the DataBinding child object
  /// The rendered entity value of a DataForm.
  final String? entityValue;     // rendered enum value on DataForm (DataFormEntityType)
  /// The DB id of the DataFormEntityType child object.
  final int? entityNodeId;       // DB id of the DataFormEntityType child object
  /// The EntityProvider code a DataFormElement refers to.
  final String? entityProviderRef;     // EntityProvider code ref on DataFormElement
  /// The DB id of the child object holding [entityProviderRef].
  final int? entityProviderRefNodeId;
  /// The EntityRenderer code a DataFormElement refers to.
  final String? entityRendererRef;     // EntityRenderer code ref on DataFormElement
  /// The DB id of the child object holding [entityRendererRef].
  final int? entityRendererRefNodeId;
  /// The Mustache template of an EntityRenderer.
  final String? template;              // Mustache template on EntityRenderer
  /// The DB id of the child object holding [template].
  final int? templateNodeId;
  /// True when an EntityRenderer has a tree (converted, renderables.md
  /// RN11; phase 1a-8): the config editor shows its [template] read-only.
  final bool hasTree;
  /// The Expression code an EntityProvider filters by.
  final String? filterInjectableRef;   // Expression code ref on EntityProvider
  /// The DB id of the child object holding [filterInjectableRef].
  final int? filterInjectableRefNodeId;
  /// The Expression code of a FilterNode.
  final String? filterExpressionRef;   // Expression code ref on a FilterNode
  /// Root only: version of the live configuration (`AppConfig.version`,
  /// "startId:counter"); changes with every configuration change.
  final String? configVersion;

  // DataFormElement fields
  /// The codes of sibling elements whose change reloads this element.
  final List<String> reloadOnChangeOf;  // sibling element codes that trigger reload
  /// Whether the field is required on save.
  final bool mandatory;                  // field is required on save
  /// May a form write the field (editability)?
  final bool editable;                   // may a form write the field (editability)
  /// Set when the data binding names no attribute.
  final String? bindingProblem;          // set when the binding names no attribute
  /// SELECT/RADIO_GROUP bound to an enum: the enum's constants, from the
  /// server (FC2, `dataForms.md`); empty otherwise.
  final List<String> options;
  /// GRID only: the row entity's reference to the edited record.
  final String? parentReference;         // GRID: the row's reference to the edited record (G9)
  /// A DataForm's title for people.
  final String? formLabel;               // DataForm: title for people (G9c)
  /// A DataForm's whole tree as the server sends it (`dataForms.tree`,
  /// renderables.md RN15.9, JSON version 1); null when the answer has none
  /// (a server before 0.8.0, a test fixture). The web app's forms are read
  /// from it ([ConfiguredForms], RN15.10); the editor still edits [children].
  final Map<String, dynamic>? formTree;

  /// A renderer's whole tree as the server sends it (`entityRenderers.tree`,
  /// renderables.md RN7.3; phase 1b-6): the tree editor shows and edits its
  /// pieces by their node ids; null for a renderer without a tree.
  final Map<String, dynamic>? rendererTree;
  /// The Expression code that decides editability per record.
  final String? editabilityExpressionRef;   // Expression deciding editability per record
  /// The Expression code that decides visibility.
  final String? visibilityExpressionRef;     // Expression code ref for visibility
  /// The DB id of the child object holding [visibilityExpressionRef].
  final int? visibilityExpressionRefNodeId;
  /// The Expression code of the element's validity rule.
  final String? validityExpressionRef;       // Expression code ref of the ValidityRule (FC1)
  /// Display elements: the DisplayTone (`WARNING`), null = neutral
  /// (widgetLibrary.md WG8.1).
  final String? toneValue;

  // ViewNode fields
  /// The display label of a ViewNode.
  final String? viewNodeLabel;         // display label on ViewNode
  /// The DB id of the child object holding [viewNodeLabel].
  final int? viewNodeLabelNodeId;
  /// The DataForm code a ViewNode opens.
  final String? dataFormRef;           // DataForm code ref on ViewNode
  /// The DB id of the child object holding [dataFormRef].
  final int? dataFormRefNodeId;
  /// Whether a list view offers "+" to add a record; default true.
  final bool allowAdd;                 // "+" on a list view (V5), default true
  /// The content identifier of a static page.
  final String? viewContent;           // content identifier on STATIC_PAGE
  /// The DB id of the child object holding [viewContent].
  final int? viewContentNodeId;

  // TableColumn / GridTableColumn — CF3.4.5 admin opt-out for the
  // visible-rows restriction. Default true matches the backend default.
  // restrictByVisibleRowsNodeId is currently always null because the
  // backend SDL hides *NodeId suffix fields (see JavaSchemaGenerator);
  // the save flow falls back to addNode each time.
  /// A table column's visible-rows restriction flag; default true.
  final bool restrictByVisibleRows;
  // ContextBinding: the element it fills (target), where the value comes
  // from (source), and the form the target belongs to (the GRID's row
  // form, for the choices).
  /// A ContextBinding's target: the element it fills.
  final String? contextTarget;
  /// A ContextBinding's source: where the value comes from.
  final String? contextSource;
  /// The code of the form the ContextBinding's target belongs to.
  final String? contextTargetFormRef;
  /// The DB id of the child object holding [restrictByVisibleRows]; currently always null.
  final int? restrictByVisibleRowsNodeId;

  // collection-node fields
  /// A collection's type code for new children (`DataForm`).
  final String? childTypeCode; // typeCode of children, e.g. "DataForm"
  /// A collection's enclosing instance node DB id.
  final int? parentId;         // DB id of the enclosing instance node

  /// The node's children.
  final List<AppConfigNode> children;

  /// Creates a node; only [label], [kind] and [children] are required.
  const AppConfigNode({
    required this.label,
    required this.kind,
    required this.children,
    this.id,
    this.typeCode,
    this.typeValue,
    this.typeNodeId,
    this.dataBinding,
    this.dataBindingNodeId,
    this.entityValue,
    this.entityNodeId,
    this.entityProviderRef,
    this.entityProviderRefNodeId,
    this.entityRendererRef,
    this.entityRendererRefNodeId,
    this.template,
    this.templateNodeId,
    this.hasTree = false,
    this.filterInjectableRef,
    this.filterInjectableRefNodeId,
    this.filterExpressionRef,
    this.configVersion,
    this.reloadOnChangeOf = const [],
    this.mandatory = false,
    this.editable = false,
    this.bindingProblem,
    this.options = const [],
    this.parentReference,
    this.formLabel,
    this.formTree,
    this.rendererTree,
    this.editabilityExpressionRef,
    this.visibilityExpressionRef,
    this.visibilityExpressionRefNodeId,
    this.validityExpressionRef,
    this.toneValue,
    this.viewNodeLabel,
    this.viewNodeLabelNodeId,
    this.dataFormRef,
    this.dataFormRefNodeId,
    this.allowAdd = true,
    this.viewContent,
    this.viewContentNodeId,
    this.restrictByVisibleRows = true,
    this.contextTarget,
    this.contextSource,
    this.contextTargetFormRef,
    this.restrictByVisibleRowsNodeId,
    this.childTypeCode,
    this.parentId,
  });

  /// The same node with other [children] (the tree editor shows a
  /// renderer's and a form's pieces below them, phase 1b-6).
  AppConfigNode withChildren(List<AppConfigNode> children) => AppConfigNode(
        children: children,
        label: label,
        kind: kind,
        id: id,
        typeCode: typeCode,
        typeValue: typeValue,
        typeNodeId: typeNodeId,
        dataBinding: dataBinding,
        dataBindingNodeId: dataBindingNodeId,
        entityValue: entityValue,
        entityNodeId: entityNodeId,
        entityProviderRef: entityProviderRef,
        entityProviderRefNodeId: entityProviderRefNodeId,
        entityRendererRef: entityRendererRef,
        entityRendererRefNodeId: entityRendererRefNodeId,
        template: template,
        templateNodeId: templateNodeId,
        hasTree: hasTree,
        filterInjectableRef: filterInjectableRef,
        filterInjectableRefNodeId: filterInjectableRefNodeId,
        filterExpressionRef: filterExpressionRef,
        configVersion: configVersion,
        reloadOnChangeOf: reloadOnChangeOf,
        mandatory: mandatory,
        editable: editable,
        bindingProblem: bindingProblem,
        options: options,
        parentReference: parentReference,
        formLabel: formLabel,
        formTree: formTree,
        rendererTree: rendererTree,
        editabilityExpressionRef: editabilityExpressionRef,
        visibilityExpressionRef: visibilityExpressionRef,
        visibilityExpressionRefNodeId: visibilityExpressionRefNodeId,
        validityExpressionRef: validityExpressionRef,
        toneValue: toneValue,
        viewNodeLabel: viewNodeLabel,
        viewNodeLabelNodeId: viewNodeLabelNodeId,
        dataFormRef: dataFormRef,
        dataFormRefNodeId: dataFormRefNodeId,
        allowAdd: allowAdd,
        viewContent: viewContent,
        viewContentNodeId: viewContentNodeId,
        restrictByVisibleRows: restrictByVisibleRows,
        contextTarget: contextTarget,
        contextSource: contextSource,
        contextTargetFormRef: contextTargetFormRef,
        restrictByVisibleRowsNodeId: restrictByVisibleRowsNodeId,
        childTypeCode: childTypeCode,
        parentId: parentId,
      );

  /// Whether this is an instance node.
  bool get isInstance => kind == AppConfigNodeKind.instance;
  /// Whether this is a collection node.
  bool get isCollection => kind == AppConfigNodeKind.collection;

  /// True for instance nodes that may be deleted (everything except the root AppConfig).
  bool get isDeletable => isInstance && typeCode != 'AppConfig';

  /// True when this instance node exposes a "type" enum field (DataFormElement).
  bool get hasTypeField => typeCode == 'DataFormElement';

  /// True when this instance node exposes an "entity" enum field (DataForm).
  bool get hasEntityField => typeCode == 'DataForm';

  /// True when this instance node exposes a "dataBinding" field (DataFormElement).
  bool get hasDataBindingField => typeCode == 'DataFormElement';

  /// True when this instance node exposes entityProvider/entityRenderer ref fields.
  bool get hasEntitySelectFields => typeCode == 'DataFormElement';

  /// True for EntityProvider nodes.
  bool get isEntityProvider => typeCode == 'EntityProvider';

  /// For a provider: whether it filters by an expression (its own filter
  /// expression or one in a filter node). List views ignore such filters.
  bool get usesExpressionFilter {
    if (filterInjectableRef != null && filterInjectableRef!.isNotEmpty) return true;
    bool walk(AppConfigNode n) =>
        (n.filterExpressionRef != null && n.filterExpressionRef!.isNotEmpty) || n.children.any(walk);
    return children.any(walk);
  }

  /// True for EntityRenderer nodes.
  bool get isEntityRenderer => typeCode == 'EntityRenderer';

  /// True when this node exposes a template field (EntityRenderer).
  bool get hasTemplateField => typeCode == 'EntityRenderer';

  /// True for ViewNode nodes.
  bool get isViewNode => typeCode == 'ViewNode';

  /// True for TableColumn nodes (children of ViewNode.tableColumns).
  bool get isTableColumn => typeCode == 'TableColumn';

  /// True for GridTableColumn nodes (children of DataFormElement.tableColumns
  /// when the element is a GRID). Functionally identical to TableColumn — both
  /// store key/header/rendererRef — but lives under a different parent type
  /// so the AppConfig type system distinguishes them. The admin editor renders
  /// them with the same UI per columnFilters.md CF3.6.
  bool get isGridTableColumn => typeCode == 'GridTableColumn';

  /// True for either TableColumn or GridTableColumn — used by the admin
  /// editor's render and save paths that treat the two uniformly.
  bool get isAnyTableColumn => isTableColumn || isGridTableColumn;

  /// True for Expression nodes.
  bool get isExpression => typeCode == 'Expression';

  /// True for FilterNode nodes.
  bool get isFilterNode => typeCode == 'FilterNode';

  /// True for SortField nodes.
  bool get isSortField => typeCode == 'SortField';


  /// True for ContextBinding nodes.
  bool get isContextBinding => typeCode == 'ContextBinding';

  // ---------------------------------------------------------------------------
  // JSON parsing
  // ---------------------------------------------------------------------------

  /// Builds the whole tree from the backend's AppConfig JSON.
  static AppConfigNode fromJson(Map<String, dynamic> json) {
    final rootId = (json['id'] as num).toInt();
    final rootCode = json['code'] as String;

    // --- DataForms ---
    final dataFormsRaw =
        (json['dataForms'] as List<dynamic>?) ?? [];
    final dataFormNodes = <AppConfigNode>[];

    for (final formItem in dataFormsRaw) {
      final form = formItem as Map<String, dynamic>;
      final formId = (form['id'] as num).toInt();
      final formCode = form['code'] as String;

      final elementsRaw =
          (form['elements'] as List<dynamic>?) ?? [];
      final elementNodes = <AppConfigNode>[];

      for (final elemItem in elementsRaw) {
        final elem = elemItem as Map<String, dynamic>;
        final elemId = (elem['id'] as num?)?.toInt();
        final elemType = elem['type'] as String?;

        // Parse GridTableColumn children for GRID elements
        final gridColumnNodes = <AppConfigNode>[];
        final columnsRaw = (elem['tableColumns'] as List<dynamic>?) ?? [];
        for (final col in columnsRaw) {
          final c = col as Map<String, dynamic>;
          gridColumnNodes.add(AppConfigNode(
            label: c['code'] as String,
            kind: AppConfigNodeKind.instance,
            id: (c['id'] as num?)?.toInt(),
            typeCode: 'GridTableColumn',
            dataBinding: c['key'] as String?,
            dataBindingNodeId: (c['keyNodeId'] as num?)?.toInt(),
            viewNodeLabel: c['header'] as String?,
            viewNodeLabelNodeId: (c['headerNodeId'] as num?)?.toInt(),
            entityRendererRef: c['entityRendererRef'] as String?,
            entityRendererRefNodeId: (c['entityRendererRefNodeId'] as num?)?.toInt(),
            restrictByVisibleRows: c['restrictByVisibleRows'] as bool? ?? true,
            children: const [],
          ));
        }

        // Context bindings of a GRID: fill fields of its row form (G9.6)
        final bindingNodes = <AppConfigNode>[];
        for (final b in (elem['contextBindings'] as List<dynamic>?) ?? const []) {
          final bm = b as Map<String, dynamic>;
          bindingNodes.add(AppConfigNode(
            label: bm['code'] as String? ?? '',
            kind: AppConfigNodeKind.instance,
            id: (bm['id'] as num?)?.toInt(),
            typeCode: 'ContextBinding',
            contextTarget: bm['target'] as String?,
            contextSource: bm['source'] as String?,
            contextTargetFormRef: elem['dataFormRef'] as String?,
            children: [
              if (bm['target'] != null)
                AppConfigNode(
                  label: bm['target'] as String,
                  kind: AppConfigNodeKind.instance,
                  typeCode: 'ContextBindingTarget',
                  children: const [],
                ),
              if (bm['source'] != null)
                AppConfigNode(
                  label: bm['source'] as String,
                  kind: AppConfigNodeKind.instance,
                  typeCode: 'ContextBindingSource',
                  children: const [],
                ),
            ],
          ));
        }

        final elemChildren = <AppConfigNode>[];
        if (elemType == 'GRID' || gridColumnNodes.isNotEmpty) {
          elemChildren.add(AppConfigNode(
            label: 'tableColumns',
            kind: AppConfigNodeKind.collection,
            childTypeCode: 'GridTableColumn',
            parentId: elemId,
            children: gridColumnNodes,
          ));
        }
        if (elemType == 'GRID' || bindingNodes.isNotEmpty) {
          elemChildren.add(AppConfigNode(
            label: 'contextBindings',
            kind: AppConfigNodeKind.collection,
            childTypeCode: 'ContextBinding',
            parentId: elemId,
            children: bindingNodes,
          ));
        }

        elementNodes.add(AppConfigNode(
          label: elem['code'] as String,
          kind: AppConfigNodeKind.instance,
          id: elemId,
          typeCode: 'DataFormElement',
          typeValue: elemType,
          typeNodeId: (elem['typeNodeId'] as num?)?.toInt(),
          dataBinding: elem['dataBinding'] as String?,
          dataBindingNodeId: (elem['dataBindingNodeId'] as num?)?.toInt(),
          entityProviderRef: elem['entityProviderRef'] as String?,
          entityProviderRefNodeId: (elem['entityProviderRefNodeId'] as num?)?.toInt(),
          entityRendererRef: elem['entityRendererRef'] as String?,
          entityRendererRefNodeId: (elem['entityRendererRefNodeId'] as num?)?.toInt(),
          reloadOnChangeOf: (elem['reloadOnChangeOf'] as List<dynamic>?)?.cast<String>() ?? const [],
          mandatory: elem['mandatory'] as bool? ?? false,
          editable: elem['editable'] as bool? ?? false,
          toneValue: elem['tone'] as String?,
          bindingProblem: elem['bindingProblem'] as String?,
          options: (elem['options'] as List<dynamic>?)?.cast<String>() ?? const [],
          parentReference: elem['parentReference'] as String?,
          // GRID: the form of its rows, and "+" (G9c)
          dataFormRef: elem['dataFormRef'] as String?,
          allowAdd: elem['allowAdd'] as bool? ?? true,
          editabilityExpressionRef: (elem['editabilityRule'] as Map<String, dynamic>?)?['expressionRef'] as String?,
          visibilityExpressionRef: (elem['visibilityRule'] as Map<String, dynamic>?)?['expressionRef'] as String?,
          visibilityExpressionRefNodeId: ((elem['visibilityRule'] as Map<String, dynamic>?)?['expressionRefNodeId'] as num?)?.toInt(),
          validityExpressionRef: (elem['validityRule'] as Map<String, dynamic>?)?['expressionRef'] as String?,
          children: elemChildren,
        ));
      }

      dataFormNodes.add(AppConfigNode(
        label: formCode,
        kind: AppConfigNodeKind.instance,
        id: formId,
        typeCode: 'DataForm',
        formLabel: form['label'] as String?,
        formTree: form['tree'] is Map ? (form['tree'] as Map).cast<String, dynamic>() : null,
        entityValue: form['entity'] as String?,
        entityNodeId: (form['entityNodeId'] as num?)?.toInt(),
        children: [
          AppConfigNode(
            label: 'elements',
            kind: AppConfigNodeKind.collection,
            childTypeCode: 'DataFormElement',
            parentId: formId,
            children: elementNodes,
          ),
        ],
      ));
    }

    // --- EntityProviders ---
    final providersRaw =
        (json['entityProviders'] as List<dynamic>?) ?? [];
    final providerNodes = <AppConfigNode>[];

    for (final provItem in providersRaw) {
      final prov = provItem as Map<String, dynamic>;
      final provId = (prov['id'] as num?)?.toInt();
      final provChildren = <AppConfigNode>[];

      // Parse filter — wrap in a collection-like node so the admin can add/manage it
      final filterChildren = <AppConfigNode>[];
      // The flat list (B3) when the backend sends it, else the nested filter
      final filterRoots = prov['filterNodes'] != null
          ? nestByParent(prov['filterNodes'] as List<dynamic>)
          : [if (prov['filter'] != null) prov['filter'] as Map<String, dynamic>];
      for (final root in filterRoots) {
        filterChildren.add(_parseFilterNode(root));
      }
      provChildren.add(AppConfigNode(
        label: 'filter',
        kind: AppConfigNodeKind.collection,
        childTypeCode: 'FilterNode',
        parentId: provId,
        children: filterChildren,
      ));

      // Parse sortFields (always show collection so user can add)
      final sortFieldsRaw = (prov['sortFields'] as List<dynamic>?) ?? [];
      final sortNodes = <AppConfigNode>[];
      for (final sf in sortFieldsRaw) {
        final s = sf as Map<String, dynamic>;
        sortNodes.add(AppConfigNode(
          label: s['code'] as String,
          kind: AppConfigNodeKind.instance,
          id: (s['id'] as num?)?.toInt(),
          typeCode: 'SortField',
          dataBinding: s['field'] as String?,
          dataBindingNodeId: (s['fieldNodeId'] as num?)?.toInt(),
          typeValue: s['direction'] as String?,
          typeNodeId: (s['directionNodeId'] as num?)?.toInt(),
          children: const [],
        ));
      }
      provChildren.add(AppConfigNode(
        label: 'sortFields',
        kind: AppConfigNodeKind.collection,
        childTypeCode: 'SortField',
        parentId: provId,
        children: sortNodes,
      ));

      providerNodes.add(AppConfigNode(
        label: prov['code'] as String,
        kind: AppConfigNodeKind.instance,
        id: provId,
        typeCode: 'EntityProvider',
        entityValue: prov['entityType'] as String?,
        entityNodeId: (prov['entityTypeNodeId'] as num?)?.toInt(),
        filterInjectableRef: prov['filterInjectableRef'] as String?,
        filterInjectableRefNodeId: (prov['filterInjectableRefNodeId'] as num?)?.toInt(),
        children: provChildren,
      ));
    }

    // --- EntityRenderers ---
    final renderersRaw =
        (json['entityRenderers'] as List<dynamic>?) ?? [];
    final rendererNodes = <AppConfigNode>[];

    for (final renItem in renderersRaw) {
      final ren = renItem as Map<String, dynamic>;
      rendererNodes.add(AppConfigNode(
        label: ren['code'] as String,
        kind: AppConfigNodeKind.instance,
        id: (ren['id'] as num?)?.toInt(),
        typeCode: 'EntityRenderer',
        entityValue: ren['entityType'] as String?,
        entityNodeId: (ren['entityTypeNodeId'] as num?)?.toInt(),
        template: ren['template'] as String?,
        templateNodeId: (ren['templateNodeId'] as num?)?.toInt(),
        hasTree: ren['hasTree'] == true,
        rendererTree: ren['tree'] is Map ? (ren['tree'] as Map).cast<String, dynamic>() : null,
        children: const [],
      ));
    }

    // --- ViewTree ---
    // The flat list of every depth (B3) when the backend sends it, else the
    // nested tree
    final List<dynamic> viewTreeRaw = json['viewNodes'] != null
        ? nestByParent(json['viewNodes'] as List<dynamic>)
        : (json['viewTree'] as List<dynamic>?) ?? [];
    final viewNodeNodes = <AppConfigNode>[];

    for (final vnItem in viewTreeRaw) {
      viewNodeNodes.add(_parseViewNode(vnItem as Map<String, dynamic>));
    }

    // --- Expressions ---
    final expressionsRaw =
        (json['expressions'] as List<dynamic>?) ?? [];
    final expressionNodes = <AppConfigNode>[];

    for (final exprItem in expressionsRaw) {
      final expr = exprItem as Map<String, dynamic>;
      expressionNodes.add(AppConfigNode(
        label: expr['code'] as String,
        kind: AppConfigNodeKind.instance,
        id: (expr['id'] as num?)?.toInt(),
        typeCode: 'Expression',
        typeValue: expr['type'] as String?,
        typeNodeId: (expr['typeNodeId'] as num?)?.toInt(),
        entityValue: expr['baseClass'] as String?,
        entityNodeId: (expr['baseClassNodeId'] as num?)?.toInt(),
        dataBinding: expr['expression'] as String?,
        dataBindingNodeId: (expr['expressionNodeId'] as num?)?.toInt(),
        template: expr['description'] as String?,
        templateNodeId: (expr['descriptionNodeId'] as num?)?.toInt(),
        children: const [],
      ));
    }

    return AppConfigNode(
      configVersion: json['version'] as String?,
      label: rootCode,
      kind: AppConfigNodeKind.instance,
      id: rootId,
      typeCode: 'AppConfig',
      children: [
        AppConfigNode(
          label: 'dataForms',
          kind: AppConfigNodeKind.collection,
          childTypeCode: 'DataForm',
          parentId: rootId,
          children: dataFormNodes,
        ),
        AppConfigNode(
          label: 'entityProviders',
          kind: AppConfigNodeKind.collection,
          childTypeCode: 'EntityProvider',
          parentId: rootId,
          children: providerNodes,
        ),
        AppConfigNode(
          label: 'entityRenderers',
          kind: AppConfigNodeKind.collection,
          childTypeCode: 'EntityRenderer',
          parentId: rootId,
          children: rendererNodes,
        ),
        AppConfigNode(
          label: 'viewTree',
          kind: AppConfigNodeKind.collection,
          childTypeCode: 'ViewNode',
          parentId: rootId,
          children: viewNodeNodes,
        ),
        AppConfigNode(
          label: 'expressions',
          kind: AppConfigNodeKind.collection,
          childTypeCode: 'Expression',
          parentId: rootId,
          children: expressionNodes,
        ),
      ],
    );
  }

  static AppConfigNode _parseViewNode(Map<String, dynamic> vn) {
    final vnId = (vn['id'] as num?)?.toInt();
    final vnCode = vn['code'] as String;
    final vnType = vn['type'] as String?;
    final vnLabel = vn['label'] as String?;

    // Parse children (recursive)
    final childrenRaw = (vn['children'] as List<dynamic>?) ?? [];
    final childViewNodes = <AppConfigNode>[];
    for (final child in childrenRaw) {
      childViewNodes.add(_parseViewNode(child as Map<String, dynamic>));
    }

    // Parse tableColumns
    final columnsRaw = (vn['tableColumns'] as List<dynamic>?) ?? [];
    final columnNodes = <AppConfigNode>[];
    for (final col in columnsRaw) {
      final c = col as Map<String, dynamic>;
      columnNodes.add(AppConfigNode(
        label: c['code'] as String,
        kind: AppConfigNodeKind.instance,
        id: (c['id'] as num?)?.toInt(),
        typeCode: 'TableColumn',
        dataBinding: c['key'] as String?,
        dataBindingNodeId: (c['keyNodeId'] as num?)?.toInt(),
        viewNodeLabel: c['header'] as String?,
        viewNodeLabelNodeId: (c['headerNodeId'] as num?)?.toInt(),
        entityRendererRef: c['entityRendererRef'] as String?,
        entityRendererRefNodeId: (c['entityRendererRefNodeId'] as num?)?.toInt(),
        restrictByVisibleRows: c['restrictByVisibleRows'] as bool? ?? true,
        children: const [],
      ));
    }

    // Build instance children list — always show collections so user can add items
    final instanceChildren = <AppConfigNode>[];
    // Always show 'children' collection for GROUP nodes (or any node that might nest)
    if (vnType == 'GROUP' || childViewNodes.isNotEmpty) {
      instanceChildren.add(AppConfigNode(
        label: 'children',
        kind: AppConfigNodeKind.collection,
        childTypeCode: 'ViewNode',
        parentId: vnId,
        children: childViewNodes,
      ));
    }
    // Always show 'tableColumns' collection for ENTITY_LIST nodes
    if (vnType == 'ENTITY_LIST' || columnNodes.isNotEmpty) {
      instanceChildren.add(AppConfigNode(
        label: 'tableColumns',
        kind: AppConfigNodeKind.collection,
        childTypeCode: 'TableColumn',
        parentId: vnId,
        children: columnNodes,
      ));
    }

    return AppConfigNode(
      label: vnCode,
      kind: AppConfigNodeKind.instance,
      id: vnId,
      typeCode: 'ViewNode',
      typeValue: vnType,
      typeNodeId: (vn['typeNodeId'] as num?)?.toInt(),
      viewNodeLabel: vnLabel,
      viewNodeLabelNodeId: (vn['labelNodeId'] as num?)?.toInt(),
      entityProviderRef: vn['entityProviderRef'] as String?,
      entityProviderRefNodeId: (vn['entityProviderRefNodeId'] as num?)?.toInt(),
      dataFormRef: vn['dataFormRef'] as String?,
      dataFormRefNodeId: (vn['dataFormRefNodeId'] as num?)?.toInt(),
      allowAdd: vn['allowAdd'] as bool? ?? true,
      viewContent: vn['content'] as String?,
      viewContentNodeId: (vn['contentNodeId'] as num?)?.toInt(),
      children: instanceChildren,
    );
  }

  // ---------------------------------------------------------------------------
  // Helpers used by the service after mutations
  // ---------------------------------------------------------------------------

  static AppConfigNode _parseFilterNode(Map<String, dynamic> fn) {
    final fnId = (fn['id'] as num?)?.toInt();
    final fnCode = fn['code'] as String;

    // Parse children (recursive AND_GROUP / OR_GROUP)
    final childrenRaw = (fn['children'] as List<dynamic>?) ?? [];
    final childNodes = <AppConfigNode>[];
    for (final child in childrenRaw) {
      childNodes.add(_parseFilterNode(child as Map<String, dynamic>));
    }

    // Parse IN values
    final valuesRaw = (fn['values'] as List<dynamic>?) ?? [];
    final valueItems = valuesRaw.map((v) => v.toString()).toList();

    final fnType = fn['type'] as String?;
    final instanceChildren = <AppConfigNode>[];
    // Always show children collection for group types so user can add conditions
    if (fnType == 'AND_GROUP' || fnType == 'OR_GROUP' || childNodes.isNotEmpty) {
      instanceChildren.add(AppConfigNode(
        label: 'children',
        kind: AppConfigNodeKind.collection,
        childTypeCode: 'FilterNode',
        parentId: fnId,
        children: childNodes,
      ));
    }

    return AppConfigNode(
      label: fnCode,
      kind: AppConfigNodeKind.instance,
      id: fnId,
      typeCode: 'FilterNode',
      typeValue: fnType,
      typeNodeId: (fn['typeNodeId'] as num?)?.toInt(),
      dataBinding: fn['field'] as String?,         // filter field (dot-path)
      dataBindingNodeId: (fn['fieldNodeId'] as num?)?.toInt(),
      entityValue: fn['operator'] as String?,      // FilterOperator enum (reuse entityValue field)
      entityNodeId: (fn['operatorNodeId'] as num?)?.toInt(),
      viewNodeLabel: fn['value'] as String?,       // comparison value (reuse viewNodeLabel)
      viewNodeLabelNodeId: (fn['valueNodeId'] as num?)?.toInt(),
      viewContent: valueItems.join(','),           // IN values as comma-separated (reuse viewContent)
      filterExpressionRef: fn['expressionRef'] as String?,
      children: instanceChildren,
    );
  }

  /// Finds a DataFormElement by its parent DataForm's id and the element's code.
  /// Used after adding a new element to retrieve its assigned DB id.
  /// Finds a direct child instance node of [parentId] with the given [typeCode].
  AppConfigNode? findChild(int parentId, String typeCode) {
    if (id == parentId) {
      for (final child in children) {
        if (child.isInstance && child.typeCode == typeCode) return child;
        // Also check inside collection children
        if (child.isCollection) {
          for (final grandchild in child.children) {
            if (grandchild.isInstance && grandchild.typeCode == typeCode) return grandchild;
          }
        }
      }
    }
    for (final child in children) {
      final found = child.findChild(parentId, typeCode);
      if (found != null) return found;
    }
    return null;
  }

  /// The element [elementCode] of the form with DB id [formId], or null.
  AppConfigNode? findDataFormElement(int formId, String elementCode) {
    for (final child in children) {
      if (child.isCollection && child.label == 'dataForms') {
        for (final form in child.children) {
          if (form.id == formId) {
            for (final coll in form.children) {
              if (coll.isCollection && coll.label == 'elements') {
                for (final elem in coll.children) {
                  if (elem.label == elementCode) return elem;
                }
              }
            }
          }
        }
      }
    }
    return null;
  }
}
