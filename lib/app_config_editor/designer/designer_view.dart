// The designer mode of the configuration editor (formDesigner.md DS3.1,
// DS3.2, DS3.5, DS4.1, DS4.2, DS4.8, DS4.11, DS4.16; parley FD33 A, FD7 D,
// FD15 A, FD16 B, FD19 A; phase D1b): the middle and the right of the
// screen while a form is shown as the canvas. The toolbar (Canvas /
// Preview, the record, the width, "as the user sees it"), the banners of a
// shared or an unopened form, the canvas or the Preview, and the tool
// sidebar with the property panel the editor hands in. Every add and move
// is a structure step of the editor (saved at once, one undo line, FD34 B).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../basic/entity_form_data_source.dart';
import '../../basic/form_renderer_view.dart';
import '../../core/configured_forms.dart';
import '../../core/description.dart';
import '../../core/models/app_config_node.dart';
import '../../widgets/test_id.dart';
import '../app_config_service.dart';
import '../config_kinds.dart';
import '../tree_editor.dart' show requiredProperties, showRequiredValuesDialog;
import 'designer_canvas.dart';
import 'designer_model.dart';
import 'designer_sidebar.dart';

/// A structure step of the editor: runs [run] as the step [name] (one undo
/// line) and selects the piece [selectCode] of the form afterwards (or
/// keeps the selection); true when saved.
typedef DesignerStep = Future<bool> Function(String name, Future<AppConfigNode?> Function() run, {String? selectCode});

/// The widths of the width switch (FD19 A): only the canvas and the
/// Preview get narrower; the width-class defaults do the rest.
enum DesignerWidth {
  desktop(null),
  tablet(768),
  phone(390);

  const DesignerWidth(this.px);

  final double? px;
}

class FormDesignerView extends StatefulWidget {
  const FormDesignerView({
    super.key,
    required this.formNode,
    required this.root,
    required this.service,
    this.kinds,
    this.issues = const [],
    this.selectedId,
    required this.properties,
    required this.onSelect,
    required this.step,
    required this.mayLeave,
    required this.onOpenNode,
    required this.onOpenMenu,
    this.onKey,
  });

  /// The form shown (a `DataForm` node of the editor's tree).
  final AppConfigNode formNode;
  final AppConfigNode root;
  final AppConfigService service;
  final ConfigKinds? kinds;

  /// The checker's warnings (⚠ by node id).
  final List<ConfigIssueInfo> issues;

  /// The selected node, shared with the tree.
  final int? selectedId;

  /// The property panel of the selected node (the editor's, as in tree mode).
  final Widget properties;

  /// Selects node [id] in the tree and on the canvas (asks first when the
  /// shown piece has unsaved changes).
  final Future<void> Function(int id) onSelect;
  final DesignerStep step;

  /// True when the piece shown may be left (Save / Discard / Stay, FD30 A).
  final Future<bool> Function() mayLeave;

  /// Opens node [id] in the tree (a banner's link).
  final void Function(int id) onOpenNode;

  /// Opens the menu (`viewTree`) in tree mode, to add a menu entry (DS4.8).
  final VoidCallback onOpenMenu;

  /// The editor's keys (Alt+arrows, Ctrl+Z, Del) for the canvas.
  final KeyEventResult Function(KeyEvent event)? onKey;

  @override
  State<FormDesignerView> createState() => _FormDesignerViewState();
}

class _FormDesignerViewState extends State<FormDesignerView> {
  bool _preview = false;
  bool _asUser = false;
  DesignerWidth _width = DesignerWidth.desktop;
  DesignerTool? _tool;
  final FocusNode _canvasFocus = FocusNode(debugLabel: 'designer canvas');

  List<RecordOption> _records = const [];
  int? _recordId;
  bool _recordsLoaded = false;

  /// The codes of the pieces hidden for the chosen record.
  Set<String> _hidden = const {};
  // the stored values of the previewed record, loaded once per version and record
  String? _valuesKey;
  Future<Map<String, Object?>?>? _values;

