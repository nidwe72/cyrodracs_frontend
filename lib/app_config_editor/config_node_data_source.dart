// The data source of a coded config form (widgetLibrary.md WG5.1, WG6;
// phase WB5b): the values of one config node, by its id, read from the
// editor's current tree and saved with the editor's own call
// (setChildValues, only the changed fields, as the hand-built panel did).
//
// - load: the node's values as the form's fields, from the tree.
// - save: one SetChildValues with the changed fields (none changed: no
//   call); the new tree goes to the editor (onTreeChanged).
// - check: the form's own rules in Dart, UI-only (WG4.4: validity stays
//   on the server, which refuses a change that adds a problem).
// - evaluate (the form's first evaluation): the options of the selects
//   that name a list (the generic list query, `cy:` built-in lists), the
//   completions of a text with completions, and the checker's problems of
//   this node (`configIssues` filtered by node id; a node-scoped check
//   endpoint comes later) as non-blocking notes under the fields.
// - candidates: a select's list asked by name (ProviderList).
//
// What a node type needs (its fields, its save, its rules) is a
// [ConfigNodeMapping]; the sort field is the only one so far.

import '../basic/provider_list_query.dart';
import '../core/config_forms.dart';
import '../core/description.dart';
import '../core/form_controller.dart';
import '../core/form_data_source.dart';
import '../core/list_source.dart';
import '../core/models/column_filter_meta.dart';
import '../models/app_config_node.dart';
import 'app_config_service.dart';

/// How a config node type maps to its coded form.
abstract class ConfigNodeMapping {
  const ConfigNodeMapping();

  /// The form's values of [node].
  Map<String, Object?> valuesOf(AppConfigNode node);

  /// The change of [node] to [values]: the new code (null: unchanged) and
  /// the changed fields; null when nothing changed.
  ({String? code, List<ChildValueInput> values})? changes(AppConfigNode node, Map<String, Object?> values);

  /// Messages of the form's own rules, by element key.
  Map<String, String> check(Map<String, Object?> values);

  /// The element a checker problem of the node belongs to.
  String get issueElement;

  /// The entity whose attributes complete element [key] (a text with
  /// completions); null when it has none.
  String? completionEntity(String key, AppConfigNode node, AppConfigNode root) => null;

  static ConfigNodeMapping? forNodeType(String? typeCode) => switch (typeCode) {
        'SortField' => const SortFieldMapping(),
        _ => null,
      };
}

String? _trimmedOrNull(Object? v) {
  final s = v?.toString().trim();
  return (s == null || s.isEmpty) ? null : s;
}

/// An entity provider's sort field (ConfigForms.sortField): code, field
/// (SortFieldField) and direction (SortDirection, ASC when not stored).
class SortFieldMapping extends ConfigNodeMapping {
  const SortFieldMapping();

  static const _directions = ['ASC', 'DESC'];

  @override
  Map<String, Object?> valuesOf(AppConfigNode node) => {
        'code': node.label,
        'field': node.dataBinding,
        // A direction that is not stored shows (and saves) the first one
        'direction': _directions.contains(node.typeValue) ? node.typeValue : _directions.first,
      };

  @override
  ({String? code, List<ChildValueInput> values})? changes(AppConfigNode node, Map<String, Object?> values) {
    final code = _trimmedOrNull(values['code']) ?? '';
    final field = _trimmedOrNull(values['field']);
    final direction = values['direction']?.toString() ?? _directions.first;
    final codeChanged = code != node.label;
    final fieldChanged = (field ?? '') != (node.dataBinding ?? '');
    final directionChanged = direction != (node.typeValue ?? '');
    if (!codeChanged && !fieldChanged && !directionChanged) return null;
    return (
      code: codeChanged ? code : null,
      values: [
        if (fieldChanged) ChildValueInput.text('SortFieldField', field),
        if (directionChanged) ChildValueInput.enumValue('SortDirection', direction, code: '${code}_dir'),
      ],
    );
  }

  @override
  Map<String, String> check(Map<String, Object?> values) =>
      _trimmedOrNull(values['code']) == null ? {'code': 'Code must not be empty.'} : const {};

  /// The checker's only problem of a sort field: its path (ConfigIntegrityChecker).
  @override
  String get issueElement => 'field';

  /// The provider's entity type.
  @override
  String? completionEntity(String key, AppConfigNode node, AppConfigNode root) {
    if (key != 'field') return null;
    for (final collection in root.children) {
      if (!collection.isCollection || collection.label != 'entityProviders') continue;
      for (final provider in collection.children) {
        for (final sorts in provider.children) {
          if (sorts.isCollection && sorts.childTypeCode == 'SortField' && sorts.children.any((s) => s.id == node.id)) {
            return provider.entityValue;
          }
        }
      }
    }
    return null;
  }
}

/// The data source of the coded form of config node [nodeId].
class ConfigNodeDataSource implements FormDataSource {
  ConfigNodeDataSource({
    required this.nodeId,
    required this.form,
    required this.mapping,
    required AppConfigNode? Function() root,
    required this.service,
    ListQuery? lists,
    this.onTreeChanged,
  })  : _root = root,
        lists = lists ?? const GraphQlListQuery();

  final int nodeId;
  final FormDescription form;
  final ConfigNodeMapping mapping;
  final AppConfigNode? Function() _root;
  final AppConfigService service;
  final ListQuery lists;

  /// Gets the editor's new tree after a save.
  final void Function(AppConfigNode tree)? onTreeChanged;

  /// The node in the editor's current tree; null when it is gone.
  AppConfigNode? get node {
    final root = _root();
    if (root == null) return null;
    AppConfigNode? hit;
    void walk(AppConfigNode n) {
      if (hit != null) return;
      if (n.isInstance && n.id == nodeId && n.typeCode == form.entityValue) {
        hit = n;
        return;
      }
      n.children.forEach(walk);
    }
    walk(root);
    return hit;
  }

