// The form grid (widgetLibrary.md WG4.1, WG5.1; `gridElement.md` G1.6,
// G7.8, G9): a form's embedded table of related records, driven by list
// models. The stored rows are a list model filled through the form's data
// source (`FormDataSource.rows` with the form's values, the user's sort and
// column filters); the pending rows (a record without id, WG4.4) come from
// the form's pending list model, filtered client-side (`columnFilters.md`
// CF1.5.1) and sorted (CF2.5) like the server does; their dotted columns
// are resolved through the data source (G7.8). Saved rows are edited
// through [FormGrid.onEditAction] and deleted at once after a confirmation
// ([FormGrid.onDeleteAction], bug-fix plan B6); pending rows can only be
// removed. Moved out of the form renderer in phase WB3b, behaviour, test
// IDs and words unchanged.
//
// The Table's slots (renderables.md RN2.8, RN15.16 "3-8 built"; phase 3-8):
// [FormGrid.title] replaces the code in the header, [FormGrid.headerActions]
// (stored extra Actions of the actions slot) stand beside the "+",
// [FormGrid.rowActions] (stored extra row Actions) get a column of their own
// at the row's end, [FormGrid.empty] replaces "No entries." and
// [FormGrid.footer] stands under the rows. Rows whose cells hold an Each
// shown as a table grow to their content (P41 A, [rowHeightFor]).

import 'package:flutter/material.dart';
import 'package:trina_grid/trina_grid.dart';

import '../../core/form_data_source.dart';
import '../../core/list_model.dart';
import '../../core/models/column_filter_meta.dart';
import '../../core/models/data_form_element.dart';
import '../../core/models/editor_stack.dart';
import '../../core/record_model.dart';
import '../../theme/app_theme.dart';
import '../../theme/field_colors.dart';
import '../action_button.dart';
import '../filters/column_filter_input.dart';
import '../filters/debouncer.dart';
import '../filters/filter_focus.dart';
import '../filters/like_pattern.dart';
import '../test_id.dart';
import 'column_sort.dart';
import 'rendered_cell.dart';
import 'trina_grid_adapter.dart';
import 'trina_grid_theme.dart';

class FormGrid extends StatefulWidget {
  final String label;
  final String dataFormCode;
  final String elementCode;

  /// The form's record; null for a new record: then the table shows only
  /// its pending rows and asks the server for none.
  final int? entityId;

  /// Where the stored rows, the column filters and the pending rows'
  /// dotted columns come from.
  final FormDataSource dataSource;

  /// The form's values, read when the rows are fetched (the table's
  /// filter may name the parent's fields).
  final Map<String, dynamic> values;
  final List<GridTableColumn> tableColumns;
  final String addTooltip;
  final VoidCallback? onAddRow;
  final void Function(int entityId)? onEditAction;
  /// Deletes a saved row at once; null on success, else the error text.
  final Future<String?> Function(int entityId)? onDeleteAction;

  /// The form's pending rows (all its tables, widgetLibrary.md WG4.4);
  /// the grid shows the [PendingChild]s of [elementCode].
  final ListModel<RecordModel> pending;

  /// Removes this table's pending row [index] (counted within this table).
  final void Function(int index)? onRemovePending;

  /// The stored rows' list model; null: the grid keeps its own.
  final ListModel<Map<String, Object?>>? rows;

  /// The title slot's drawing (phase 3-8); null: the [label].
  final Widget? title;

  /// Extra buttons of the actions slot (phase 3-8), before the "+".
  final List<Widget> headerActions;

  /// Extra row actions of the rowActions slot (phase 3-8), drawn for every
  /// saved row in a column at the row's end.
  final List<GridRowAction> rowActions;

  /// The empty slot's drawing (phase 3-8); null: "No entries."
  final Widget? empty;

  /// The footer slot's drawing (phase 3-8), under the rows; null: none.
  final Widget? footer;

  /// Draw the delete icon at a saved row's end when [onDeleteAction] is set
  /// (phase 3-8: false when only a stored row Action deletes).
  final bool deleteIcon;

  /// A fixed height for the whole table (phase 3-9, renderables.md RN4: its
  /// share in a form that fills the window): the rows scroll inside; null:
  /// as high as its rows (as before).
  final double? height;

  const FormGrid({
    super.key,
    required this.label,
    required this.dataFormCode,
    required this.elementCode,
    this.entityId,
    required this.dataSource,
    required this.values,
    required this.tableColumns,
    this.addTooltip = 'Add',
    this.onAddRow,
    this.onEditAction,
    this.onDeleteAction,
    required this.pending,
    this.onRemovePending,
    this.rows,
    this.title,
    this.headerActions = const [],
    this.rowActions = const [],
    this.empty,
    this.footer,
    this.deleteIcon = true,
    this.height,
  });

  @override
  State<FormGrid> createState() => _FormGridState();
}

/// A stored extra Action of a Table's row actions slot (phase 3-8): its
/// code (test id `grid.<form>.<table>.row.<id>.action.<code>`), its word and
/// what it runs on a saved row: [delete] the table's delete (after the same
/// confirmation as the row's delete icon), else [onRun] (the row form);
/// [destructive] draws it in the destructive colour.
class GridRowAction {
  /// Creates a row action.
  const GridRowAction({required this.code, required this.label, this.onRun, this.delete = false,
      this.destructive = false});

  /// The Action's code.
  final String code;

  /// The button's word.
  final String label;

  /// Runs it for the saved row with this id (not for [delete]).
  final void Function(int rowId)? onRun;

  /// Deletes the row through the table's delete.
  final bool delete;

  /// Drawn in the destructive colour.
  final bool destructive;
}

class _FormGridState extends State<FormGrid> {
  // The stored rows (widgetLibrary.md WG4.1): the caller's list model or
  // the grid's own, filled through FormDataSource.rows.
  ListModel<Map<String, Object?>>? _ownRows;
  ListModel<Map<String, Object?>> get _rows => widget.rows ?? (_ownRows ??= ListModel());