  /// The form's uses (menu entries, row forms), for the banners (DS4.8, DS4.11).
  List<ConfigUseInfo>? _uses;

  DesignerForm? get _form => designerForm(widget.formNode, root: widget.root, issues: widget.issues);

  String? get _version => widget.root.configVersion;

  @override
  void initState() {
    super.initState();
    _loadForm();
  }

  @override
  void didUpdateWidget(FormDesignerView old) {
    super.didUpdateWidget(old);
    if (old.formNode.label != widget.formNode.label) {
      _tool = null;
      _recordId = null;
      _recordsLoaded = false;
      _hidden = const {};
      _loadForm();
    } else if (old.root.configVersion != widget.root.configVersion) {
      _loadUses();
      _loadHidden();
    }
  }

  @override
  void dispose() {
    _canvasFocus.dispose();
    super.dispose();
  }

  void _loadForm() {
    _loadUses();
    _loadRecords();
  }

  Future<void> _loadUses() async {
    try {
      final uses = await widget.service.fetchConfigUses(widget.formNode.label);
      if (mounted) setState(() => _uses = [for (final u in uses) if (u.kind == 'FORM') u]);
    } catch (_) {
      if (mounted) setState(() => _uses = null);
    }
  }

  Future<void> _loadRecords() async {
    final entity = widget.formNode.entityValue;
    if (entity == null) return;
    try {
      final records = await widget.service.fetchRecords(entity, size: 50);
      if (!mounted) return;
      setState(() {
        _records = records;
        _recordsLoaded = true;
        _recordId = records.isEmpty ? null : records.first.id;
      });
      _loadHidden();
    } catch (_) {
      if (mounted) setState(() => _recordsLoaded = true);
    }
  }

  Future<void> _loadHidden() async {
    final id = _recordId;
    if (id == null) {
      if (_hidden.isNotEmpty) setState(() => _hidden = const {});
      return;
    }
    try {
      final states = await widget.service.fetchFormEvaluation(dataFormCode: widget.formNode.label, entityId: id);
      if (mounted) setState(() => _hidden = {for (final e in states.entries) if (!e.value.visible) e.key});
    } catch (_) {
      // the canvas then dims nothing
    }
  }

  // ---------------------------------------------------------------------------
  // Steps
  // ---------------------------------------------------------------------------

  Future<void> _setTool(DesignerTool? tool) async {
    // clicking a field leaves the piece shown (FD30 A)
    if (tool != null && !await widget.mayLeave()) return;
    if (!mounted) return;
    setState(() => _tool = tool);
    _canvasFocus.requestFocus();
  }

