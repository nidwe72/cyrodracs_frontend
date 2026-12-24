import 'package:flutter/material.dart';
import '../widgets/filters/like_pattern.dart';
import 'package:graphql/client.dart';
import 'package:trina_grid/trina_grid.dart';
import '../app_config_editor/app_config_service.dart';
import '../graphql_client.dart';
import '../basic/form_renderer_view.dart';
import '../models/app_config_node.dart';
import '../models/data_form.dart';
import '../models/data_form_element.dart';
import '../models/column_filter_meta.dart';
import '../models/editor_stack.dart';
import '../theme/app_theme.dart';
import '../widgets/filters/column_filter_input.dart';
import '../widgets/filters/debouncer.dart';
import '../widgets/filters/filter_focus.dart';
import '../widgets/grid/column_sort.dart';
import '../widgets/grid/trina_grid_adapter.dart';
import '../widgets/grid/trina_grid_theme.dart';
import '../widgets/test_id.dart';


DataForm? _buildDataFormByCode(AppConfigNode root, String dataFormCode) {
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
                // Parse GridTableColumns from children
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
          return DataForm(
            code: formNode.label,
            entityValue: formNode.entityValue,
            elements: elements,
          );
        }
      }
    }
  }
  return null;
}

/// A resolved ViewNode from the AppConfig tree used for navigation.
class _ViewDef {
  final String code;
  final String label;
  final String type; // ENTITY_LIST, GROUP, STATIC_PAGE
  final String? dataFormRef;
  /// "+" shown (ViewNode allowAdd, V5); editing is unaffected.
  final bool allowAdd;
  final String? content;
  final List<_ColDef> columns;
  final List<_ViewDef> children;

  const _ViewDef({
    required this.code,
    required this.label,
    required this.type,
    this.dataFormRef,
    this.allowAdd = true,
    this.content,
    this.columns = const [],
    this.children = const [],
  });
}

class _ColDef {
  final String header;
  final String key;
  const _ColDef(this.header, this.key);
}

/// The views of the menu. A view without a type is left out, with its
/// children: the type is mandatory (the Admin tab lists such views).
List<_ViewDef> _buildViewDefs(AppConfigNode root) {
  for (final child in root.children) {
    if (child.isCollection && child.label == 'viewTree') {
      return child.children.where((v) => v.typeValue != null).map(_buildViewDef).toList();
    }
  }
  return [];
}

_ViewDef _buildViewDef(AppConfigNode node) {
  final columns = <_ColDef>[];
  final children = <_ViewDef>[];

  for (final child in node.children) {
    if (child.isCollection && child.label == 'tableColumns') {
      for (final col in child.children) {
        final key = col.dataBinding ?? col.label;
        final header = col.viewNodeLabel ?? col.label;
        columns.add(_ColDef(header, key));
      }
    } else if (child.isCollection && child.label == 'children') {
      for (final childNode in child.children) {
        if (childNode.typeValue != null) children.add(_buildViewDef(childNode));
      }
    }
  }

  return _ViewDef(
    code: node.label,
    label: node.viewNodeLabel ?? node.label,
    type: node.typeValue!,
    dataFormRef: node.dataFormRef,
    allowAdd: node.allowAdd,
    content: node.viewContent,
    columns: columns,
    children: children,
  );
}

class AppView extends StatefulWidget {
  /// The index of this view's tab in the enclosing [DefaultTabController]:
  /// returning to it reloads the menu (bug-fix plan B6).
  final int tabIndex;

  const AppView({super.key, this.tabIndex = 0});

  @override
  State<AppView> createState() => _AppViewState();
}

class _AppViewState extends State<AppView> with AutomaticKeepAliveClientMixin {
  // Kept alive when another tab is shown: open forms and their unsaved
  // values survive a tab switch (bug-fix plan B6).
  @override
  bool get wantKeepAlive => true;

  TabController? _tabController;
  /// Another tab was selected since the last menu load.
  bool _wasAway = false;

  /// Version of the live configuration, from the latest menu load.
  String? _configVersion;
  /// Version the open forms were built from; differs from
  /// [_configVersion] after a configuration change → notice.
  String? _formsVersion;
  /// Bumped by "Reload form" to rebuild the open form.
  int _formGeneration = 0;
  final _service = AppConfigService();

  List<_ViewDef> _viewDefs = [];
  _ViewDef? _selectedDef;
  List<Map<String, dynamic>> _entities = [];
  bool _loading = true;
  String? _error;

  // Editor stack replaces the flat _mode/_editEntityId/_editForm/_editValues
  final EditorStack _editorStack = EditorStack();

  // Pagination state
  int _page = 0;
  final int _pageSize = 10;
  int _totalCount = 0;
  int _totalPages = 0;

  // Per-column sort state (single column, replaces provider sortFields).
  String? _sortColumnKey;
  SortDirection? _sortDirection;

  // Column-filter state. Refetched per ViewNode; controllers persist across
  // rebuilds so TextField focus is preserved during typing.
  Map<String, ColumnFilterMeta> _columnMeta = const {};
  final Map<String, dynamic> _columnFilters = {};
  final Map<String, TextEditingController> _filterControllers = {};
  // Focus nodes by the same keys: the filter being typed in keeps the
  // focus and cursor across the grid remount after each fetch (G1.6.10).
  final FilterFieldFocus _filterFocus = FilterFieldFocus();
  // One debouncer per column: typing in a second column within 300 ms
  // must not cancel the first column's pending filter (bug-fix plan B5).
  final Map<String, Debouncer> _filterDebouncers = {};
  int _fetchSeq = 0;