  // This table's pending rows (gridElement.md G7.8, widgetLibrary.md
  // WG4.4): the entries of the form's pending list model added in this
  // table, in their order; the remove index counts within this list.
  List<PendingChild> _pendingRows = const [];

  List<PendingChild> _pendingOf(ListModel<RecordModel> model) => [
        for (final p in model.items)
          if (p is PendingChild && p.sourceElementCode == widget.elementCode) p,
      ];

  bool _loading = false;
  String? _error;
  // Backend baseline count: rows matching the effective filter with the
  // userFilter stripped. Drives the (N of M) row-count badge per
  // gridElement.md G1.6.9. The visible-count side of the badge reads
  // _trinaRows.length directly (embedded GRIDs fetch all rows — no
  // pagination per G1.6.8 — so totalCount and items.length agree).
  int _baselineTotal = 0;
  // Set by the first successful fetch: only the first load shows the
  // spinner in the table body; a refetch keeps the previous state
  // (G1.6.5).
  bool _firstLoadDone = false;

  // Per-column sort state (single column, replaces provider sortFields).
  String? _sortColumnKey;
  SortDirection? _sortDirection;

  // Column-filter state. Metadata fetched once on mount; controllers persist
  // across rebuilds so TextField focus is preserved during typing.
  Map<String, ColumnFilterMeta> _columnMeta = const {};
  final Map<String, dynamic> _columnFilters = {};
  final Map<String, TextEditingController> _filterControllers = {};
  // Focus nodes by the same keys, kept across remounts (G1.6.10).
  final FilterFieldFocus _filterFocus = FilterFieldFocus();
  // One debouncer per column: typing in a second column within 300 ms
  // must not cancel the first column's pending filter (bug-fix plan B2).
  final Map<String, Debouncer> _filterDebouncers = {};
  int _fetchSeq = 0;

  // TrinaGrid integration. Same pattern as `app_view.dart` ENTITY_LIST:
  // rows pushed via `rows` prop, generation key forces remount per fetch
  // (rationale documented in `app_view.dart`). Reactive header (sort glyph,
  // filter input) refreshes via the GridRebuildTrigger. Always remount
  // through [_remountGrid], which carries the filter focus across.
  List<TrinaRow> _trinaRows = const [];
  int _gridGeneration = 0;
  final GridRebuildTrigger _gridRebuildTrigger = GridRebuildTrigger();

  /// Bumps the grid key (remount, see above); the filter being typed in
  /// keeps its focus and cursor (gridElement.md G1.6.10). Call inside
  /// `setState`.
  void _remountGrid() {
    _filterFocus.beforeRemount(_filterControllers);
    _gridGeneration++;
  }

  // G7.8 — Pending-row dot-path resolution cache. Keyed by
  // pendingRowIndex → columnKey → leafId / display string. Populated lazily
  // when new pending rows appear (didUpdateWidget); dropped when pending
  // rows are removed. Filter / sort / display read via _effectiveValue and
  // _effectiveDisplay helpers.
  final Map<int, Map<String, dynamic>> _pendingDotPathValues = {};
  final Map<int, Map<String, String>> _pendingDotPathDisplays = {};
  int _dotPathFetchSeq = 0;

