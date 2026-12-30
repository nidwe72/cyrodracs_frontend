// The designer's tool sidebar (formDesigner.md DS3.6, DS4.16; parley FD7
// D, FD26 A; phase D1b): tab Fields (the fields of the form's entity with
// ✓ when an Input is bound to them and ▸ when not, links opened to the
// fields behind them, the reverse links as candidates for a Table; with a
// Table selected the fields of its row entity, for its columns), tab Pieces
// (the kinds that fit the selected place, from the kind descriptions and
// what the place holds, DS3.6, FD38 A; phase D2b), and the properties of
// the selected piece below. A reverse link whose entity has no form is
// greyed (FD36 A); a field behind a link drops as a display piece (FD46 A).

import 'package:flutter/material.dart';

import '../../widgets/test_id.dart';
import '../app_config_service.dart';
import '../config_kinds.dart';
import 'designer_canvas.dart';
import 'designer_model.dart';

class DesignerSidebar extends StatefulWidget {
  const DesignerSidebar({
    super.key,
    required this.form,
    this.slot,
    required this.service,
    required this.version,
    this.kinds,
    this.table,
    this.tableEntity,
    this.tool,
    required this.onTool,
    this.onDragStart,
    this.onDragEnd,
    required this.onAddColumn,
    required this.properties,
  });

  final DesignerForm form;

  /// The place the Pieces tab lists its kinds for (the selection's slot).
  final DesignerSlot? slot;
  final AppConfigService service;

  /// The configuration version: the fields are asked again after a step
  /// (their ✓ follow the Inputs).
  final String? version;
  final ConfigKinds? kinds;

  /// The selected Table (or the Table of the selected column): the Fields
  /// tab lists the fields of its row entity [tableEntity] for new columns.
  final DesignerBox? table;
  final String? tableEntity;

  final DesignerTool? tool;

  /// Starts (or with null ends) a pick-and-click tool.
  final void Function(DesignerTool? tool) onTool;

  /// A drag from the sidebar starts or ends (the canvas computes its places once).
  final void Function(DesignerTool tool)? onDragStart;
  final VoidCallback? onDragEnd;

  /// Adds a column for [path] of the row entity to [table].
  final void Function(DesignerBox table, String path) onAddColumn;

  /// The property panel of the selected piece.
  final Widget properties;

  @override
  State<DesignerSidebar> createState() => _DesignerSidebarState();
}

class _DesignerSidebarState extends State<DesignerSidebar> {
  bool _pieces = false;
  String _prefix = '';
  FormFieldProposals? _fields;
  String? _error;

  /// The table whose columns the Fields tab lists, and that list.
  String _columnPrefix = '';
  BindingProposalResponse? _columnFields;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(DesignerSidebar old) {
    super.didUpdateWidget(old);
    if (old.form.code != widget.form.code) _prefix = '';
    if (old.table?.id != widget.table?.id) _columnPrefix = '';
    if (old.form.code != widget.form.code || old.version != widget.version || old.table?.id != widget.table?.id) _load();
  }