  // TrinaGrid integration. We pass rows directly via the `rows` prop and
  // remount the grid on each fetch by bumping `_gridGeneration` into the
  // key. This bypasses TrinaGrid's didUpdateWidget (which doesn't react to
  // `rows` / `columns` changes) and avoids the imperative
  // removeAllRows/appendRows path, which leaves the body in a stale state
  // for reasons not fully understood. What the remount would lose is
  // carried across it (gridElement.md G1.6.10): the focus and cursor of
  // the filter being typed in (`_filterFocus.beforeRemount`) and the
  // column widths the user dragged (`GridColumnWidths`, per list code).
  // `_gridRebuildTrigger` rebuilds the reactive header (sort glyph, filter
  // input) within a single TrinaGrid mount via AnimatedBuilder.
  List<TrinaRow> _trinaRows = const [];
  int _gridGeneration = 0;
  final GridRebuildTrigger _gridRebuildTrigger = GridRebuildTrigger();
  bool _initialFetchDone = false;

  @override
  void dispose() {
    _tabController?.removeListener(_onTabChanged);
    for (final c in _filterControllers.values) {
      c.dispose();
    }
    _filterFocus.dispose();
    for (final d in _filterDebouncers.values) {
      d.dispose();
    }
    _gridRebuildTrigger.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadViewTree();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = DefaultTabController.maybeOf(context);
    if (controller != _tabController) {
      _tabController?.removeListener(_onTabChanged);
      _tabController = controller;
      controller?.addListener(_onTabChanged);
    }
  }

  /// Back on this tab: reload the menu, so views added or changed in the
  /// config editor show up, and learn the configuration version.
  void _onTabChanged() {
    final controller = _tabController;
    if (controller == null) return;
    // Noted even while the tab animation runs: a quick switch away and
    // back may never report a settled index in between.
    if (controller.index != widget.tabIndex) {
      if (!_wasAway) setState(() => _wasAway = true); // hides semantics
      return;
    }
    if (!_wasAway) return;
    if (controller.indexIsChanging) {
      setState(() {}); // shown again: semantics back at once
      return;
    }
    setState(() => _wasAway = false);
    _loadViewTree();
  }