  Future<void> _place(DesignerTool tool, int position) async {
    final form = _form;
    if (form == null) return;
    switch (tool) {
      case MovePiece(:final id, :final code):
        final from = form.boxes.indexWhere((b) => b.id == id);
        if (from < 0) return;
        final to = position > from ? position - 1 : position;
        if (to == from) return;
        final parent = form.contentId;
        if (parent == null) return;
        await widget.step('move $code', () => widget.service.moveNode(id, parentId: parent, position: to));
      case AddField(:final path, :final field):
        final editor = displayEditors.contains(field.suggestedElementType) ? 'INPUT_STRING' : field.suggestedElementType;
        final code = newCode(path.replaceAll('.', '_'), form.codes);
        await widget.step(
          'insert Input $code',
          () => widget.service.insertNode(
            parentId: form.id,
            slot: 'content',
            typeCode: inputKind,
            code: code,
            position: position,
            values: [
              if (editor != null) ChildValueInput.enumValue('DataFormElementType', editor, code: '${code}_type'),
              ChildValueInput.text('DataBinding', path),
              // the server fills the label from the field name; the
              // suggestion is the same text (FD31 B)
              if (field.suggestedLabel != null) ChildValueInput.text('DataFormElementLabel', field.suggestedLabel),
            ],
          ),
          selectCode: code,
        );
      case AddReverseLink(:final link):
        final rowForm = await _rowFormFor(link);
        if (rowForm == '') return; // cancelled
        final code = newCode(link.suggestedCode, form.codes);
        await widget.step(
          'insert Table $code',
          () => widget.service.insertNode(
            parentId: form.id,
            slot: 'content',
            typeCode: tableKind,
            code: code,
            position: position,
            values: [
              ChildValueInput.text('ParentReference', link.linkField),
              if (rowForm != null) ChildValueInput.text('GridDataFormRef', rowForm),
            ],
            children: [
              for (final c in link.suggestedColumns)
                InsertChild(typeCode: 'GridTableColumn', code: '${code}_$c', values: [
                  ChildValueInput.text('GridTableColumnKey', c),
                  ChildValueInput.text('GridTableColumnHeader', labelOf(c)),
                ]),
            ],
          ),
          selectCode: code,
        );
      case AddKind(:final kind):
        // the required values of the kind first (BUG-insert, phase 3-7: a Text
        // needs its words, a Field its path), else the server refuses the insert
        final values = await showRequiredValuesDialog(context,
            kind: kind, properties: requiredProperties(widget.kinds, kind));
        if (values == null || !mounted) return; // cancelled
        final code = newCode(kind == tableKind ? 'table' : kind[0].toLowerCase() + kind.substring(1), form.codes);
        await widget.step(
          'insert ${kindLabel(kind)} $code',
          () => widget.service.insertNode(
              parentId: form.id, slot: 'content', typeCode: kind, code: code, position: position, values: values),
          selectCode: code,
        );
    }
  }