  Future<void> _load() async {
    try {
      if (widget.table != null && widget.tableEntity != null) {
        final r = await widget.service.fetchBindingProposals(widget.tableEntity!, prefix: _columnPrefix);
        if (mounted) setState(() => _columnFields = r);
        return;
      }
      final r = await widget.service.fetchFormFields(widget.form.code, prefix: _prefix);
      if (mounted) {
        setState(() {
          _fields = r;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  void _open(String path) {
    setState(() {
      if (widget.table != null) {
        _columnPrefix = path;
      } else {
        _prefix = path;
      }
    });
    _load();
  }

  String _join(String prefix, String segment) => prefix.isEmpty ? segment : '$prefix.$segment';

  Widget _tabButton(String id, String text, bool active, VoidCallback onTap) => Expanded(
        child: testId(
          'designer.tab.$id',
          InkWell(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: active ? Colors.blue.shade600 : Colors.grey.shade300, width: 2)),
              ),
              child: Text(text, style: TextStyle(fontWeight: active ? FontWeight.w600 : FontWeight.normal)),
            ),
          ),
        ),
      );

  Widget _crumb(String prefix, VoidCallback up) => Row(children: [
        IconButton(
          icon: const Icon(Icons.arrow_upward, size: 14),
          tooltip: 'Back',
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
          onPressed: up,
        ),
        Flexible(child: Text(prefix, style: const TextStyle(fontSize: 12, fontFamily: 'monospace'))),
      ]);

  String _up(String prefix) => prefix.contains('.') ? prefix.substring(0, prefix.lastIndexOf('.')) : '';

  Widget _fieldRow(String path, BindingCompletion c, {required bool bound, VoidCallback? onTap, DesignerTool? drag}) {
    final active = widget.tool is AddField && (widget.tool as AddField).path == path;
    Widget row = ListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      selected: active,
      leading: SizedBox(
        width: 18,
        child: Tooltip(
          message: bound ? 'already in the form: a second piece is read-only for users' : 'not in the form yet',
          child: Text(bound ? '✓' : '▸', style: TextStyle(color: bound ? Colors.green.shade700 : Colors.grey.shade700)),
        ),
      ),
      title: Text(c.segment, style: const TextStyle(fontSize: 13)),
      subtitle: Text(c.suggestedElementType ?? c.javaType.split('.').last, style: const TextStyle(fontSize: 11)),
      trailing: c.leaf || c.referencedEntityType == null
          ? null
          : testId(
              'designer.field.$path.open',
              IconButton(
                icon: const Icon(Icons.chevron_right, size: 16),
                tooltip: 'The fields of ${c.segment}',
                onPressed: () => _open(path),
              ),
            ),
      onTap: onTap,
    );
    if (drag != null) {
      row = Draggable<DesignerTool>(
        data: drag,
        onDragStarted: () => widget.onDragStart?.call(drag),
        onDragEnd: (_) => widget.onDragEnd?.call(),
        onDraggableCanceled: (_, __) => widget.onDragEnd?.call(),
        feedback: Material(
          elevation: 4,
          child: Container(padding: const EdgeInsets.all(8), color: Colors.blue.shade50, child: Text(path)),
        ),
        child: row,
      );
    }
    return testId('designer.field.$path', row, keyed: true);
  }

  Widget _formFields() {
    final f = _fields;
    if (_error != null) return Padding(padding: const EdgeInsets.all(8), child: Text(_error!, style: const TextStyle(color: Colors.red)));
    if (f == null) return const Center(child: CircularProgressIndicator());
    return ListView(padding: EdgeInsets.zero, children: [
      if (_prefix.isNotEmpty)
        _crumb(_prefix, () => _open(_up(_prefix)))
      else
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
          child: Text('Fields of ${f.entityLabel}', style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
        ),
      for (final c in f.completions)
        _fieldRow(_join(_prefix, c.segment), c,
            bound: c.bound,
            // a field of the entity, or a link itself (a select)
            onTap: () => widget.onTool(AddField(_join(_prefix, c.segment), c)),
            drag: AddField(_join(_prefix, c.segment), c)),
      if (_prefix.isEmpty && f.reverseLinks.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
          child: Text('Tables (reverse links)', style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
        ),
        for (final r in f.reverseLinks) _reverseLink(r),
      ],
    ]);
  }