  Future<void> _loadViewTree() async {
    try {
      final root = await _service.fetchTree();
      if (!mounted) return;
      if (root == null) {
        setState(() { _error = 'AppConfig not loaded'; _loading = false; });
        return;
      }
      final changed = _configVersion != null && root.configVersion != _configVersion;
      setState(() {
        _viewDefs = _buildViewDefs(root);
        _configVersion = root.configVersion;
        _loading = false;
        // The selected view may have been renamed or removed
        if (_selectedDef != null) {
          _selectedDef = _findDef(_viewDefs, _selectedDef!.code) ?? _selectedDef;
        }
      });
      // A shown list follows the new configuration (columns, provider)
      if (changed && _editorStack.isEmpty && _selectedDef?.type == 'ENTITY_LIST') {
        _fetchColumnMeta(_selectedDef!);
        _fetchEntities(_selectedDef!, page: _page);
      }
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  static _ViewDef? _findDef(List<_ViewDef> defs, String code) {
    for (final d in defs) {
      if (d.code == code) return d;
      final hit = _findDef(d.children, code);
      if (hit != null) return hit;
    }
    return null;
  }

  /// Rebuilds the open forms from the current configuration; the values
  /// typed so far are kept.
  Future<void> _reloadForms() async {
    try {
      final root = await _service.fetchTree();
      if (!mounted || root == null) return;
      setState(() {
        for (final frame in _editorStack.frames) {
          frame.form = _buildDataFormByCode(root, frame.dataFormCode) ?? frame.form;
        }
        _configVersion = root.configVersion;
        _formsVersion = root.configVersion;
        _formGeneration++;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  bool get _formsOutdated => _editorStack.isNotEmpty && _formsVersion != null
      && _configVersion != null && _formsVersion != _configVersion;

  Future<void> _fetchColumnMeta(_ViewDef def) async {
    try {
      final result = await graphqlClient.query(QueryOptions(
        document: gql(r'''
          query ColumnFilterMetadata($scope: ColumnFilterScopeInput!) {
            columnFilterMetadata(scope: $scope) {
              columnKey filterType entityRendererRef enumValues restrictByVisibleRows
            }
          }
        '''),
        variables: {'scope': {'viewNodeCode': def.code}},
        fetchPolicy: FetchPolicy.noCache,
      ));
      if (result.hasException) throw result.exception!;
      final list = (result.data!['columnFilterMetadata'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      debugPrint('[columnFilterMetadata] viewNodeCode=${def.code} → ${list.length} entries: '
          '${list.map((m) => "${m['columnKey']}=${m['filterType']}").join(', ')}');
      final next = <String, ColumnFilterMeta>{};
      for (final m in list) {
        final meta = ColumnFilterMeta.fromJson(m);
        next[meta.columnKey] = meta;
      }
      if (!mounted) return;
      setState(() => _columnMeta = next);
    } catch (e, st) {
      debugPrint('[columnFilterMetadata] FAILED for ${def.code}: $e\n$st');
      if (!mounted) return;
      setState(() => _columnMeta = const {});
    }
  }

  /// Builds a single AND_GROUP FilterNodeInput from current `_columnFilters`.
  /// Returns null when no filters are active.
  Map<String, dynamic>? _composeUserFilter() {
    final children = <Map<String, dynamic>>[];
    for (final entry in _columnFilters.entries) {
      final meta = _columnMeta[entry.key];
      if (meta == null) continue;
      final value = entry.value;
      switch (meta.filterType) {
        case ColumnFilterType.string:
          if (value is String && value.isNotEmpty) {
            children.add({
              'type': 'COMPARISON',
              'field': entry.key,
              'operator': 'LIKE',
              'value': likeContains(value),
            });
          }
          break;
        case ColumnFilterType.number:
        case ColumnFilterType.date:
        case ColumnFilterType.yearMonth:
        case ColumnFilterType.datetime:
          if (value is Map) {
            final from = value['from'];
            final to = value['to'];
            if (from is String && from.isNotEmpty) {
              children.add({
                'type': 'COMPARISON',
                'field': entry.key,
                'operator': 'GREATER_THAN_OR_EQUAL',
                'value': from,
              });
            }
            if (to is String && to.isNotEmpty) {
              children.add({
                'type': 'COMPARISON',
                'field': entry.key,
                'operator': 'LESS_THAN_OR_EQUAL',
                'value': to,
              });
            }
          }
          break;
        case ColumnFilterType.boolean:
          if (value is bool) {
            children.add({
              'type': 'COMPARISON',
              'field': entry.key,
              'operator': 'EQUALS',
              'value': value ? 'true' : 'false',
            });
          }
          break;
        case ColumnFilterType.entityEnum:
          if (value is String && value.isNotEmpty) {
            children.add({
              'type': 'COMPARISON',
              'field': entry.key,
              'operator': 'EQUALS',
              'value': value,
            });
          }
          break;
        case ColumnFilterType.entityRef:
          if (value is Map && value['id'] != null) {
            children.add({
              'type': 'COMPARISON',
              'field': '${entry.key}.id',
              'operator': 'EQUALS',
              'value': value['id'].toString(),
            });
          }
          break;
        default:
          break;
      }
    }
    if (children.isEmpty) return null;
    return {'type': 'AND_GROUP', 'children': children};
  }

  bool get _hasActiveFilters => _columnFilters.values.any((v) {
        if (v is String) return v.isNotEmpty;
        return v != null;
      });

  /// Loads a page of the list. While loading, a spinner replaces the
  /// panel, except with [keepList] (filter, sort, page, Reload of the list
  /// on screen) once the list has loaded.
  Future<void> _fetchEntities(_ViewDef def, {int page = 0, bool keepList = false}) async {
    final viewChanged = _selectedDef?.code != def.code;
    setState(() {
      // `_loading` replaces the whole panel by a spinner
      // (`_buildDetailPanel`). A refetch of the list on screen keeps it
      // there, else the filter being typed in would lose the focus
      // (gridElement.md G1.6.10).
      _loading = !(keepList && _initialFetchDone);
      _selectedDef = def;
      _error = null;
      _editorStack.clear();
      if (viewChanged) {
        _initialFetchDone = false;
        _loading = true;
        _trinaRows = const [];
      }
    });
    final mySeq = ++_fetchSeq;
    try {
      final List<Map<String, String>>? userSort =
          (_sortColumnKey != null && _sortDirection != null)
              ? [{'field': _sortColumnKey!, 'direction': _sortDirection!.wireValue}]
              : null;
      final userFilter = _composeUserFilter();
      final result = await graphqlClient.query(QueryOptions(
        document: gql(r'''
          query ViewData($viewNodeCode: String!, $page: Int, $size: Int,
                         $userFilter: FilterNodeInput,
                         $userSort: [SortFieldInput!]) {
            viewData(viewNodeCode: $viewNodeCode, page: $page, size: $size,
                     userFilter: $userFilter, userSort: $userSort) {
              items totalCount page pageSize totalPages
            }
          }
        '''),
        variables: {
          'viewNodeCode': def.code,
          'page': page,
          'size': _pageSize,
          'userFilter': userFilter,
          'userSort': userSort,
        },
        fetchPolicy: FetchPolicy.noCache,
      ));
      if (mySeq != _fetchSeq || !mounted) return; // last-wins discard
      if (result.hasException) throw result.exception!;
      final body = result.data!['viewData'] as Map<String, dynamic>;
      final items = (body['items'] as List<dynamic>).cast<Map<String, dynamic>>();
      final fieldKeys = def.columns.map((c) => c.key).toList();
      _filterFocus.beforeRemount(_filterControllers);
      setState(() {
        _entities = items;
        _trinaRows = items
            .map((e) => buildTrinaRow(entity: e, fieldKeys: fieldKeys))
            .toList();
        _gridGeneration++;
        _page = (body['page'] as num).toInt();
        _totalCount = (body['totalCount'] as num).toInt();
        _totalPages = (body['totalPages'] as num).toInt();
        _loading = false;
        _initialFetchDone = true;
      });
    } catch (e) {
      if (mySeq != _fetchSeq || !mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _onColumnFilterChanged(String columnKey, dynamic value) {
    setState(() {
      if (value == null || (value is String && value.isEmpty)) {
        _columnFilters.remove(columnKey);
      } else {
        _columnFilters[columnKey] = value;
      }
    });
    _gridRebuildTrigger.bump();
    _fetchEntities(_selectedDef!, page: 0, keepList: true);
  }

  void _clearColumnFilters() {
    if (_columnFilters.isEmpty) return;
    for (final controller in _filterControllers.values) {
      controller.clear();
    }
    setState(() => _columnFilters.clear());
    _gridRebuildTrigger.bump();
    _fetchEntities(_selectedDef!, page: 0, keepList: true);
  }


  TextEditingController _ensureController(String columnKey, [String subkey = '']) {
    return _filterControllers.putIfAbsent(
        '$columnKey:$subkey', () => TextEditingController());
  }

  Widget? _buildFilterInputFor(_ColDef col) {
    final meta = _columnMeta[col.key];
    if (meta == null) return null;
    final input = buildColumnFilterInput(
      meta: meta,
      currentValue: _columnFilters[col.key],
      acquireController: (subkey) => _ensureController(col.key, subkey),
      acquireFocusNode: (subkey) => _filterFocus.node('${col.key}:$subkey'),
      debouncer: _filterDebouncers.putIfAbsent(col.key, Debouncer.new),
      onChanged: _onColumnFilterChanged,
      viewNodeCode: _selectedDef?.code,
      // CF3.4.3 — pass the host's user-filter tree so the backend can strip
      // the picker's own column and run the inner DISTINCT.
      userFilter: _composeUserFilter(),
      // ENTITY_LIST surfaces have no parent editor entity.
      editorEntityId: null,
      // Dismiss the picker overlay on any other-column filter change.
      dismissTrigger: _gridRebuildTrigger,
    );
    return input == null
        ? null
        : testId('filter.${_selectedDef?.code}.${col.key}', input);
  }

  bool get _anyColumnFilterable {
    final def = _selectedDef;
    if (def == null) return false;
    for (final c in def.columns) {
      if (_buildFilterInputFor(c) != null) return true;
    }
    return false;
  }

  /// Builds the full column list for the ENTITY_LIST grid:
  /// `[edit-action?, ...data, delete-action]`. Action columns are
  /// fixed-width and excluded from auto-size scaling, so the data
  /// columns scale-fill the remaining width. The last data column gets
  /// `enableResize: false` since its right neighbour is a fixed-width
  /// action column with no resize affordance.
  List<TrinaColumn> _buildAllTrinaColumns(_ViewDef def) {
    final cols = <TrinaColumn>[];
    final hasEdit = def.dataFormRef != null;

    if (hasEdit) {
      cols.add(buildTrinaActionColumn(
        field: '__edit',
        width: 40,
        cellRenderer: (ctx) {
          final entity = entityFromRow(ctx.row);
          final id = (entity?['id'] as num?)?.toInt();
          if (id == null) return const SizedBox.shrink();
          return testId('grid.${def.code}.row.$id.edit', Center(
            child: AppTheme.actionIcon(
              icon: Icons.edit, tooltip: 'Edit',
              onTap: () => _editEntity(id),
            ),
          ));
        },
      ));
    }

    for (var i = 0; i < def.columns.length; i++) {
      final col = def.columns[i];
      final isLastDataColumn = i == def.columns.length - 1;
      cols.add(buildTrinaColumn(
        columnKey: col.key,
        header: col.header,
        rebuildOn: _gridRebuildTrigger,
        getIsSortActive: () => _sortColumnKey == col.key,
        getSortDirection: () =>
            _sortColumnKey == col.key ? _sortDirection : null,
        onSortToggle: _onSortToggle,
        buildFilterInput: () => _buildFilterInputFor(col),
        enableResize: !isLastDataColumn,
        cellRenderer: _dataCellRenderer(col),
        testIdScope: def.code,
        widthScope: def.code,
      ));
    }

    cols.add(buildTrinaActionColumn(
      field: '__delete',
      width: 40,
      cellRenderer: (ctx) {
        final entity = entityFromRow(ctx.row);
        final id = (entity?['id'] as num?)?.toInt();
        if (id == null) return const SizedBox.shrink();
        return testId('grid.${def.code}.row.$id.delete', Center(
          child: AppTheme.actionIcon(
            icon: Icons.delete, tooltip: 'Delete',
            onTap: () => _confirmDelete(id, entity?['name']),
          ),
        ));
      },
    ));

    return cols;
  }

  TrinaColumnRenderer _dataCellRenderer(_ColDef col) {
    return (ctx) {
      final entity = entityFromRow(ctx.row);
      final text = cellDisplayText(entity?[col.key]);
      return testId('grid.${_selectedDef?.code}.row.${entity?['id']}.${col.key}', Tooltip(
        message: text,
        waitDuration: const Duration(milliseconds: 600),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(text, overflow: TextOverflow.ellipsis, maxLines: 1),
        ),
      ));
    };
  }

  void _resetFilterStateForViewChange() {
    _columnFilters.clear();
    for (final c in _filterControllers.values) {
      c.dispose();
    }
    _filterControllers.clear();
    _filterFocus.clear();
    _columnMeta = const {};
  }

  Future<void> _deleteEntity(int id) async {
    final def = _selectedDef!;
    try {
      final result = await graphqlClient.mutate(MutationOptions(
        document: gql(r'''
          mutation DeleteViewEntity($viewNodeCode: String!, $id: Int!) {
            deleteViewEntity(viewNodeCode: $viewNodeCode, id: $id)
          }
        '''),
        variables: {'viewNodeCode': def.code, 'id': id},
      ));
      if (result.hasException) {
        // A refusal (row still referenced, framework phase B) or another
        // backend error: the list stays, a dialog shows the message
        final errors = result.exception!.graphqlErrors;
        await _showDeleteError(errors.isNotEmpty
            ? errors.map((e) => e.message).join('\n')
            : result.exception.toString());
        return;
      }
      _fetchEntities(def, page: _page);
    } catch (e) {
      await _showDeleteError(e.toString());
    }
  }

  Future<void> _showDeleteError(String message) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Not deleted'),
        content: testId('list.deleteError', Text(message)),
        actions: [
          testId('dialog.close', TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          )),
        ],
      ),
    );
  }

  Future<void> _pushEditor({
    required String dataFormCode,
    int? entityId,
    String? label,
    Map<String, dynamic> contextBindings = const {},
    String? sourceElementCode,
    String? parentReference,
  }) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final root = await _service.fetchTree();
      if (root == null) {
        setState(() { _error = 'AppConfig not loaded'; _loading = false; });
        return;
      }
      final form = _buildDataFormByCode(root, dataFormCode);
      if (form == null) {
        setState(() { _error = 'DataForm "$dataFormCode" not found'; _loading = false; });
        return;
      }
      if (_editorStack.isEmpty) _formsVersion = root.configVersion;
      _configVersion = root.configVersion;

      Map<String, dynamic>? values;
      if (entityId != null) {
        final result = await graphqlClient.query(QueryOptions(
          document: gql(r'''
            query LoadFormData($dataFormCode: String!, $entityId: Int!) {
              dataFormData(dataFormCode: $dataFormCode, entityId: $entityId) {
                values
              }
            }
          '''),
          variables: {'dataFormCode': form.code, 'entityId': entityId},
          fetchPolicy: FetchPolicy.noCache,
        ));
        if (result.hasException) {
          setState(() { _error = 'Load failed: ${result.exception}'; _loading = false; });
          return;
        }
        final data = result.data!['dataFormData'] as Map<String, dynamic>;
        values = (data['values'] as Map<String, dynamic>?) ?? {};
      } else if (form.hasEntity) {
        // A new record starts with the entity's own defaults (FB2,
        // `dataForms.md` DF1.1); context bindings still win in the form.
        final result = await graphqlClient.query(QueryOptions(
          document: gql(r'''
            query LoadFormDefaults($dataFormCode: String!) {
              dataFormDefaults(dataFormCode: $dataFormCode) {
                values
              }
            }
          '''),
          variables: {'dataFormCode': form.code},
          fetchPolicy: FetchPolicy.noCache,
        ));
        if (result.hasException) {
          setState(() { _error = 'Load failed: ${result.exception}'; _loading = false; });
          return;
        }
        final data = result.data!['dataFormDefaults'] as Map<String, dynamic>;
        values = (data['values'] as Map<String, dynamic>?) ?? {};
      }

      // Opened from a table with a parentReference (G9): the element bound
      // to it shows the parent, locked; the server sets the value on save.
      Map<String, dynamic>? parentLink;
      var bindings = contextBindings;
      final opener = _editorStack.current;
      if (parentReference != null && sourceElementCode != null && opener != null) {
        parentLink = {
          'dataFormCode': opener.dataFormCode,
          'elementCode': sourceElementCode,
          'entityId': opener.entityId,
        };
        final locked = form.elements.where((e) => e.bindingPath == parentReference);
        if (locked.isNotEmpty) {
          bindings = {...contextBindings, locked.first.key: opener.entityId};
        }
      }

      final frame = EditorFrame(
        dataFormCode: dataFormCode,
        entityId: entityId,
        contextBindings: bindings,
        breadcrumbLabel: label,
        sourceElementCode: sourceElementCode,
        parentLink: parentLink,
        form: form,
        initialValues: values,
      );

      setState(() {
        _editorStack.push(frame);
        _loading = false;
      });
    } catch (e) {
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  void _popEditor({bool saved = false, Map<String, dynamic>? childValues, Map<String, dynamic>? childDisplayValues}) {
    final poppedFrame = _editorStack.current;
    setState(() {
      _editorStack.pop();

      // If child saved and parent exists: check if parent has no ID → collect as pending
      if (saved && poppedFrame != null && _editorStack.isNotEmpty) {
        final parentFrame = _editorStack.current!;
        if (parentFrame.entityId == null && poppedFrame.sourceElementCode != null) {
          // Parent has no ID: the row is kept as pending and saved with the
          // parent; the server links it through its table (G9). Never dropped.
          if (childValues != null) {
            parentFrame.pendingChildren.add(PendingChild(
              dataFormCode: poppedFrame.dataFormCode,
              values: childValues,
              sourceElementCode: poppedFrame.sourceElementCode!,
              displayValues: childDisplayValues ?? {},
              // Its own unsaved rows go with it
              children: List.of(poppedFrame.pendingChildren),
              // A new row sends only what the user changed and its
              // bindings (FB2, `dataForms.md` DF1.2)
              sentKeys: {...poppedFrame.touched, ...poppedFrame.contextBindings.keys},
            ));
          }
        }
      }

      if (_editorStack.isEmpty) {
        // Back to list — reload entities
        if (saved && _selectedDef != null) {
          _fetchEntities(_selectedDef!, page: _page);
        }
      }
    });
  }

  Future<void> _popToIndex(int index) async {
    if (_editorStack.hasUnsavedChanges) {
      final confirmed = await _showUnsavedChangesDialog();
      if (!confirmed) return;
    }
    setState(() {
      if (index < 0) {
        // Pop to list view
        _editorStack.clear();
      } else {
        _editorStack.popTo(index);
      }
    });
  }

  Future<bool> _showUnsavedChangesDialog() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unsaved changes'),
        content: const Text('You have unsaved changes. Discard and go back?'),
        actions: [
          testId('dialog.cancel', TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          )),
          testId('dialog.confirm', TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Discard'),
          )),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _onNodeActivated(_ViewDef def) async {
    // Opening another entry closes the open forms: ask first (bug-fix plan B6)
    if (_editorStack.hasUnsavedChanges) {
      final confirmed = await _showUnsavedChangesDialog();
      if (!confirmed || !mounted) return;
    }
    if (def.type == 'ENTITY_LIST') {
      // Switching nodes resets per-table sort + filter state (CF1.3).
      _sortColumnKey = null;
      _sortDirection = null;
      _resetFilterStateForViewChange();
      _fetchColumnMeta(def);
      _fetchEntities(def);
    } else if (def.type == 'STATIC_PAGE') {
      setState(() {
        _selectedDef = def;
        _editorStack.clear();
        _loading = false;
        _error = null;
      });
    }
  }

  void _editEntity(int entityId) {
    final def = _selectedDef!;
    if (def.dataFormRef == null) {
      setState(() => _error = 'No dataForm configured for ${def.label}');
      return;
    }
    _pushEditor(
      dataFormCode: def.dataFormRef!,
      entityId: entityId,
      label: '${def.label} #$entityId',
    );
  }

  void _addEntity() {
    final def = _selectedDef!;
    if (def.dataFormRef == null) {
      setState(() => _error = 'No dataForm configured for ${def.label}');
      return;
    }
    _pushEditor(
      dataFormCode: def.dataFormRef!,
      label: 'New ${def.label}',
    );
  }

  void _onSortToggle(String columnKey) {
    final isActive = _sortColumnKey == columnKey;
    final next = cycleSortDirection(_sortDirection, isActive: isActive);
    setState(() {
      _sortColumnKey = next == null ? null : columnKey;
      _sortDirection = next;
    });
    _gridRebuildTrigger.bump();
    _fetchEntities(_selectedDef!, page: 0, keepList: true);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // keep-alive
    if (_loading && _viewDefs.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _viewDefs.isEmpty) {
      return Center(child: Text('Error: $_error', style: const TextStyle(color: Colors.red)));
    }

    // While another tab is shown, the kept-alive view stays in the tree;
    // its semantics (and test IDs) are left out (bug-fix plan B6).
    final hidden = _tabController != null && _tabController!.index != widget.tabIndex;
    return ExcludeSemantics(
      excluding: hidden,
      child: _buildMain(),
    );
  }

  Widget _buildMain() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 240,
          child: Container(
            decoration: BoxDecoration(
              border: Border(
                right: BorderSide(color: Colors.grey.shade300),
              ),
            ),
            child: _buildTree(),
          ),
        ),
        Expanded(child: _buildDetailPanel()),
      ],
    );
  }

  Widget _buildTree() {
    return ListView(
      padding: const EdgeInsets.all(8),
      children: _buildTreeNodes(_viewDefs, 0),
    );
  }

  List<Widget> _buildTreeNodes(List<_ViewDef> defs, int depth) {
    final widgets = <Widget>[];
    for (final def in defs) {
      widgets.add(testId('menu.${def.code}', _TreeNode(
        label: def.label,
        depth: depth,
        isGroup: def.type == 'GROUP',
        selected: _selectedDef?.code == def.code,
        onDoubleTap: () => _onNodeActivated(def),
      )));
      if (def.type == 'GROUP' && def.children.isNotEmpty) {
        widgets.addAll(_buildTreeNodes(def.children, depth + 1));
      }
    }
    return widgets;
  }

  Widget _buildDetailPanel() {
    if (_selectedDef == null) {
      return const Center(
        child: Text(
          'Double-click a node to view details',
          style: TextStyle(color: Colors.grey),
        ),
      );
    }

    if (_loading) return const Center(child: CircularProgressIndicator());

    if (_error != null) {
      return Center(
        child: Text('Error: $_error', style: const TextStyle(color: Colors.red)),
      );
    }

    return Column(
      children: [
        _buildStackPathTree(),
        const Divider(height: 1),
        if (_formsOutdated) _buildConfigChangedNotice(),
        Expanded(child: _buildContent()),
      ],
    );
  }

  /// Shown above open forms when the configuration changed since they were
  /// opened (bug-fix plan B6). Reloading keeps the values typed so far.
  Widget _buildConfigChangedNotice() {
    final scheme = Theme.of(context).colorScheme;
    return testId('notice.configChanged', Container(
      color: scheme.secondaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(children: [
        Icon(Icons.info_outline, size: 18, color: scheme.onSecondaryContainer),
        const SizedBox(width: 8),
        Expanded(
          child: Text('The configuration has changed.',
              style: TextStyle(color: scheme.onSecondaryContainer)),
        ),
        testId('notice.configChanged.reload', TextButton(
          onPressed: _reloadForms,
          child: const Text('Reload form'),
        )),
      ]),
    ));
  }

  /// Builds the vertical stack path tree above the editor area.
  Widget _buildStackPathTree() {
    final def = _selectedDef!;
    final frames = _editorStack.frames;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: Colors.grey.shade50,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Root: ViewNode
          testId('path.0', _StackPathNode(
            label: def.label,
            depth: 0,
            isActive: frames.isEmpty,
            onTap: frames.isEmpty ? null : () => _popToIndex(-1),
          )),
          // Editor frames
          for (int i = 0; i < frames.length; i++)
            testId('path.${i + 1}', _StackPathNode(
              label: frames[i].label,
              depth: i + 1,
              isActive: i == frames.length - 1,
              onTap: i == frames.length - 1
                  ? null
                  : () => _popToIndex(i),
            )),
        ],
      ),
    );
  }

  Widget _buildContent() {
    if (_editorStack.isNotEmpty) {
      return _buildEditorView();
    }

    final def = _selectedDef!;
    if (def.type == 'STATIC_PAGE') {
      return _buildStaticPage();
    }

    return _buildEntityTable();
  }

  Widget _buildEditorView() {
    final frame = _editorStack.current!;
    if (frame.form == null) {
      return const Center(child: Text('Form not loaded'));
    }

    // Build pending children map grouped by source element code
    final pendingByElement = <String, List<PendingChild>>{};
    for (final pending in frame.pendingChildren) {
      final key = pending.sourceElementCode;
      pendingByElement.putIfAbsent(key, () => []).add(pending);
    }

    // Check if this is a child frame where the parent has no ID
    // In that case, the child should NOT persist — it should collect as pending
    final bool isChildOfUnsavedParent = _editorStack.depth >= 2 &&
        _editorStack.frames[_editorStack.depth - 2].entityId == null;

    return FormRendererView(
      key: ValueKey('edit-${frame.dataFormCode}-${frame.entityId ?? 'new'}-${_editorStack.depth}-$_formGeneration'),
      form: frame.form!,
      entityId: frame.entityId,
      initialValues: frame.formState ?? frame.initialValues,
      contextBindings: frame.contextBindings,
      onValuesChanged: (values) {
        frame.formState = values;
      },
      onBaselineReady: (values) {
        frame.baseline ??= values;
      },
      touched: frame.touched,
      pendingChildrenByElement: pendingByElement,
      parentLink: frame.parentLink,
      onBeforeSave: isChildOfUnsavedParent
          ? (Map<String, dynamic> values, Map<String, dynamic> displayValues) async {
              // Don't persist to DB — collect as pending on parent frame
              _popEditor(saved: true, childValues: values, childDisplayValues: displayValues);
              return false; // Skip normal persistence
            }
          : null,
      onSaved: () {
        _popEditor(saved: true);
      },
      onGridAction: ({
        required String targetDataFormRef,
        int? entityId,
        Map<String, dynamic> contextBindings = const {},
        String? childLabel,
        String? sourceElementCode,
        String? parentReference,
      }) {
        _pushEditor(
          dataFormCode: targetDataFormRef,
          entityId: entityId,
          label: childLabel,
          contextBindings: contextBindings,
          sourceElementCode: sourceElementCode,
          parentReference: parentReference,
        );
      },
      onGridDelete: ({
        required String dataFormCode,
        required String elementCode,
        required int entityId,
      }) async {
        try {
          final result = await graphqlClient.mutate(MutationOptions(
            document: gql(r'''
              mutation DeleteGridEntity($dataFormCode: String!, $elementCode: String!, $entityId: Int!) {
                deleteGridEntity(dataFormCode: $dataFormCode, elementCode: $elementCode, entityId: $entityId)
              }
            '''),
            variables: {'dataFormCode': dataFormCode, 'elementCode': elementCode, 'entityId': entityId},
          ));
          if (!result.hasException) return null;
          final errors = result.exception!.graphqlErrors;
          return errors.isNotEmpty
              ? errors.map((e) => e.message).join('\n')
              : result.exception.toString();
        } catch (e) {
          return e.toString();
        }
      },
      onRemovePending: (String elementCode, int index) {
        setState(() {
          final matching = frame.pendingChildren
              .where((p) => p.sourceElementCode == elementCode)
              .toList();
          if (index < matching.length) {
            frame.pendingChildren.remove(matching[index]);
          }
        });
      },
    );
  }

  Widget _buildStaticPage() {
    final def = _selectedDef!;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(def.label, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          Text(def.content ?? '(No content configured)',
              style: const TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }

  Widget _buildEntityTable() {
    final def = _selectedDef!;
    // Pull the form-input outline colour from the theme; the
    // panel-header → column-header separator uses a 30 % lighter
    // version of that shade for visual consistency with other
    // form-element borders without competing with them.
    final borderColor = Theme.of(context).inputDecorationTheme.border
            is OutlineInputBorder
        ? (Theme.of(context).inputDecorationTheme.border as OutlineInputBorder)
            .borderSide.color
        : Colors.grey;
    final separatorColor =
        Color.lerp(borderColor, Colors.white, 0.3) ?? borderColor;
    return Card(
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Panel header
            Container(
              width: double.infinity,
              padding: AppTheme.panelHeaderPadding,
              decoration: const BoxDecoration(color: AppTheme.panelHeaderBackground),
              child: Row(
                children: [
                  Text(def.label, style: AppTheme.panelHeaderTitle),
                  const SizedBox(width: AppTheme.spacingSm),
                  testId('grid.${def.code}.total', Text('($_totalCount total)',
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 13))),
                  const Spacer(),
                  // "+" can be switched off per view (V5); edit stays
                  if (def.dataFormRef != null && def.allowAdd)
                    testId('grid.${def.code}.add', IconButton(
                      icon: const Icon(Icons.add, size: AppTheme.iconSize),
                      tooltip: 'Add',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: _addEntity,
                    ), keyed: true),
                  const SizedBox(width: AppTheme.spacingSm),
                  testId('grid.${def.code}.clearFilters', IconButton(
                    icon: const Icon(Icons.filter_alt_off, size: AppTheme.iconSize),
                    tooltip: 'Clear filters',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: _hasActiveFilters ? _clearColumnFilters : null,
                  ), keyed: true),
                  const SizedBox(width: AppTheme.spacingSm),
                  testId('grid.${def.code}.reload', IconButton(
                    icon: const Icon(Icons.refresh, size: AppTheme.iconSize),
                    tooltip: 'Reload',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () => _fetchEntities(def, page: _page, keepList: true),
                  ), keyed: true),
                ],
              ),
            ),
            Container(height: 1, color: separatorColor),
            // Content — TrinaGrid owns its own scrolling and sticky header.
            // Per `components.md` C1.3 the package's filter/edit UIs are
            // bypassed; columns + rows are wired through `trina_grid_adapter`.
            Expanded(
              child: Stack(
                children: [
                  testId('grid.${def.code}', TrinaGrid(
                    // Generation in the key forces remount on each fetch —
                    // see `_gridGeneration` field for rationale.
                    key: ValueKey('entity-list:${def.code}:$_gridGeneration'),
                    columns: _buildAllTrinaColumns(def),
                    // Trina wires `rows` into a FilteredList whose addAll
                    // mutates it; the list must be mutable (not const).
                    rows: _trinaRows.toList(),
                    configuration: trinaGridConfigForApp(
                      columnHeight: _anyColumnFilterable ? 88 : 44,
                    ),
                    noRowsWidget: _initialFetchDone && _entities.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(AppTheme.spacingMd),
                            child: Text('No ${def.label.toLowerCase()} found.',
                                style: const TextStyle(color: Colors.grey)),
                          )
                        : null,
                  )),
                  if (_loading && !_initialFetchDone)
                    const Positioned.fill(
                      child: ColoredBox(
                        color: Color(0x80FFFFFF),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    ),
                ],
              ),
            ),
            // Pagination
            if (_totalPages > 1)
              Container(
                color: AppTheme.panelHeaderBackground,
                padding: const EdgeInsets.only(
                  top: AppTheme.spacingSm,
                  bottom: AppTheme.spacingSm,
                  right: AppTheme.spacingSm,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    testId('grid.${def.code}.page.first', IconButton(
                      icon: const Icon(Icons.first_page, size: AppTheme.iconSize),
                      tooltip: 'First page',
                      onPressed: _page > 0
                          ? () => _fetchEntities(def, page: 0, keepList: true)
                          : null,
                    )),
                    testId('grid.${def.code}.page.prev', IconButton(
                      icon: const Icon(Icons.chevron_left, size: AppTheme.iconSize),
                      tooltip: 'Previous page',
                      onPressed: _page > 0
                          ? () => _fetchEntities(def, page: _page - 1, keepList: true)
                          : null,
                    )),
                    Text('Page ${_page + 1} of $_totalPages',
                        style: const TextStyle(fontSize: 13)),
                    testId('grid.${def.code}.page.next', IconButton(
                      icon: const Icon(Icons.chevron_right, size: AppTheme.iconSize),
                      tooltip: 'Next page',
                      onPressed: _page < _totalPages - 1
                          ? () => _fetchEntities(def, page: _page + 1, keepList: true)
                          : null,
                    )),
                    testId('grid.${def.code}.page.last', IconButton(
                      icon: const Icon(Icons.last_page, size: AppTheme.iconSize),
                      tooltip: 'Last page',
                      onPressed: _page < _totalPages - 1
                          ? () => _fetchEntities(def, page: _totalPages - 1, keepList: true)
                          : null,
                    )),
                  ],
                ),
              ),
          ],
        ),
      );
  }

  Future<void> _confirmDelete(int id, dynamic name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm delete'),
        content: Text('Delete "${name ?? id}"?'),
        actions: [
          testId('dialog.cancel', TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          )),
          testId('dialog.confirm', TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          )),
        ],
      ),
    );
    if (confirmed == true) {
      _deleteEntity(id);
    }
  }
}

