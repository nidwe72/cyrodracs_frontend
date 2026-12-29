// Test fixtures written as flat element lists, sent as the server sends
// them since 0.9.0 (renderables.md RN15.9, phase RFLAT): each form as its
// tree (`dataForms.tree`, version 1), the flat `elements` dropped. The
// fixtures keep their short flat shape; [withFormTrees] turns them into
// what the configuration query answers.

/// [config] (an `appConfig` answer, or any map with `dataForms`) with every
/// form that has `elements` and no `tree` given its tree; the `elements`
/// are removed. Other forms and keys stay as they are.
Map<String, dynamic> withFormTrees(Map<String, dynamic> config) {
  final forms = config['dataForms'];
  if (forms is! List) return config;
  return {
    ...config,
    'dataForms': [
      for (final f in forms)
        if (f is Map && f['tree'] == null && f['elements'] is List) formWithTree(f.cast<String, dynamic>()) else f,
    ],
  };
}

/// One fixture form with its tree instead of its flat elements.
Map<String, dynamic> formWithTree(Map<String, dynamic> form) {
  final code = form['code'] as String?;
  final id = (form['id'] as num?)?.toInt();
  return {
    for (final e in form.entries)
      if (e.key != 'elements') e.key: e.value,
    'tree': {
      'v': 1,
      'kind': 'DataForm',
      if (id != null) 'id': id,
      'code': code,
      if (form['entity'] != null) 'entity': form['entity'],
      if (form['label'] != null) 'label': form['label'],
      'content': {
        'kind': 'FormContent',
        // a stored slot (a flat form's slot has no id and is shown read-only)
        'id': 900000 + (id ?? 0),
        'code': '${code}_content',
        'children': [
          for (final e in (form['elements'] as List))
            if (e is Map) pieceOf(e.cast<String, dynamic>()),
        ],
      },
    },
  };
}

/// A flat fixture element as its tree node: an Input (kind
/// `DataFormElement`) or, for type GRID, a Table.
Map<String, dynamic> pieceOf(Map<String, dynamic> e) {
  final table = e['type'] == 'GRID';
  final ids = <String, int>{};
  void id(String property, String flatKey) {
    final v = e[flatKey];
    if (v is num) ids[property] = v.toInt();
  }

  Map<String, dynamic>? rule(String name, String kind) {
    final r = e[name];
    if (r is! Map) return null;
    return {
      'kind': kind,
      if (r['id'] != null) 'id': r['id'],
      if (r['expressionRef'] != null) 'expressionRef': r['expressionRef'],
      if (r['expressionRefNodeId'] != null) 'ids': {'expressionRef': r['expressionRefNodeId']},
    };
  }

  Object? list(String key) => (e[key] is List && (e[key] as List).isNotEmpty) ? e[key] : null;
  final node = <String, dynamic>{
    'kind': table ? 'Table' : 'DataFormElement',
    'id': e['id'],
    'code': e['code'],
    if (!table) 'editor': e['type'],
    if (!table) 'binding': e['dataBinding'],
    if (!table) 'label': e['label'],
    if (!table) 'mandatory': e['mandatory'] ?? false,
    'editable': e['editable'] ?? false,
    'entityProviderRef': e['entityProviderRef'],
    if (!table) 'entityRendererRef': e['entityRendererRef'],
    'reloadOnChangeOf': list('reloadOnChangeOf'),
    if (!table) 'tone': e['tone'],
    if (!table) 'options': list('options'),
    if (!table) 'bindingProblem': e['bindingProblem'],
    if (table) 'dataFormRef': e['dataFormRef'],
    if (table) 'allowAdd': e['allowAdd'] ?? true,
    if (table) 'parentReference': e['parentReference'],
    'visibilityRule': rule('visibilityRule', 'VisibilityRule'),
    if (!table) 'validityRule': rule('validityRule', 'ValidityRule'),
    if (!table) 'editabilityRule': rule('editabilityRule', 'EditabilityRule'),
    if (table)
      'tableColumns': [
        for (final c in (e['tableColumns'] as List?) ?? const [])
          if (c is Map)
            {
              'kind': 'TableColumn',
              for (final k in ['id', 'code', 'key', 'header', 'entityRendererRef', 'restrictByVisibleRows'])
                if (c[k] != null) k: c[k],
              'ids': {
                for (final k in ['key', 'header', 'entityRendererRef'])
                  if (c['${k}NodeId'] != null) k: c['${k}NodeId'],
              },
            },
      ],
    if (table)
      'contextBindings': [
        for (final b in (e['contextBindings'] as List?) ?? const [])
          if (b is Map) {'kind': 'ContextBinding', ...b.cast<String, dynamic>()},
      ],
  };
  id('editor', 'typeNodeId');
  id('binding', 'dataBindingNodeId');
  id('label', 'labelNodeId');
  id('entityProviderRef', 'entityProviderRefNodeId');
  id('entityRendererRef', 'entityRendererRefNodeId');
  id('mandatory', 'mandatoryNodeId');
  id('editable', 'editableNodeId');
  id('tone', 'toneNodeId');
  id('dataFormRef', 'dataFormRefNodeId');
  id('allowAdd', 'allowAddNodeId');
  id('parentReference', 'parentReferenceNodeId');
  node.removeWhere((k, v) => v == null);
  node['ids'] = ids;
  return node;
}