  /// A reverse link: dragged or picked it becomes an empty, editable Table
  /// (FD42 A); without a form for its entity it is greyed, not draggable
  /// (FD36 A).
  Widget _reverseLink(ReverseLink r) {
    final noForm = r.forms.isEmpty;
    final tool = AddReverseLink(r);
    Widget tile = ListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      enabled: !noForm,
      selected: widget.tool is AddReverseLink && (widget.tool as AddReverseLink).link.suggestedCode == r.suggestedCode,
      leading: SizedBox(
        width: 18,
        child: Text(r.bound ? '✓' : '▸', style: TextStyle(color: r.bound ? Colors.green.shade700 : Colors.grey.shade700)),
      ),
      title: Text('${r.suggestedCode} (${r.entityLabel}.${r.linkField})', style: const TextStyle(fontSize: 13)),
      subtitle: Text(noForm ? 'make a form for ${r.entityLabel} first' : 'rows ${r.suggestedForm ?? r.forms.join(', ')}',
          style: const TextStyle(fontSize: 11)),
      onTap: noForm ? null : () => widget.onTool(tool),
    );
    if (noForm) {
      tile = Tooltip(message: 'make a form for ${r.entityLabel} first', child: tile);
    } else {
      tile = Draggable<DesignerTool>(
        data: tool,
        onDragStarted: () => widget.onDragStart?.call(tool),
        onDragEnd: (_) => widget.onDragEnd?.call(),
        onDraggableCanceled: (_, __) => widget.onDragEnd?.call(),
        feedback: Material(
          elevation: 4,
          child: Container(padding: const EdgeInsets.all(8), color: Colors.blue.shade50, child: Text(r.suggestedCode)),
        ),
        child: tile,
      );
    }
    return testId('designer.link.${r.suggestedCode}', tile, keyed: true);
  }

  Widget _columnList() {
    final table = widget.table!;
    final f = _columnFields;
    if (widget.tableEntity == null) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Text('Table ${table.code} has no row form: its row entity is not known.',
            style: TextStyle(color: Colors.grey.shade700)),
      );
    }
    if (f == null) return const Center(child: CircularProgressIndicator());
    final shown = {for (final c in table.columns) c.key};
    return ListView(padding: EdgeInsets.zero, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
        child: Text('Columns of ${table.code}: fields of ${f.entityLabel}', style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
      ),
      if (_columnPrefix.isNotEmpty) _crumb(_columnPrefix, () => _open(_up(_columnPrefix))),
      for (final c in f.completions)
        _fieldRow(_join(_columnPrefix, c.segment), c,
            bound: shown.contains(_join(_columnPrefix, c.segment)),
            onTap: () => widget.onAddColumn(table, _join(_columnPrefix, c.segment))),
    ]);
  }

  Widget _pieceList() {
    final slot = widget.slot ?? widget.form.content;
    final kinds = slot == null ? const <(String, String?)>[] : pieceKindsFor(slot);
    return ListView(padding: EdgeInsets.zero, children: [
      if (slot != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
          child: testId('designer.pieces.place',
              Text('What fits into ${slot.place}', style: TextStyle(fontSize: 12, color: Colors.grey.shade700))),
        ),
      for (final (k, greyed) in kinds)
        testId(
          'designer.piece.$k',
          ListTile(
            dense: true,
            visualDensity: VisualDensity.compact,
            enabled: greyed == null,
            selected: widget.tool is AddKind && (widget.tool as AddKind).kind == k,
            title: Text(kindLabel(k), style: const TextStyle(fontSize: 13)),
            subtitle: Text(greyed ?? 'an empty ${kindLabel(k)}', style: const TextStyle(fontSize: 11)),
            onTap: greyed == null ? () => widget.onTool(AddKind(k)) : null,
          ),
          keyed: true,
        ),
      Padding(
        padding: const EdgeInsets.all(12),
        child: Text("Inputs come from the Fields tab; the form's buttons from its flags.",
            style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        _tabButton('fields', 'Fields', !_pieces, () => setState(() => _pieces = false)),
        _tabButton('pieces', 'Pieces', _pieces, () => setState(() => _pieces = true)),
      ]),
      Expanded(
        flex: 2,
        child: _pieces ? _pieceList() : (widget.table != null ? _columnList() : _formFields()),
      ),
      const Divider(height: 1),
      Container(
        color: Colors.grey.shade100,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: const Text('PROPERTIES', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.5)),
      ),
      Expanded(flex: 3, child: widget.properties),
    ]);
  }
}