  /// The row form of a Table from [link]: the only form of its entity, else
  /// a short choice; null: none exists; '' when the choice was cancelled.
  Future<String?> _rowFormFor(ReverseLink link) async {
    if (link.suggestedForm != null) return link.suggestedForm;
    if (link.forms.isEmpty) return null;
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text('Row form of ${link.suggestedCode}'),
        children: [
          for (final f in link.forms)
            testId('designer.rowForm.$f', SimpleDialogOption(onPressed: () => Navigator.pop(context, f), child: Text(f))),
        ],
      ),
    );
    return picked ?? '';
  }

  Future<void> _addColumn(DesignerBox table, String path) async {
    final id = table.id;
    if (id == null) return;
    final taken = {for (final c in table.columns) c.code};
    final code = newCode('${table.code}_${path.replaceAll('.', '_')}', taken);
    await widget.step(
      'add column $path to ${table.code}',
      () => widget.service.insertNode(parentId: id, typeCode: 'GridTableColumn', code: code, values: [
        ChildValueInput.text('GridTableColumnKey', path),
        ChildValueInput.text('GridTableColumnHeader', labelOf(path.split('.').last)),
      ]),
    );
  }

  Future<void> _moveColumn(int tableId, int columnId, int position) async {
    final table = _form?.box(tableId);
    final col = table?.columns.where((c) => c.id == columnId).firstOrNull;
    if (table == null || col == null) return;
    await widget.step('move column ${col.title} of ${table.code}',
        () => widget.service.moveNode(columnId, parentId: tableId, position: position));
  }

  /// The '+' handle: a short list of the form's fields and the Table kind.
  Future<void> _plus(int position) async {
    final form = _form;
    if (form == null) return;
    FormFieldProposals? fields;
    try {
      fields = await widget.service.fetchFormFields(form.code);
    } catch (_) {
      fields = null;
    }
    if (!mounted) return;
    final picked = await showDialog<DesignerTool>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Add here'),
        children: [
          for (final c in fields?.completions ?? const <BindingCompletion>[])
            if (!c.bound)
              testId(
                'designer.plus.${c.segment}',
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, AddField(c.segment, c)),
                  child: Text('${c.segment} · ${c.suggestedElementType ?? ''}'),
                ),
              ),
          for (final r in fields?.reverseLinks ?? const <ReverseLink>[])
            if (!r.bound)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, AddReverseLink(r)),
                child: Text('${r.suggestedCode} (${r.entityLabel}.${r.linkField})'),
              ),
          SimpleDialogOption(onPressed: () => Navigator.pop(context, const AddKind(tableKind)), child: const Text('an empty Table')),
        ],
      ),
    );
    if (picked != null) await _place(picked, position);
  }

  KeyEventResult _onCanvasKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final form = _form;
    if (event.logicalKey == LogicalKeyboardKey.escape && _tool != null) {
      setState(() => _tool = null);
      return KeyEventResult.handled;
    }
    final plain = !HardwareKeyboard.instance.isAltPressed &&
        !HardwareKeyboard.instance.isControlPressed &&
        !HardwareKeyboard.instance.isMetaPressed;
    if (plain && form != null && (event.logicalKey == LogicalKeyboardKey.arrowDown || event.logicalKey == LogicalKeyboardKey.arrowUp)) {
      final ids = [for (final b in form.boxes) if (b.id != null) b.id!];
      if (ids.isEmpty) return KeyEventResult.handled;
      final at = ids.indexOf(widget.selectedId ?? -1);
      final next = event.logicalKey == LogicalKeyboardKey.arrowDown
          ? (at < 0 ? 0 : (at + 1).clamp(0, ids.length - 1))
          : (at < 0 ? 0 : (at - 1).clamp(0, ids.length - 1));
      widget.onSelect(ids[next]);
      return KeyEventResult.handled;
    }
    return widget.onKey?.call(event) ?? KeyEventResult.ignored;
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  Widget _toolbar() {
    Widget tab(String id, String text, bool active, VoidCallback onTap) => testId(
          'designer.mode.$id',
          TextButton(
            onPressed: onTap,
            style: TextButton.styleFrom(
              backgroundColor: active ? Colors.blue.shade50 : null,
              visualDensity: VisualDensity.compact,
            ),
            child: Text(text, style: TextStyle(fontWeight: active ? FontWeight.w600 : FontWeight.normal)),
          ),
        );
    return Container(
      color: Colors.grey.shade50,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
        tab('canvas', 'Canvas', !_preview, () => setState(() => _preview = false)),
        tab('preview', 'Preview', _preview, () => setState(() => _preview = true)),
        const Text('record', style: TextStyle(fontSize: 12)),
        testId(
          'designer.record',
          DropdownButton<int?>(
            value: _records.any((r) => r.id == _recordId) ? _recordId : null,
            isDense: true,
            hint: Text(_recordsLoaded ? 'new record' : '…'),
            items: [
              const DropdownMenuItem<int?>(value: null, child: Text('new record')),
              for (final r in _records)
                DropdownMenuItem<int?>(value: r.id, child: Text(r.label, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) {
              setState(() => _recordId = v);
              _loadHidden();
            },
          ),
        ),
        testId(
          'designer.width',
          DropdownButton<DesignerWidth>(
            value: _width,
            isDense: true,
            items: [for (final w in DesignerWidth.values) DropdownMenuItem(value: w, child: Text(w.name))],
            onChanged: (w) => setState(() => _width = w ?? DesignerWidth.desktop),
          ),
        ),
        testId(
          'designer.asUser',
          Row(mainAxisSize: MainAxisSize.min, children: [
            Checkbox(
              value: _asUser,
              visualDensity: VisualDensity.compact,
              onChanged: (v) => setState(() => _asUser = v ?? false),
            ),
            const Text('as the user sees it', style: TextStyle(fontSize: 12)),
          ]),
        ),
      ]),
    );
  }

  Widget? _banner() {
    final uses = _uses;
    if (uses == null) return null;
    if (uses.isEmpty) {
      return testId(
        'designer.banner.unopened',
        Container(
          color: Colors.amber.shade100,
          padding: const EdgeInsets.all(8),
          child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
            const Text('Not opened anywhere yet: no user can reach it.', style: TextStyle(fontSize: 12)),
            testId('designer.banner.addToMenu', TextButton(onPressed: widget.onOpenMenu, child: const Text('add to menu …'))),
            Text('or choose it as the row form of a Table', style: TextStyle(fontSize: 12, color: Colors.grey.shade800)),
          ]),
        ),
      );
    }
    if (uses.length < 2) return null;
    return testId(
      'designer.banner.shared',
      Container(
        color: Colors.blue.shade50,
        padding: const EdgeInsets.all(8),
        child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
          Text('Used in ${uses.length} places; every change applies to all of them:', style: const TextStyle(fontSize: 12)),
          for (final u in uses)
            InkWell(
              onTap: (u.holderId ?? u.ownerId) == null ? null : () => widget.onOpenNode((u.holderId ?? u.ownerId)!),
              child: Text(u.where, style: const TextStyle(fontSize: 12, decoration: TextDecoration.underline)),
            ),
        ]),
      ),
    );
  }

  Widget _previewPane(DesignerForm form) {
    final description = ConfiguredForms(widget.root).form(form.code);
    if (description == null) return const Center(child: Text('The form is not in the configuration.'));
    final id = _recordId;
    final key = '${form.code}.$_version.$id';
    if (_valuesKey != key) {
      _valuesKey = key;
      _values = id == null
          ? Future.value(null)
          : EntityFormDataSource(description: () => description).load(id).catchError((Object _) => null);
    }
    return FutureBuilder<Map<String, Object?>?>(
      future: _values,
      builder: (context, snap) => snap.connectionState != ConnectionState.done
          ? const Center(child: CircularProgressIndicator())
          : _previewForm(form, description, snap.data),
    );
  }

  Widget _previewForm(DesignerForm form, FormDescription description, Map<String, Object?>? values) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: _width.px ?? double.infinity),
        child: testId(
          'designer.preview',
          FormRendererView(
            key: ValueKey('preview.${form.code}.$_version.$_recordId.$_asUser'),
            form: description,
            entityId: _recordId,
            initialValues: values == null ? null : Map<String, dynamic>.of(values),
            preview: true,
            previewAsUser: _asUser,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final form = _form;
    if (form == null) return const Center(child: Text('This form has no tree.'));
    final selected = form.box(widget.selectedId) ??
        form.allBoxes.where((b) => b.columns.any((c) => c.id != null && c.id == widget.selectedId)).firstOrNull;
    final table = selected != null && selected.isTable ? selected : null;
    String? tableEntity;
    if (table?.rowForm != null) {
      for (final c in widget.root.children) {
        if (c.isCollection && c.label == 'dataForms') {
          tableEntity = c.children.where((f) => f.label == table!.rowForm).firstOrNull?.entityValue;
        }
      }
    }
    final banner = _banner();
    final canvas = Focus(
      focusNode: _canvasFocus,
      onKeyEvent: _onCanvasKey,
      child: GestureDetector(
        onTap: () => _canvasFocus.requestFocus(),
        child: DesignerCanvas(
          form: form,
          selectedId: widget.selectedId,
          tool: _tool,
          hidden: _asUser ? const {} : _hidden,
          width: _width.px,
          onSelect: (id) {
            _canvasFocus.requestFocus();
            widget.onSelect(id);
          },
          onPlace: _place,
          onPlus: _plus,
          onMoveColumn: _moveColumn,
        ),
      ),
    );
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _toolbar(),
          if (banner != null) banner,
          const Divider(height: 1),
          Expanded(child: _preview ? _previewPane(form) : canvas),
        ]),
      ),
      const VerticalDivider(width: 1, thickness: 1),
      SizedBox(
        width: 360,
        child: DesignerSidebar(
          form: form,
          service: widget.service,
          version: _version,
          kinds: widget.kinds,
          table: table,
          tableEntity: tableEntity,
          tool: _tool,
          onTool: _setTool,
          onAddColumn: _addColumn,
          properties: widget.properties,
        ),
      ),
    ]);
  }
}