/// A single node in the stack path tree rendered above the editor.
class _StackPathNode extends StatelessWidget {
  final String label;
  final int depth;
  final bool isActive;
  final VoidCallback? onTap;

  const _StackPathNode({
    required this.label,
    required this.depth,
    required this.isActive,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(left: depth * 20.0),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isActive ? Icons.circle : Icons.play_arrow,
                size: 10,
                color: isActive ? Colors.blue.shade700 : Colors.grey.shade600,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
                  color: isActive
                      ? Colors.blue.shade700
                      : onTap != null
                          ? Colors.blue.shade400
                          : Colors.grey.shade600,
                  decoration: onTap != null && !isActive
                      ? TextDecoration.underline
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TreeNode extends StatelessWidget {
  final String label;
  final int depth;
  final bool isGroup;
  final bool selected;
  final VoidCallback onDoubleTap;

  const _TreeNode({
    required this.label,
    required this.depth,
    required this.isGroup,
    required this.selected,
    required this.onDoubleTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTap: onDoubleTap,
      child: Container(
        padding: EdgeInsets.only(left: 8.0 + depth * 16.0, top: 6, bottom: 6, right: 8),
        decoration: BoxDecoration(
          color: selected ? Colors.blue.shade50 : null,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          children: [
            Icon(
              isGroup ? Icons.folder : Icons.list_alt,
              size: 18,
              color: Colors.grey,
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(label, overflow: TextOverflow.ellipsis)),
          ],
        ),
      ),
    );
  }
}