  @override
  void dispose() {
    widget.pending.removeListener(_onPendingChanged);
    _rows.removeListener(_onRowsChanged);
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

  /// Builds TrinaRows for pending children (un-saved entries), tagging
  /// each with metadata so the cell renderer knows to apply the
  /// pending styling (italic text, amber background, pending badge on
  /// the first cell of the first row, remove icon instead of edit/delete).
  ///
  /// Pending rows are subject to the same column-filter predicates as
  /// committed rows, evaluated client-side per columnFilters.md CF1.5.1,
  /// and reordered by the active sort per CF2.5. Dot-path column values
  /// (e.g. `author.publisher`) come from the G7.8 resolution
  /// cache populated lazily on pending-row addition. The original index
  /// is preserved on each surviving row so the "remove pending" action
  /// keeps targeting the right entry — `MapEntry.key` carries it
  /// through both filter and sort steps.
  List<TrinaRow> _buildPendingTrinaRows() {
    final fieldKeys = widget.tableColumns.map((c) => c.key).toList();
    final filtered = _pendingRows
        .asMap()
        .entries
        .where((entry) => _pendingMatchesFilters(entry.key, entry.value))
        .toList();
    final cmp = _comparatorForActiveSort();
    if (cmp != null) {
      filtered.sort(cmp);
    }
    return filtered.map((entry) {
      final i = entry.key;
      final pending = entry.value;
      final entityForRow = <String, dynamic>{};
      for (final key in fieldKeys) {
        entityForRow[key] = _effectiveDisplay(i, pending, key);
      }
      return buildTrinaRow(
        entity: entityForRow,
        fieldKeys: fieldKeys,
        metadata: {'pending': true, 'pendingIndex': i},
      );
    }).toList();
  }

  /// G7.8 — effective value for filter / sort: cached dot-path
  /// resolution if `columnKey` is a dot-path, else the direct field
  /// value from `pending.values`. Returns null when the cache hasn't
  /// resolved yet OR the row legitimately has no value at this key.
  dynamic _effectiveValue(int pendingIndex, PendingChild pending, String columnKey) {
    if (columnKey.contains('.')) {
      return _pendingDotPathValues[pendingIndex]?[columnKey];
    }
    return pending.values[columnKey];
  }

  /// G7.8 — effective display string for cell rendering: cached
  /// dot-path display if `columnKey` is a dot-path, else
  /// `pending.displayValues[k] ?? pending.values[k]` (direct columns
  /// already have a display string captured at child-editor save time).
  dynamic _effectiveDisplay(int pendingIndex, PendingChild pending, String columnKey) {
    if (columnKey.contains('.')) {
      return _pendingDotPathDisplays[pendingIndex]?[columnKey];
    }
    return pending.displayValues[columnKey] ?? pending.values[columnKey];
  }

  /// CF2.5 — Comparator for the currently-active sort column / direction,
  /// or null when no sort is active (rows render in insertion order).
  /// Null cell values land last under ASC, first under DESC per CF2.5.2.
  /// Dot-path column values come from the G7.8 resolution cache via
  /// [_effectiveValue]; the comparator therefore takes
  /// `MapEntry<int, PendingChild>` so it has both the index (for cache
  /// lookup) and the row.
  Comparator<MapEntry<int, PendingChild>>? _comparatorForActiveSort() {
    final colKey = _sortColumnKey;
    final dir = _sortDirection;
    if (colKey == null || dir == null) return null;
    final meta = _columnMeta[colKey];
    if (meta == null) return null;
    final ascending = dir == SortDirection.asc;
    // A related record sorts by the text it shows, like the backend does
    // with the renderer's sort fields (bug-fix plan B5), not by its id.
    final byText = meta.filterType == ColumnFilterType.entityRef;
    return (a, b) {
      final va = byText
          ? _effectiveDisplay(a.key, a.value, colKey)
          : _effectiveValue(a.key, a.value, colKey);
      final vb = byText
          ? _effectiveDisplay(b.key, b.value, colKey)
          : _effectiveValue(b.key, b.value, colKey);
      if (va == null && vb == null) return 0;
      if (va == null) return ascending ? 1 : -1;
      if (vb == null) return ascending ? -1 : 1;
      final base = _compareNonNull(va, vb, byText ? ColumnFilterType.string : meta.filterType);
      return ascending ? base : -base;
    };
  }

  /// G7.8 — fetches dot-path resolutions for the given pending rows.
  /// One batched POST that covers all (pendingRowIndex × dot-path column)
  /// combinations. Cache is updated on response; out-of-date responses
  /// (sequence-number stale) are silently discarded.
  Future<void> _fetchDotPathResolutionsForPending(List<int> pendingIndices) async {
    if (pendingIndices.isEmpty) return;
    if (widget.dataFormCode.isEmpty || widget.elementCode.isEmpty) return;

    // Identify the dot-path columns we need to resolve. We only resolve
    // columns whose key contains a dot — direct-column display values are
    // already captured at child-editor save time.
    final dotPathColumns = <Map<String, Object?>>[];
    for (final col in widget.tableColumns) {
      if (!col.key.contains('.')) continue;
      dotPathColumns.add({
        'columnKey': col.key,
        if (col.entityRendererRef != null) 'rendererRef': col.entityRendererRef,
      });
    }
    if (dotPathColumns.isEmpty) return;

    // Build directValues from the requested pending rows. For each row,
    // include all direct-field entries with non-null IDs. The backend uses
    // the column's first-segment to pick the right entry.
    final directValues = <Map<String, Object?>>[];
    for (final i in pendingIndices) {
      if (i >= _pendingRows.length) continue;
      final p = _pendingRows[i];
      for (final entry in p.values.entries) {
        if (entry.key.contains('.')) continue;        // skip dot-path keys
        final v = entry.value;
        if (v == null) continue;
        final n = v is num ? v.toInt() : int.tryParse(v.toString());
        if (n == null) continue;
        directValues.add({
          'pendingRowIndex': i,
          'fieldName': entry.key,
          'id': n,
        });
      }
    }
    if (directValues.isEmpty) return;

    final mySeq = ++_dotPathFetchSeq;
    try {
      final entries = await widget.dataSource.resolvePendingPaths(widget.elementCode,
          directValues: directValues, pathColumns: dotPathColumns);
      if (mySeq != _dotPathFetchSeq || !mounted) return;
      setState(() {
        for (final e in entries) {
          final idx = (e['pendingRowIndex'] as num).toInt();
          final colKey = e['columnKey'] as String;
          final leafId = e['leafId'];
          final display = e['displayValue'] as String?;
          _pendingDotPathValues.putIfAbsent(idx, () => {})[colKey] =
              leafId is num ? leafId.toInt() : leafId;
          if (display != null) {
            _pendingDotPathDisplays.putIfAbsent(idx, () => {})[colKey] = display;
          }
        }
        _remountGrid();     // remount TrinaGrid with newly-populated cells
      });
    } catch (e, st) {
      if (mySeq != _dotPathFetchSeq || !mounted) return;
      debugPrint('[G7.8] resolveDotPathValues failed: $e\n$st');
    }
  }

  /// CF2.5.1 — per-type comparator on non-null cell values, mirroring
  /// the server's ORDER BY semantics for each ColumnFilterType.
  static int _compareNonNull(
      dynamic va, dynamic vb, ColumnFilterType type) {
    switch (type) {
      case ColumnFilterType.string:
        return va
            .toString()
            .toLowerCase()
            .compareTo(vb.toString().toLowerCase());
      case ColumnFilterType.number:
      case ColumnFilterType.entityRef:
        final na = va is num ? va : num.tryParse(va.toString()) ?? 0;
        final nb = vb is num ? vb : num.tryParse(vb.toString()) ?? 0;
        return na.compareTo(nb);
      case ColumnFilterType.date:
      case ColumnFilterType.yearMonth:
      case ColumnFilterType.datetime:
        // ISO date / yearMonth strings sort lexicographically; same trick
        // the backend's ORDER BY relies on for these column types.
        return va.toString().compareTo(vb.toString());
      case ColumnFilterType.boolean:
        final ba = va is bool
            ? va
            : va.toString().toLowerCase() == 'true';
        final bb = vb is bool
            ? vb
            : vb.toString().toLowerCase() == 'true';
        if (ba == bb) return 0;
        return ba ? 1 : -1;          // false < true
      case ColumnFilterType.entityEnum:
        return va.toString().compareTo(vb.toString());
      default:
        return 0;
    }
  }

  /// True iff the pending row passes every active column filter,
  /// matching server-side predicate semantics (columnFilters.md CF1.5.1).
  /// Missing values fail the predicate (mirrors SQL's NULL-LIKE-anything
  /// → UNKNOWN → false). Dot-path column values come from the G7.8
  /// resolution cache via [_effectiveValue].
  bool _pendingMatchesFilters(int pendingIndex, PendingChild pending) {
    for (final entry in _columnFilters.entries) {
      final key = entry.key;
      final filterValue = entry.value;
      final meta = _columnMeta[key];
      if (meta == null) continue;
      final cellValue = _effectiveValue(pendingIndex, pending, key);
      if (!_cellMatchesFilter(cellValue, filterValue, meta.filterType)) {
        return false;
      }
    }
    return true;
  }

  bool _cellMatchesFilter(
      dynamic cellValue, dynamic filterValue, ColumnFilterType type) {
    switch (type) {
      case ColumnFilterType.string:
        if (filterValue is! String || filterValue.isEmpty) return true;
        if (cellValue == null) return false;
        return cellValue
            .toString()
            .toLowerCase()
            .contains(filterValue.toLowerCase());
      case ColumnFilterType.number:
        return _matchesNumberRange(cellValue, filterValue);
      case ColumnFilterType.date:
      case ColumnFilterType.yearMonth:
      case ColumnFilterType.datetime:
        return _matchesStringRange(cellValue, filterValue);
      case ColumnFilterType.boolean:
        if (filterValue is! bool) return true;
        if (cellValue == null) return false;
        if (cellValue is bool) return cellValue == filterValue;
        final s = cellValue.toString().toLowerCase();
        return (filterValue ? s == 'true' : s == 'false');
      case ColumnFilterType.entityEnum:
        if (filterValue is! String || filterValue.isEmpty) return true;
        if (cellValue == null) return false;
        return cellValue.toString() == filterValue;
      case ColumnFilterType.entityRef:
        if (filterValue is! Map || filterValue['id'] == null) return true;
        if (cellValue == null) return false;
        return cellValue.toString() == filterValue['id'].toString();
      default:
        return true;
    }
  }

  bool _matchesNumberRange(dynamic cellValue, dynamic filterValue) {
    if (filterValue is! Map) return true;
    final fromStr = filterValue['from'];
    final toStr = filterValue['to'];
    final hasFrom = fromStr is String && fromStr.isNotEmpty;
    final hasTo = toStr is String && toStr.isNotEmpty;
    if (!hasFrom && !hasTo) return true;
    if (cellValue == null) return false;
    final cellNum = cellValue is num
        ? cellValue
        : num.tryParse(cellValue.toString());
    if (cellNum == null) return false;
    if (hasFrom) {
      final from = num.tryParse(fromStr);
      if (from != null && cellNum < from) return false;
    }
    if (hasTo) {
      final to = num.tryParse(toStr);
      if (to != null && cellNum > to) return false;
    }
    return true;
  }

  bool _matchesStringRange(dynamic cellValue, dynamic filterValue) {
    // ISO date / yearMonth strings sort lexicographically — same trick
    // the backend relies on for these column types.
    if (filterValue is! Map) return true;
    final from = filterValue['from'];
    final to = filterValue['to'];
    final hasFrom = from is String && from.isNotEmpty;
    final hasTo = to is String && to.isNotEmpty;
    if (!hasFrom && !hasTo) return true;
    if (cellValue == null) return false;
    final cellStr = cellValue.toString();
    if (hasFrom && cellStr.compareTo(from) < 0) return false;
    if (hasTo && cellStr.compareTo(to) > 0) return false;
    return true;
  }

  /// Effective rows for the GRID — pending when the parent isn't saved
  /// yet, committed otherwise. Mutually exclusive in current behaviour.
  List<TrinaRow> _effectiveRows() {
    if (widget.entityId == null) {
      return _buildPendingTrinaRows();
    }
    return _trinaRows.toList();
  }

  Color _rowColor(TrinaRowColorContext ctx) {
    if (ctx.row.metadata?['pending'] == true) {
      return FieldColors.of(context).pendingRow;
    }
    // Preserve zebra striping for committed rows — rowColorCallback
    // overrides TrinaGridStyleConfig.evenRowColor / oddRowColor, so we
    // re-implement the alternation here. First row (rowIdx 0) white,
    // second row tinted, matching the ENTITY_LIST surface.
    final colors = FieldColors.of(context);
    return ctx.rowIdx.isEven ? colors.tableRow : colors.tableStripe;
  }

  Future<void> _confirmDelete(int rowId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete row'),
        // A saved row is deleted at once, not when the form is saved
        // (bug-fix plan B6: stays immediate, said clearly).
        content: const Text('This row is deleted from the database now, '
            'even if you leave the form without saving.'),
        actions: [
          testId('dialog.cancel', TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          )),
          testId('dialog.confirm', TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: FieldColors.of(ctx).destructive),
            child: const Text('Delete'),
          )),
        ],
      ),
    );
    if (confirmed == true && widget.onDeleteAction != null) {
      final error = await widget.onDeleteAction!(rowId);
      if (!mounted) return;
      if (error == null) {
        _fetchData();
      } else {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
          content: testId('grid.deleteError', Text('Could not delete the row: $error')),
        ));
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _pendingRows = _pendingOf(widget.pending);
    widget.pending.addListener(_onPendingChanged);
    _rows.addListener(_onRowsChanged);
    _fetchColumnMeta();
    if (widget.entityId != null) {
      _fetchData();
    }
    // G7.8 — resolve dot-paths for any pending rows already present at
    // mount time (rare but possible: navigating away from the GRID and
    // back while the parent is still unsaved would re-mount with pending
    // rows already in the pending list model).
    if (_pendingRows.isNotEmpty) {
      _fetchDotPathResolutionsForPending(
          [for (int i = 0; i < _pendingRows.length; i++) i]);
    }
  }

  @override
  void didUpdateWidget(FormGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.pending, widget.pending)) {
      oldWidget.pending.removeListener(_onPendingChanged);
      widget.pending.addListener(_onPendingChanged);
      _onPendingChanged();
    }
    if (!identical(oldWidget.rows, widget.rows)) {
      (oldWidget.rows ?? _ownRows)?.removeListener(_onRowsChanged);
      _rows.addListener(_onRowsChanged);
      _onRowsChanged();
    }
  }

  /// The stored rows changed (an answer arrived): new TrinaRows, remount.
  void _onRowsChanged() {
    if (!mounted) return;
    final fieldKeys = widget.tableColumns.map((c) => c.key).toList();
    setState(() {
      _trinaRows = _rows.items
          .map((e) => buildTrinaRow(entity: Map<String, dynamic>.of(e), fieldKeys: fieldKeys))
          .toList();
      _remountGrid();
    });
  }

  /// The pending list model changed (Add / Remove pending).
  void _onPendingChanged() {
    if (!mounted) return;
    final oldLen = _pendingRows.length;
    _pendingRows = _pendingOf(widget.pending);
    // Pending rows are owned by the form; when this table's list grows or
    // shrinks (Add / Remove pending), bump the generation so the keyed
    // TrinaGrid remounts with the fresh row set, AND fire the rebuild
    // trigger so any open ENTITY_REF picker dismisses (CF3.4.4
    // *Open-picker invalidation* — pending list mutation changes the
    // candidate set).
    final newLen = _pendingRows.length;
    if (oldLen != newLen) {
      setState(_remountGrid);
      _gridRebuildTrigger.bump();
      // G7.8 — handle the cache for added vs removed indices.
      if (newLen > oldLen) {
        // New pending rows appeared at the end (the typical case — child
        // editor save appends). Fetch dot-path resolutions for them.
        final newIndices = [for (int i = oldLen; i < newLen; i++) i];
        _fetchDotPathResolutionsForPending(newIndices);
      } else {
        // Pending row(s) removed — drop cache entries beyond the new length.
        // Indices for surviving rows stay valid (removal happens at the end
        // in current behaviour; if mid-list removal becomes possible, this
        // logic would need reconsidering).
        for (int i = newLen; i < oldLen; i++) {
          _pendingDotPathValues.remove(i);
          _pendingDotPathDisplays.remove(i);
        }
      }
    } else {
      setState(() {});
    }
  }

  Future<void> _fetchColumnMeta() async {
    try {
      final list = await widget.dataSource.columnFilters(widget.elementCode);
      debugPrint('[columnFilterMetadata GRID] dataFormCode=${widget.dataFormCode} '
          'elementCode=${widget.elementCode} → ${list.length} entries: '
          '${list.map((m) => "${m.columnKey}=${m.filterType}").join(', ')}');
      debugPrint('[columnFilterMetadata GRID] frontend column keys: '
          '${widget.tableColumns.map((c) => c.key).join(", ")}');
      final next = <String, ColumnFilterMeta>{};
      for (final meta in list) {
        next[meta.columnKey] = meta;
      }
      if (!mounted) return;
      setState(() => _columnMeta = next);
    } catch (e, st) {
      debugPrint('[columnFilterMetadata GRID] FAILED for '
          '${widget.dataFormCode}/${widget.elementCode}: $e\n$st');
      if (!mounted) return;
      setState(() => _columnMeta = const {});
    }
  }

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

  void _onColumnFilterChanged(String columnKey, dynamic value) {
    setState(() {
      if (value == null || (value is String && value.isEmpty)) {
        _columnFilters.remove(columnKey);
      } else {
        _columnFilters[columnKey] = value;
      }
    });
    _gridRebuildTrigger.bump();
    _refreshAfterFilterOrSortChange();
  }

  void _clearColumnFilters() {
    if (_columnFilters.isEmpty) return;
    for (final controller in _filterControllers.values) {
      controller.clear();
    }
    setState(() {
      _columnFilters.clear();
    });
    _gridRebuildTrigger.bump();
    _refreshAfterFilterOrSortChange();
  }

  /// In edit mode, refetch from the backend (the userFilter / userSort just
  /// changed). In create-new mode there is no backend query (entityId is
  /// null and the GraphQL schema rejects null entityId); just bump the
  /// generation so the keyed TrinaGrid remounts with the freshly-filtered
  /// pending rows from `_effectiveRows()`. Per columnFilters.md CF1.5.1 the
  /// pending-row filter is purely client-side — no round-trip needed.
  void _refreshAfterFilterOrSortChange() {
    if (widget.entityId != null) {
      _fetchData();
    } else {
      setState(_remountGrid);
    }
  }

  TextEditingController _ensureController(String columnKey, [String subkey = '']) {
    return _filterControllers.putIfAbsent(
        '$columnKey:$subkey', () => TextEditingController());
  }

  Widget? _buildFilterInputFor(GridTableColumn col) {
    final meta = _columnMeta[col.key];
    if (meta == null) return null;
    final input = buildColumnFilterInput(
      meta: meta,
      currentValue: _columnFilters[col.key],
      acquireController: (subkey) => _ensureController(col.key, subkey),
      acquireFocusNode: (subkey) => _filterFocus.node('${col.key}:$subkey'),
      debouncer: _filterDebouncers.putIfAbsent(col.key, Debouncer.new),
      onChanged: _onColumnFilterChanged,
      dataFormCode: widget.dataFormCode,
      elementCode: widget.elementCode,
      // CF3.4.3 — pass user-filter tree, parent editor entity, and the
      // dismiss trigger so the picker can run the inner DISTINCT correctly
      // and close on other-column filter changes.
      userFilter: _composeUserFilter(),
      editorEntityId: widget.entityId,
      dismissTrigger: _gridRebuildTrigger,
      // CF3.4.4 — pending rows' direct ENTITY_REF field values augment
      // the picker's candidate set in create-new mode. Computed once
      // per build, reused across all pickers on this GRID.
      pendingRowDirectValues: _pendingRowDirectValues(),
      // CF3.4.6 — pending rows' direct ENUM field values augment the
      // dropdown options in create-new mode.
      pendingRowEnumValues: _pendingRowEnumValues(),
    );
    return input == null
        ? null
        : testId('filter.${widget.dataFormCode}.${widget.elementCode}.${col.key}', input);
  }

  /// CF3.4.4 — collects, for each direct ENTITY_REF column on the row
  /// entity, the IDs the pending rows reference at that field. Drops
  /// nulls, dedupes locally. Returns an empty list when no pending rows
  /// or no direct ENTITY_REF columns exist; the picker treats null/empty
  /// the same way (no augmentation).
  List<Map<String, dynamic>> _pendingRowDirectValues() {
    if (_pendingRows.isEmpty) return const [];
    final result = <Map<String, dynamic>>[];
    for (final entry in _columnMeta.entries) {
      final key = entry.key;
      if (entry.value.filterType != ColumnFilterType.entityRef) continue;
      // Dot-path column keys are handled by the backend (it walks the
      // remainder over the first-segment target type) — we only send
      // direct field values here.
      if (key.contains('.')) continue;
      final ids = <int>{};
      for (final p in _pendingRows) {
        final v = p.values[key];
        if (v == null) continue;
        final n = v is num ? v.toInt() : int.tryParse(v.toString());
        if (n != null) ids.add(n);
      }
      if (ids.isNotEmpty) {
        result.add({'fieldName': key, 'ids': ids.toList()});
      }
    }
    return result;
  }

  /// CF3.4.6 — collects, for each direct ENUM column on the row entity,
  /// the constant names the pending rows carry at that field. Drops nulls,
  /// dedupes locally. Returns an empty list when no pending rows or no
  /// direct ENUM columns exist; the backend treats null/empty the same
  /// way (no augmentation).
  List<Map<String, dynamic>> _pendingRowEnumValues() {
    if (_pendingRows.isEmpty) return const [];
    final result = <Map<String, dynamic>>[];
    for (final entry in _columnMeta.entries) {
      final key = entry.key;
      if (entry.value.filterType != ColumnFilterType.entityEnum) continue;
      // Dot-path enum columns are not augmented by pending direct fields.
      if (key.contains('.')) continue;
      final values = <String>{};
      for (final p in _pendingRows) {
        final v = p.values[key];
        if (v == null) continue;
        values.add(v.toString());
      }
      if (values.isNotEmpty) {
        result.add({'fieldName': key, 'values': values.toList()});
      }
    }
    return result;
  }

  bool get _anyColumnFilterable {
    for (final c in widget.tableColumns) {
      if (_buildFilterInputFor(c) != null) return true;
    }
    return false;
  }

  /// Builds the full column list for the GRID:
  /// `[edit-action?, ...data, delete-action?]`. Only present when the
  /// corresponding handler is configured. Pending rows render the
  /// "remove" (×) icon in the delete column and a "pending" badge on
  /// the first cell of the first pending data column.
  List<TrinaColumn> _buildAllTrinaColumns() {
    final cols = <TrinaColumn>[];
    final hasEdit = widget.onEditAction != null;
    final hasDelete = widget.onDeleteAction != null && widget.deleteIcon;
    final hasRemove = widget.onRemovePending != null;
    final hasTrailing = hasDelete || hasRemove;

    if (hasEdit) {
      cols.add(buildTrinaActionColumn(
        field: '__edit',
        width: 40,
        cellRenderer: (ctx) {
          final entity = entityFromRow(ctx.row);
          final isPending = ctx.row.metadata?['pending'] == true;
          if (isPending) return const SizedBox.shrink();
          final rowId = (entity?['id'] as num?)?.toInt();
          if (rowId == null) return const SizedBox.shrink();
          return testId('grid.${widget.dataFormCode}.${widget.elementCode}.row.$rowId.edit', Center(
            child: AppTheme.actionIcon(
              icon: Icons.edit, tooltip: 'Edit',
              onTap: () => widget.onEditAction!(rowId),
            ),
          ));
        },
      ));
    }

    for (var i = 0; i < widget.tableColumns.length; i++) {
      final col = widget.tableColumns[i];
      final isFirstDataColumn = i == 0;
      final isLastDataColumn = i == widget.tableColumns.length - 1;
      cols.add(buildTrinaColumn(
        columnKey: col.key,
        header: col.header,
        rebuildOn: _gridRebuildTrigger,
        getIsSortActive: () => _sortColumnKey == col.key,
        getSortDirection: () =>
            _sortColumnKey == col.key ? _sortDirection : null,
        onSortToggle: _onSortToggle,
        buildFilterInput: () => _buildFilterInputFor(col),
        enableResize: !(isLastDataColumn && hasTrailing),
        cellRenderer: _dataCellRenderer(col, isFirstDataColumn: isFirstDataColumn),
        testIdScope: '${widget.dataFormCode}.${widget.elementCode}',
        widthScope: '${widget.dataFormCode}.${widget.elementCode}',
      ));
    }

    if (hasTrailing) {
      cols.add(buildTrinaActionColumn(
        field: '__delete',
        width: 40,
        cellRenderer: (ctx) {
          final entity = entityFromRow(ctx.row);
          final isPending = ctx.row.metadata?['pending'] == true;
          if (isPending) {
            if (!hasRemove) return const SizedBox.shrink();
            final pendingIndex = ctx.row.metadata!['pendingIndex'] as int;
            return testId('grid.${widget.dataFormCode}.${widget.elementCode}.pending.$pendingIndex.remove', Center(
              child: ActionButton(
                action: literalAction('Remove', () async => widget.onRemovePending!(pendingIndex), icon: 'remove'),
                kind: ActionButtonKind.cellIcon,
              ),
            ));
          }
          if (!hasDelete) return const SizedBox.shrink();
          final rowId = (entity?['id'] as num?)?.toInt();
          if (rowId == null) return const SizedBox.shrink();
          return testId('grid.${widget.dataFormCode}.${widget.elementCode}.row.$rowId.delete', Center(
            child: AppTheme.actionIcon(
              icon: Icons.delete, tooltip: 'Delete',
              onTap: () => _confirmDelete(rowId),
            ),
          ));
        },
      ));
    }

    if (widget.rowActions.isNotEmpty) {
      cols.add(buildTrinaActionColumn(
        field: '__rowActions',
        width: 16.0 + 96.0 * widget.rowActions.length,
        cellRenderer: (ctx) {
          final entity = entityFromRow(ctx.row);
          if (ctx.row.metadata?['pending'] == true) return const SizedBox.shrink();
          final rowId = (entity?['id'] as num?)?.toInt();
          if (rowId == null) return const SizedBox.shrink();
          return Row(children: [
            for (final a in widget.rowActions)
              Flexible(child: testId('grid.${widget.dataFormCode}.${widget.elementCode}.row.$rowId.action.${a.code}', TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: a.destructive ? FieldColors.of(context).destructive : null,
                  visualDensity: VisualDensity.compact,
                  minimumSize: Size.zero,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                ),
                onPressed: a.delete
                    ? (widget.onDeleteAction == null ? null : () => _confirmDelete(rowId))
                    : () => a.onRun?.call(rowId),
                child: Text(a.label, overflow: TextOverflow.ellipsis, maxLines: 1),
              ))),
          ]);
        },
      ));
    }

    return cols;
  }

  TrinaColumnRenderer _dataCellRenderer(
    GridTableColumn col, {
    required bool isFirstDataColumn,
  }) {
    return (ctx) {
      final entity = entityFromRow(ctx.row);
      final isPending = ctx.row.metadata?['pending'] == true;
      final text = cellDisplayText(entity?[col.key]);
      final showBadge = isPending && ctx.rowIdx == 0 && isFirstDataColumn;
      final rowKey = isPending
          ? 'pending.${ctx.row.metadata?['pendingIndex']}'
          : 'row.${entity?['id']}';
      Widget withId(Widget w) => testId('grid.${widget.dataFormCode}.${widget.elementCode}.$rowKey.${col.key}', w);

      // A renderer column whose tree is more than text (renderables.md RN7.1,
      // phase 1b-8); pending rows have none
      final rendered = isPending ? null : renderedCellValue(entity, col.key);
      if (rendered != null && !showBadge) return withId(RenderedCell(rendered));

      Widget textCell() => Tooltip(
            message: text,
            waitDuration: const Duration(milliseconds: 600),
            child: Text(
              text,
              style: isPending
                  ? const TextStyle(fontStyle: FontStyle.italic)
                  : null,
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          );

      if (showBadge) {
        return withId(Row(children: [
          Flexible(child: textCell()),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: FieldColors.of(context).pendingBadge,
              borderRadius: BorderRadius.circular(3),
            ),
            child: const Text('pending', style: TextStyle(fontSize: 10)),
          ),
        ]));
      }
      return withId(Align(
        alignment: AlignmentDirectional.centerStart,
        child: textCell(),
      ));
    };
  }

  void _onSortToggle(String columnKey) {
    final isActive = _sortColumnKey == columnKey;
    final next = cycleSortDirection(_sortDirection, isActive: isActive);
    setState(() {
      _sortColumnKey = next == null ? null : columnKey;
      _sortDirection = next;
    });
    _gridRebuildTrigger.bump();
    _refreshAfterFilterOrSortChange();
  }

  /// Fills the stored rows through the data source (widgetLibrary.md
  /// WG4.1, WG5.1) with the form's values, the user's sort and column
  /// filters. Embedded GRIDs ask for no page size, so the backend treats it
  /// as "all rows" (gridElement.md G1.6.4); the unfiltered count drives the
  /// (N of M) row-count badge (G1.6.9). Only the latest call's answer
  /// counts.
  Future<void> _fetchData() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final mySeq = ++_fetchSeq;
    try {
      final sortKey = _sortColumnKey, sortDir = _sortDirection;
      final page = await widget.dataSource.rows(
        widget.elementCode,
        entityId: widget.entityId,
        values: widget.values,
        sort: sortKey != null && sortDir != null
            ? ListSort(sortKey, ascending: sortDir == SortDirection.asc)
            : null,
        filter: _composeUserFilter(),
      );
      if (mySeq != _fetchSeq || !mounted) return;
      _rows.setItems(page.items, total: page.total);
      setState(() {
        _baselineTotal = page.unfilteredTotal ?? page.items.length;
        _loading = false;
        _firstLoadDone = true;
      });
    } catch (e) {
      if (mySeq != _fetchSeq || !mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final borderColor = Theme.of(context).inputDecorationTheme.border
        is OutlineInputBorder
        ? (Theme.of(context).inputDecorationTheme.border as OutlineInputBorder)
            .borderSide.color
        : FieldColors.of(context).quietText;
    // 30 % lighter than the form-input border so the in-table separator
    // recedes a bit relative to the GRID's outer border.
    final separatorColor =
        Color.lerp(borderColor, FieldColors.of(context).tableRow, 0.3) ?? borderColor;

    return SizedBox(
      width: double.infinity,
      height: widget.height,
      // GRIDs use the same border colour as the form inputs around them
      // for visual consistency inside a DataForm editor.
      child: Card(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
          side: BorderSide(color: borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Panel header
            Container(
              width: double.infinity,
              padding: AppTheme.panelHeaderPadding,
              decoration: const BoxDecoration(
                color: AppTheme.panelHeaderBackground,
              ),
              child: Row(
                children: [
                  if (widget.title != null)
                    Flexible(child: testId('grid.${widget.dataFormCode}.${widget.elementCode}.title', widget.title!))
                  else
                    Text(widget.label, style: AppTheme.panelHeaderTitle),
                  if (_rowCountBadge() != null) ...[
                    const SizedBox(width: AppTheme.spacingSm),
                    Text(
                      _rowCountBadge()!,
                      style: TextStyle(color: FieldColors.of(context).secondaryText, fontSize: 13),
                    ),
                  ],
                  const Spacer(),
                  for (final a in widget.headerActions) ...[a, const SizedBox(width: AppTheme.spacingSm)],
                  if (widget.onAddRow != null)
                    testId('grid.${widget.dataFormCode}.${widget.elementCode}.add', ActionButton(
                      action: literalAction(widget.addTooltip, () async => widget.onAddRow!(), icon: 'add'),
                      kind: ActionButtonKind.icon,
                    ), keyed: true),
                  if (widget.onAddRow != null)
                    const SizedBox(width: AppTheme.spacingSm),
                  // Clear-filters is available whenever the GRID has any
                  // filterable columns (independent of entityId), because
                  // pending rows are filtered client-side too per
                  // columnFilters.md CF1.5.1.
                  if (_anyColumnFilterable)
                    testId('grid.${widget.dataFormCode}.${widget.elementCode}.clearFilters', IconButton(
                      icon: const Icon(Icons.filter_alt_off, size: AppTheme.iconSize),
                      tooltip: 'Clear filters',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: _hasActiveFilters ? _clearColumnFilters : null,
                    ), keyed: true),
                  if (_anyColumnFilterable)
                    const SizedBox(width: AppTheme.spacingSm),
                  // Reload icon swaps for a same-sized spinner during any
                  // refetch so users see "we're working" without the table
                  // flickering away (gridElement.md G1.6.5 — Option A).
                  if (widget.entityId != null)
                    testId('grid.${widget.dataFormCode}.${widget.elementCode}.reload', IconButton(
                      icon: _loading
                          ? const SizedBox(
                              width: AppTheme.iconSize,
                              height: AppTheme.iconSize,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh, size: AppTheme.iconSize),
                      tooltip: 'Reload',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: _loading ? null : _fetchData,
                    ), keyed: true),
                ],
              ),
            ),
          Container(height: 1, color: separatorColor),
          // Errors replace the grid (rare, recoverable via Retry).
          // Otherwise the GRID always renders — loading is signalled by
          // the toolbar Reload→spinner swap (G1.6.5 / Option A); the
          // empty-state message and the first-load spinner both render
          // inside TrinaGrid's noRowsWidget at the same single-row
          // height (G1.6.8).
          if (widget.entityId != null && _error != null)
            Padding(
              padding: const EdgeInsets.all(AppTheme.spacingMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Error: $_error', style: TextStyle(color: FieldColors.of(context).destructive)),
                  const SizedBox(height: AppTheme.spacingSm),
                  TextButton(onPressed: _fetchData, child: const Text('Retry')),
                ],
              ),
            )
          else
            // Sized host: TrinaGrid is a virtualised list and needs a
            // bounded parent. Height tracks the actual rendered row
            // count (gridElement.md G1.6.8); rowCount==0 reserves one
            // row for the empty/first-load state.
            _bodyHost(SizedBox(
              height: widget.height != null ? null : computeGridBodyHeight(
                rowCount: _effectiveRows().length,
                rowHeights: _effectiveRows().map((r) => r.height),
                headerHeight: _anyColumnFilterable
                    ? kTrinaColumnHeightWithFilter
                    : kTrinaColumnHeightNoFilter,
              ),
              width: double.infinity,
              child: testId('grid.${widget.dataFormCode}.${widget.elementCode}', TrinaGrid(
                key: ValueKey(
                    'grid:${widget.dataFormCode}:${widget.elementCode}:$_gridGeneration'),
                columns: _buildAllTrinaColumns(),
                rows: _effectiveRows(),
                rowWrapper: variableRowHeights(_effectiveRows()),
                rowColorCallback: _rowColor,
                configuration: trinaGridConfigForApp(
                  columnHeight: _anyColumnFilterable
                      ? kTrinaColumnHeightWithFilter
                      : kTrinaColumnHeightNoFilter,
                ),
                // First-load: rows haven't arrived yet, no pending rows
                // either → centred spinner sized to fit one row.
                // Steady-state empty: contextual "no entries" message, also
                // while a refetch runs (G1.6.5: the toolbar shows the
                // spinner). Swapping it for the spinner on every refetch
                // changed the grid's semantics tree, the browser moved the
                // focused filter input and took its focus (G1.6.10).
                noRowsWidget: _loading && !_firstLoadDone && _effectiveRows().isEmpty
                    ? const Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : Padding(
                        padding: const EdgeInsets.all(AppTheme.spacingMd),
                        child: widget.empty != null
                            ? testId('grid.${widget.dataFormCode}.${widget.elementCode}.empty', widget.empty!)
                            : Text(
                                widget.entityId == null
                                    ? 'No entries yet. Use + to add.'
                                    : 'No entries.',
                                style: TextStyle(color: FieldColors.of(context).quietText),
                              ),
                      ),
              )),
            )),
          if (widget.footer != null) ...[
            Container(height: 1, color: separatorColor),
            Padding(
              padding: AppTheme.panelHeaderPadding,
              child: testId('grid.${widget.dataFormCode}.${widget.elementCode}.footer', widget.footer!),
            ),
          ],
        ],
      ),
      ),
    );
  }

  /// The grid's host: with a fixed [FormGrid.height] it takes the room left
  /// by the header and the footer (phase 3-9).
  Widget _bodyHost(Widget body) => widget.height == null ? body : Expanded(child: body);

  /// Row-count badge per gridElement.md G1.6.9.
  /// `N = visibleCommitted + visiblePending`,
  /// `M = totalCommitted   + totalPending`. Returns null when both are
  /// zero (the empty-state message owns the slot).
  String? _rowCountBadge() {
    final visibleCommitted = widget.entityId == null ? 0 : _trinaRows.length;
    final totalCommitted = widget.entityId == null ? 0 : _baselineTotal;
    final visiblePending =
        widget.entityId == null ? _effectiveRows().length : 0;
    final totalPending =
        widget.entityId == null ? _pendingRows.length : 0;
    final n = visibleCommitted + visiblePending;
    final m = totalCommitted + totalPending;
    if (n == 0 && m == 0) return null;
    return n == m ? '($n)' : '($n of $m)';
  }
}