  /// The node's values as the form's fields (empty when it is gone).
  Map<String, Object?> get values {
    final n = node;
    return n == null ? const {} : mapping.valuesOf(n);
  }

  @override
  Future<Map<String, Object?>?> load(Object? entityId) async {
    final n = node;
    return n == null ? null : mapping.valuesOf(n);
  }

  @override
  Future<Map<String, Object?>> save(Map<String, Object?> values, {Object? entityId}) async {
    final n = node;
    if (n == null) throw StateError('The node $nodeId is no longer in the configuration.');
    final messages = mapping.check(values);
    if (messages.isNotEmpty) throw StateError(messages.values.first);
    final change = mapping.changes(n, values);
    if (change == null) return values; // nothing changed: nothing is sent
    final tree = await service.setChildValues(nodeId, code: change.code, values: change.values);
    if (tree != null) onTreeChanged?.call(tree);
    return values;
  }

  @override
  Future<Map<String, String>> check(Map<String, Object?> values, {Object? entityId}) async =>
      mapping.check(values);

  @override
  Future<Map<String, ElementEvaluation>> evaluate(Map<String, Object?> values,
      {String? changedElement, Object? entityId}) async {
    // Only the first evaluation asks; nothing in a coded form reloads yet
    if (changedElement != null) return const {};
    final n = node;
    final root = _root();
    if (n == null || root == null) return const {};
    final json = <String, Map<String, Object?>>{for (final e in form.elements) e.key: {}};
    final notes = <String, String>{};
    await Future.wait([
      for (final e in form.elements)
        if (e.listSource(form.code ?? '') case final ProviderList source)
          _options(source).then((o) {
            if (o != null) json[e.key]!['options'] = o;
          }),
      for (final e in form.elements)
        if (mapping.completionEntity(e.key, n, root) case final String entity)
          _completions(entity).then((c) {
            if (c != null) json[e.key]!.addAll(c);
          }),
      _issues().then((issues) {
        if (issues.isNotEmpty) notes[mapping.issueElement] = issues.join('\n');
      }),
    ]);
    return {
      for (final e in form.elements)
        e.key: ElementEvaluation(json: json[e.key]!, message: notes[e.key]),
    };
  }

  /// All entries of a list asked by name; null when it could not be loaded
  /// (the select then says so, WG5.4).
  Future<List<Map<String, Object?>>?> _options(ProviderList source) async {
    try {
      final page = await lists.list(source, pageSize: ListQuery.maxPageSize);
      return page.items;
    } catch (_) {
      return null;
    }
  }

  /// The attribute proposals of [entity] (assistance only: a failure
  /// leaves the field without a list, as before).
  Future<Map<String, Object?>?> _completions(String entity) async {
    try {
      final r = await service.fetchBindingProposals(entity);
      return {
        'prefix': '${r.entityLabel}.',
        'completions': [
          for (final c in r.completions) {'segment': c.segment, 'leaf': c.leaf, 'javaType': c.javaType},
        ],
      };
    } catch (_) {
      return null;
    }
  }

  /// The checker's problems of this node (assistance only).
  Future<List<String>> _issues() async {
    try {
      final issues = await service.fetchConfigIssues();
      return [for (final i in issues) if (i.nodeId == nodeId) i.message];
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<ListPage> candidates(String elementKey, Map<String, Object?> values,
      {String search = '', int page = 0}) async {
    final e = form.elements.where((e) => e.key == elementKey).firstOrNull;
    final source = e?.listSource(form.code ?? '');
    if (source is! ProviderList) return ListPage(const []);
    return lists.list(source, search: search, page: page);
  }

  @override
  Future<ListPage> rows(String elementKey,
          {Object? entityId,
          Map<String, Object?> values = const {},
          ListSort? sort,
          Map<String, Object?>? filter,
          int page = 0,
          int? pageSize}) async =>
      ListPage(const []);

  @override
  Future<List<ColumnFilterMeta>> columnFilters(String elementKey) async => const [];

  @override
  Future<List<Map<String, Object?>>> resolvePendingPaths(String elementKey,
          {required List<Map<String, Object?>> directValues,
          required List<Map<String, Object?>> pathColumns}) async =>
      const [];
}

/// The config editor's form controllers (widgetLibrary.md WG4.5): one per
/// node id, kept across tree reloads (the panel is built anew for each
/// node shown); each on a [ConfigNodeDataSource] that reads the node from
/// the current tree. Disposed with the editor.
class ConfigFormControllers {
  ConfigFormControllers({required this.root, required this.service, required this.onTreeChanged});

  final AppConfigNode? Function() root;
  final AppConfigService service;
  final void Function(AppConfigNode tree) onTreeChanged;

  final Map<int, FormController> _byNode = {};

  /// The controller of node [node] when its type has a coded form; null
  /// for the types that keep the hand-built panel.
  FormController? controllerFor(AppConfigNode node) {
    final id = node.id;
    final form = ConfigForms.forNodeType(node.typeCode);
    final mapping = ConfigNodeMapping.forNodeType(node.typeCode);
    if (id == null || form == null || mapping == null) return null;
    return _byNode.putIfAbsent(
        id,
        () => FormController(
              data: ConfigNodeDataSource(
                  nodeId: id,
                  form: form,
                  mapping: mapping,
                  root: root,
                  service: service,
                  onTreeChanged: onTreeChanged),
              entityId: id,
            ));
  }

  /// The controllers made so far, by node id.
  Map<int, FormController> get controllers => Map.unmodifiable(_byNode);

  void dispose() {
    for (final c in _byNode.values) {
      c.dispose();
    }
    _byNode.clear();
  }
}
