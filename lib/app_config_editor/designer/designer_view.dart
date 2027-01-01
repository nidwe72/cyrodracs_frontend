// The designer mode of the configuration editor (formDesigner.md DS3.1,
// DS3.2, DS3.5, DS4.1, DS4.2, DS4.8, DS4.11, DS4.16; parley FD33 A, FD7 D,
// FD15 A, FD16 B, FD19 A; phase D1b): the middle and the right of the
// screen while a form is shown as the canvas. The toolbar (Canvas /
// Preview, the record, the width, "as the user sees it"), the banners of a
// shared or an unopened form, the canvas or the Preview, and the tool
// sidebar with the property panel the editor hands in. Every add and move
// is a structure step of the editor (saved at once, one undo line, FD34 B).

import 'dart:async';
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
import '../tree_editor.dart' show askedProperties, showRequiredValuesDialog;
import 'add_inline_forms_dialog.dart';
import 'designer_canvas.dart';
import 'designer_model.dart';
import 'designer_sidebar.dart';
import 'handles.dart';

/// A structure step of the editor: runs [run] as the step [name] (one undo
/// line) and selects the piece [selectCode] of the form afterwards (or
/// keeps the selection); true when saved.
typedef DesignerStep = Future<bool> Function(String name, Future<AppConfigNode?> Function() run,
    {String? selectCode, List<String>? selectCodes});

/// The one question before an admin's structure step that may give fields
/// a new visibility rule (formDesigner.md DS4.19; the editor's hook, also
/// used by the tree): the pieces [nodeIds] moved or the [bindings] of a
/// piece being added, into ([parentId], [slot]); true: go on.
typedef AskBeforeStep = Future<bool> Function(
    {List<int>? nodeIds, List<String>? bindings, required int parentId, String? slot, required String action});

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
    this.askBeforeStep,
    this.onMenu,
    this.onKey,
    this.openPages,
    this.onOpenPage,
    this.selectedIds = const {},
    this.onSelectMore,
    this.onClearSelection,
    this.selectionBar,
    this.onDuplicateForPlace,
    this.onOpenForm,
    this.onUseForAdd,
    this.onFormMenu,
    this.clipboardCount,
    this.pasteGreyedAt,
    this.onPasteAt,
    this.pasteRefusal,
    this.pleaseCheck,
    this.onCloseCheck,
  });

  /// The number of pieces on the editor's clipboard (DS4.12, D4b); null: none.
  final int? clipboardCount;

  /// Why the clipboard does not fit place [slot]; null: it fits.
  final String? Function(DesignerSlot slot)? pasteGreyedAt;

  /// Pastes the clipboard at place [index] of [slot] (a quiet place's ＋).
  final void Function(DesignerSlot slot, int index)? onPasteAt;

  /// A refused paste in the admin's words (the editor's; under the toolbar).
  final String? pasteRefusal;

  /// The form's "please check" list after a paste (DS4.12): the plan's
  /// lines and the removed reload entries; null: nothing to check.
  final ({List<PasteLineInfo> lines, List<String> removed})? pleaseCheck;

  /// Closes line [code] of the list (null: the whole list).
  final void Function(String? code)? onCloseCheck;

  /// The right-click menu of the form (its header on the canvas; D4b).
  final void Function(Offset position)? onFormMenu;

  /// "use for ＋ Add of a list": the wizard form becomes the add form of
  /// the menu entry [viewNodeId] (DS4.10, D4b); null: not offered.
  final void Function(AppConfigNode list)? onUseForAdd;

  /// Opens form [code] in the designer (a double-click on inline forms, DS4.21).
  final void Function(String code)? onOpenForm;

  /// "Duplicate for this place" of a use in the banner (DS4.11, D4b); null: not offered.
  final void Function(ConfigUseInfo use)? onDuplicateForPlace;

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

  /// The visibility question before a move or an add (DS4.19); null: none.
  final AskBeforeStep? askBeforeStep;

  /// The right-click menu of piece [id] at [position] (global).
  final void Function(int id, Offset position)? onMenu;

  /// The editor's keys (Alt+arrows, Ctrl+Z, Ctrl+D, Del) for the canvas.
  final KeyEventResult Function(KeyEvent event)? onKey;

  /// The open page of each bar (Tabs or Wizard code → Tab or Step code),
  /// kept by the editor for the session and shared by the canvas and the
  /// Preview (formDesigner.md DS3.10, DS3.11); null: the first page.
  final Map<String, String>? openPages;

  /// Opens page [page] of bar [bar] (a header clicked, a Preview tab).
  final void Function(String bar, String page)? onOpenPage;

  /// The selected pieces (DS4.13): more than one while several are selected.
  final Set<int> selectedIds;

  /// Ctrl+click ([range] false) or Shift+click on piece [id].
  final Future<void> Function(int id, {required bool range})? onSelectMore;

  /// Ends a multi-selection (Esc).
  final VoidCallback? onClearSelection;

  /// The bar over the canvas while several pieces are selected.
  final Widget? selectionBar;

  @override
  State<FormDesignerView> createState() => _FormDesignerViewState();
}

/// Hands the keyboard to [node] unless a text field has it: the designer's
/// canvas when it appears, the tree when the editor switches back (FD91 A).
/// Only called on those switches, never on a rebuild, so typing is never cut.
void takeKeyboardUnlessTyping(FocusNode node) {
  final context = FocusManager.instance.primaryFocus?.context;
  if (context != null && context.mounted && context.findAncestorStateOfType<EditableTextState>() != null) return;
  node.requestFocus();
}

class _FormDesignerViewState extends State<FormDesignerView> {
  bool _preview = false;
  bool _asUser = false;
  DesignerWidth _width = DesignerWidth.desktop;
  DesignerTool? _tool;

  /// The width of the canvas' pane (the toolbar says when it scrolls).
  double? _narrowPane;

  /// The thing dragged right now (a box or a sidebar entry); null: none.
  DesignerTool? _dragging;
  final FocusNode _canvasFocus = FocusNode(debugLabel: 'designer canvas');

  /// The last refusal in the admin's words (DS3.8): stays until the next action.
  String? _refusal;

  /// The place that was just refused (flashes red).
  String? _flash;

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

  // the model, read once per configuration version, form, kinds and issues
  Object? _modelKey;
  DesignerForm? _model;

  // the verdicts of every slot for the active tool, computed once per tool (DS3.8)
  Object? _verdictsKey;
  Map<DesignerSlot, PlaceVerdict> _verdicts = const {};

  DesignerForm? get _form {
    final kinds = widget.kinds;
    if (kinds == null) return null;
    final key = (widget.root.configVersion, widget.formNode.label, identityHashCode(widget.root), identityHashCode(widget.issues), identityHashCode(kinds));
    if (key != _modelKey) {
      _modelKey = key;
      _model = designerForm(widget.formNode, kinds: kinds, root: widget.root, issues: widget.issues);
    }
    return _model;
  }

  /// The tool shown on the canvas: the dragged thing, else the picked tool.
  DesignerTool? get _active => _dragging ?? _tool;

  Map<DesignerSlot, PlaceVerdict> _verdictsFor(DesignerForm form, DesignerTool? tool) {
    if (tool == null) return const {};
    final key = (identityHashCode(form), identityHashCode(tool));
    if (key != _verdictsKey) {
      _verdictsKey = key;
      final placings = tool.placings;
      PlaceVerdict all(DesignerSlot s) {
        // a selection fits where every piece of it fits (DS4.13)
        PlaceVerdict? ok;
        for (final p in placings) {
          final v = placeVerdict(s, p);
          if (!v.ok) return v;
          ok ??= v;
        }
        return ok ?? placeVerdict(s, tool.placing);
      }
      _verdicts = Map.identity()..addAll({for (final s in form.allSlots) s: all(s)});
    }
    return _verdicts;
  }

  String? get _version => widget.root.configVersion;

  @override
  void initState() {
    super.initState();
    _loadForm();
    // the canvas takes the keyboard when the designer appears (the switch
    // from the tree, or another form opens in it): Ctrl+C, Ctrl+V, Ctrl+Z,
    // Del and the arrows work without a click first (FD91 A)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) takeKeyboardUnlessTyping(_canvasFocus);
    });
  }

  @override
  void didUpdateWidget(FormDesignerView old) {
    super.didUpdateWidget(old);
    if (old.selectedId != widget.selectedId) {
      _refusal = null;
      _followSelection();
    }
    if (old.formNode.label != widget.formNode.label) {
      _tool = null;
      _recordId = null;
      _recordsLoaded = false;
      _hidden = const {};
      _loadForm();
    } else if (old.root.configVersion != widget.root.configVersion) {
      _loadUses();
      _loadHidden();
      // a step (undo too) may have moved the selected piece to another page
      if (old.selectedId == widget.selectedId) _followSelection();
    }
  }

  @override
  void dispose() {
    _flashTimer?.cancel();
    _canvasFocus.dispose();
    super.dispose();
  }

  /// The open pages follow the selection (DS3.10): a piece selected in the
  /// tree, by ↑ ↓, by undo or redo opens the pages it stands on; the editor
  /// keeps them for the session.
  void _followSelection() {
    final form = _form;
    final open = widget.onOpenPage;
    if (form == null || open == null) return;
    final kept = widget.openPages ?? const {};
    final show = pagesShowing(form, widget.selectedId);
    final changed = {for (final e in show.entries) if (kept[e.key] != e.value) e.key: e.value};
    if (changed.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final e in changed.entries) {
        open(e.key, e.value);
      }
    });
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
    setState(() {
      _tool = tool;
      _refusal = null;
    });
    _canvasFocus.requestFocus();
  }

  void _dragStart(DesignerTool tool) => setState(() {
        _dragging = tool;
        _refusal = null;
      });

  void _dragEnd() {
    if (_dragging != null && mounted) setState(() => _dragging = null);
  }

  /// A refused drop or click (DS3.8): the reason stays under the toolbar
  /// until the next action; the place flashes red.
  Timer? _flashTimer;

  void _refuse(String reason, String placeId) {
    setState(() {
      _refusal = reason;
      _flash = placeId;
      _dragging = null;
    });
    _flashTimer?.cancel();
    _flashTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted && _flash == placeId) setState(() => _flash = null);
    });
  }

  Future<bool> _ask({List<int>? nodeIds, List<String>? bindings, required DesignerSlot slot, required String action}) {
    final ask = widget.askBeforeStep;
    final parent = slot.parentId;
    if (ask == null || parent == null) return Future.value(true);
    return ask(nodeIds: nodeIds, bindings: bindings, parentId: parent, slot: slot.slotName, action: action);
  }

  Future<void> _place(DesignerTool tool, DesignerSlot slot, int index) async {
    final form = _form;
    final parent = slot.parentId;
    if (form == null || parent == null) return;
    setState(() {
      _refusal = null;
      _dragging = null;
    });
    for (final p in tool.placings) {
      final v = placeVerdict(slot, p);
      if (!v.ok) {
        _refuse(v.reason ?? 'not here', '${slot.gapId}.$index');
        return;
      }
    }
    switch (tool) {
      case MovePiece(:final box, :final ids, :final boxes) when boxes.length > 1:
        // a selection moves as one (FD55 A): the position counted among the
        // place's pieces without the moved ones (the server's order rule)
        final moved = boxes.toSet();
        final to = slot.pieces.sublist(0, index.clamp(0, slot.pieces.length)).where((p) => !moved.contains(p)).length;
        if (!await _ask(nodeIds: ids, slot: slot, action: 'Move')) return;
        await widget.step('move ${ids.length} pieces${identical(box.slot, slot) ? '' : ' into ${slot.code}'}',
            () => widget.service.moveNodes(ids, parentId: parent, slot: slot.slotName, position: to),
            selectCodes: [for (final b in boxes) b.code]);
        return;
      case MovePiece(:final box, :final ids, :final code):
        var to = index;
        if (identical(box.slot, slot)) {
          final from = slot.pieces.indexWhere((b) => identical(b, box));
          to = index > from ? index - 1 : index;
          if (to == from) return;
        }
        if (!await _ask(nodeIds: ids, slot: slot, action: 'Move')) return;
        await widget.step(identical(box.slot, slot) ? 'move $code' : 'move $code into ${slot.code}',
            () => widget.service.moveNodes(ids, parentId: parent, slot: slot.slotName, position: to));
      case AddField(:final path, :final field, :final linked):
        if (linked) {
          // a value of a linked record: a display piece with its path and label (FD46 A, DS4.18)
          final code = newCode(path.replaceAll('.', '_'), form.codes);
          await widget.step(
            'insert Field $code',
            () => widget.service.insertNode(
              parentId: parent,
              slot: slot.slotName,
              typeCode: 'Field',
              code: code,
              position: index,
              values: [ChildValueInput.text('FieldPath', path)],
              children: [
                InsertChild(typeCode: 'LayoutHints', code: '${code}_hints', values: [
                  ChildValueInput.text('LayoutHintsLabel', field.suggestedLabel ?? labelOf(path.split('.').last)),
                ]),
              ],
            ),
            selectCode: code,
          );
          return;
        }
        if (!await _ask(bindings: [path], slot: slot, action: 'Add')) return;
        final editor = displayEditors.contains(field.suggestedElementType) ? 'INPUT_STRING' : field.suggestedElementType;
        final code = newCode(path.replaceAll('.', '_'), form.codes);
        await widget.step(
          'insert Input $code',
          () => widget.service.insertNode(
            parentId: parent,
            slot: slot.slotName,
            typeCode: inputKind,
            code: code,
            position: index,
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
        // an empty, editable Table with its link and the row form the server
        // picks (FD42 A, FD45 A): no columns, no dialog
        final code = newCode(link.suggestedCode, form.codes);
        await widget.step(
          'insert Table $code',
          () => widget.service.insertNode(
            parentId: parent,
            slot: slot.slotName,
            typeCode: tableKind,
            code: code,
            position: index,
            values: [
              ChildValueInput.text('ParentReference', link.linkField),
              if (link.suggestedForm != null) ChildValueInput.text('GridDataFormRef', link.suggestedForm),
              const ChildValueInput.text('TableEditable', 'true'),
            ],
          ),
          selectCode: code,
        );
      case AddKind(:final kind) when kind == formRefKind:
        // inline forms ask form, then link (DS4.21, D4b): their own dialog
        final picked = await showAddInlineFormsDialog(context,
            choices: widget.service.fetchChoiceList(formRefKind, 'form', formId: form.id));
        if (picked == null || !mounted) return;
        final code = newCode(picked.form.endsWith('Form') ? picked.form.substring(0, picked.form.length - 4) : 'formRef', form.codes);
        await widget.step(
          'insert ${kindLabel(kind)} $code',
          () => widget.service.insertNode(parentId: parent, slot: slot.slotName, typeCode: kind, code: code, position: index, values: [
            ChildValueInput.text('FormRefForm', picked.form),
            ChildValueInput.text('FormRefLink', picked.link),
          ]),
          selectCode: code,
        );
      case AddKind(:final kind):
        // the values asked when added (BUG-insert, phase 3-7; a Table's row
        // form, a Tab's label with "Skip for now", D2-confirm 4)
        final values = await showRequiredValuesDialog(context,
            kind: kind,
            properties: askedProperties(widget.kinds, kind),
            choices: (refersTo) => widget.service.fetchChoices(refersTo, ownerId: form.id));
        if (values == null || !mounted) return; // cancelled
        // a Tab from the bar's ＋: tab1, tab2 … (DS3.10, as the server's wrap); a Step's
        // code from its label ("Notes" → notes), without one step1 … (DS4.10 G14, D4b)
        final code = kind == 'Step'
            ? stepCodeFrom(values.where((v) => v.typeCode == 'StepLabel').firstOrNull?.code, form.codes)
            : kind == 'Tab'
            ? newPageCode(kind.toLowerCase(), form.codes)
            : newCode(kind == tableKind ? 'table' : kind[0].toLowerCase() + kind.substring(1), form.codes);
        await widget.step(
          'insert ${kindLabel(kind)} $code',
          () => widget.service.insertNode(
              parentId: parent, slot: slot.slotName, typeCode: kind, code: code, position: index, values: values),
          selectCode: code,
        );
    }
  }

  /// A handle released (DS4.6): one step `setConfigNodeHints`; an empty
  /// value removes the hint (back to the default).
  Future<void> _hints(DesignerBox box, String name, int? value) async {
    final id = box.id;
    if (id == null) return;
    final what = name == 'columnSpan' ? 'span' : (handlesOfHeight(box) ? 'height' : 'width');
    await widget.step('$what of ${box.code}',
        () => widget.service.setNodeHints(id, [ChildValueInput.text(name, value?.toString())]));
  }

  bool handlesOfHeight(DesignerBox box) {
    final form = _form;
    return form != null && handlesOf(form, box).height;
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

  /// The ＋ handle of a place: a short list of what fits there (DS4.1).
  Future<void> _plus(DesignerSlot slot, int index) async {
    final form = _form;
    if (form == null) return;
    setState(() => _refusal = null);
    final takesInput = placeVerdict(slot, const Placing(kind: inputKind, label: 'Input')).ok;
    final takesTable = placeVerdict(slot, const Placing(kind: tableKind, label: 'Table')).ok;
    FormFieldProposals? fields;
    if (takesInput || takesTable) {
      try {
        fields = await widget.service.fetchFormFields(form.code);
      } catch (_) {
        fields = null;
      }
    }
    if (!mounted) return;
    final kinds = pieceKindsFor(slot);
    final count = widget.clipboardCount;
    final pasteGreyed = count == null ? null : widget.pasteGreyedAt?.call(slot);
    const paste = 'paste';
    final picked = await showDialog<Object>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text('Add to ${slot.place}'),
        children: [
          // the clipboard first (DS4.12 G7, D4b), greyed with the reason
          if (count != null && widget.onPasteAt != null)
            testId(
              'designer.plus.paste',
              SimpleDialogOption(
                onPressed: pasteGreyed != null ? null : () => Navigator.pop(context, paste),
                child: Text(
                  pasteGreyed == null
                      ? 'Paste $count ${count == 1 ? 'piece' : 'pieces'} here'
                      : 'Paste $count ${count == 1 ? 'piece' : 'pieces'}: $pasteGreyed',
                  style: pasteGreyed == null ? const TextStyle(fontWeight: FontWeight.w600) : TextStyle(color: Colors.grey.shade500),
                ),
              ),
            ),
          if (takesInput)
            for (final c in fields?.completions ?? const <BindingCompletion>[])
              if (!c.bound)
                testId(
                  'designer.plus.${c.segment}',
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, AddField(c.segment, c)),
                    child: Text('${c.segment} · ${c.suggestedElementType ?? ''}'),
                  ),
                ),
          if (takesTable)
            for (final r in fields?.reverseLinks ?? const <ReverseLink>[])
              if (!r.bound && r.forms.isNotEmpty)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, AddReverseLink(r)),
                  child: Text('${r.suggestedCode} (${r.entityLabel}.${r.linkField})'),
                ),
          for (final (k, greyed) in kinds)
            testId(
              'designer.plus.kind.$k',
              SimpleDialogOption(
                onPressed: greyed != null ? null : () => Navigator.pop(context, AddKind(k)),
                child: Text(greyed == null ? 'a new ${kindLabel(k)}' : '${kindLabel(k)}: $greyed',
                    style: greyed == null ? null : TextStyle(color: Colors.grey.shade500)),
              ),
            ),
        ],
      ),
    );
    if (picked == paste) {
      widget.onPasteAt?.call(slot, index);
    } else if (picked is DesignerTool) {
      await _place(picked, slot, index);
    }
  }

  /// The first slot of [box] that takes pieces, for Enter and Alt+→
  /// (DS4.14): content before title; a Tabs or a Wizard: its first page's.
  DesignerSlot? _into(DesignerBox box) {
    if (isPageBar(box)) {
      final page = openPageOf(box, widget.selectedId, widget.openPages ?? const {});
      return page == null ? null : _into(page);
    }
    final slots = [...box.slots]..sort((a, b) => _order(a).compareTo(_order(b)));
    return slots.where((s) => s.holds != PlaceHolds.none).firstOrNull;
  }

  int _order(DesignerSlot s) => switch (s.name) { 'content' => 0, 'children' => 1, _ => 2 };

  KeyEventResult _onCanvasKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final form = _form;
    final keyboard = HardwareKeyboard.instance;
    final plain = !keyboard.isAltPressed && !keyboard.isControlPressed && !keyboard.isMetaPressed;
    if (event.logicalKey == LogicalKeyboardKey.escape && _tool != null) {
      setState(() => _tool = null);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape && widget.selectedIds.length > 1) {
      widget.onClearSelection?.call();
      return KeyEventResult.handled;
    }
    if (plain && form != null) {
      final selected = form.box(widget.selectedId);
      if (event.logicalKey == LogicalKeyboardKey.arrowDown || event.logicalKey == LogicalKeyboardKey.arrowUp) {
        // every piece in tree order, nested ones too (D2, DS4.14)
        final ids = [for (final b in form.allBoxes) if (b.id != null) b.id!];
        if (ids.isEmpty) return KeyEventResult.handled;
        final at = ids.indexOf(widget.selectedId ?? -1);
        final next = event.logicalKey == LogicalKeyboardKey.arrowDown
            ? (at < 0 ? 0 : (at + 1).clamp(0, ids.length - 1))
            : (at < 0 ? 0 : (at - 1).clamp(0, ids.length - 1));
        widget.onSelect(ids[next]);
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.enter && selected != null) {
        final slot = _into(selected);
        final first = slot?.pieces.where((p) => p.id != null).firstOrNull;
        final target = first?.id ?? slot?.id;
        if (target != null && target != selected.id) widget.onSelect(target);
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.escape && selected != null) {
        final owner = selected.slot?.owner;
        if (owner?.id != null) widget.onSelect(owner!.id!);
        return KeyEventResult.handled;
      }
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
          'designer.width.note',
          Text(
              '${_width.name} · ${_width.px.round()} px${_narrowPane != null && _narrowPane! < _width.px ? ', scrolls' : ''}',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade700)),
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

  /// The menu entries (lists) whose provider's entity is [entity].
  List<AppConfigNode> _listsOf(String? entity) {
    if (entity == null) return const [];
    final providers = {
      for (final c in widget.root.children)
        if (c.isCollection && c.label == 'entityProviders')
          for (final p in c.children)
            if (p.entityValue == entity) p.label,
    };
    final out = <AppConfigNode>[];
    void walk(List<AppConfigNode> nodes) {
      for (final n in nodes) {
        if (n.isViewNode && n.entityProviderRef != null && providers.contains(n.entityProviderRef)) out.add(n);
        walk(n.children);
      }
    }
    for (final c in widget.root.children) {
      if (c.isCollection && c.label == 'viewTree') walk(c.children);
    }
    return out;
  }

  String _listName(AppConfigNode list) =>
      list.viewNodeLabel == null || list.viewNodeLabel!.isEmpty ? list.label : list.viewNodeLabel!;

  /// A wizard form's banner (DS4.10, D4b): the lists whose ＋ Add opens it,
  /// or, when none does, "use for ＋ Add of a list …" with the lists of the
  /// same entity (one with an add form says what it replaces).
  Widget? _wizardBanner(List<ConfigUseInfo> uses) {
    final form = _form;
    if (form == null || !form.isWizard) return null;
    final adds = [for (final u in uses) if (u.typeCode == 'ViewNodeAddFormRef') u];
    if (adds.isNotEmpty) {
      final lists = {for (final l in _listsOf(form.entity)) l.label: l};
      return testId(
        'designer.banner.wizardUses',
        Container(
          color: Colors.blue.shade50,
          padding: const EdgeInsets.all(8),
          child: Text(
            'used by ${adds.map((u) => '＋ Add of the list ${lists[u.holderCode] == null ? u.holderCode : _listName(lists[u.holderCode]!)}').join(', ')}',
            style: const TextStyle(fontSize: 12),
          ),
        ),
      );
    }
    final lists = _listsOf(form.entity);
    return testId(
      'designer.banner.useForAdd',
      Container(
        color: Colors.amber.shade100,
        padding: const EdgeInsets.all(8),
        child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
          Text(lists.isEmpty ? 'No user can reach it: no list shows ${form.entity ?? 'its entity'}.' : 'Not opened anywhere yet: use for ＋ Add of a list',
              style: const TextStyle(fontSize: 12)),
          for (final l in lists)
            testId(
              'designer.banner.useForAdd.${l.label}',
              TextButton(
                onPressed: widget.onUseForAdd == null ? null : () => widget.onUseForAdd!(l),
                child: Text('${_listName(l)}${l.addFormRef == null || l.addFormRef!.isEmpty ? '' : ' (replaces ${l.addFormRef})'}'),
              ),
            ),
        ]),
      ),
    );
  }

  Widget? _banner() {
    final uses = _uses;
    if (uses == null) return null;
    final wizard = _wizardBanner(uses);
    if (wizard != null) {
      final rest = uses.length < 2 ? null : _sharedBanner(uses);
      return rest == null ? wizard : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [wizard, rest]);
    }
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
    final inline = _inlineFormsBanner(uses);
    if (uses.length < 2) return inline;
    final shared = _sharedBanner(uses);
    return inline == null ? shared : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [shared, inline]);
  }

  /// "Used in n places", each a link with "Duplicate for this place" (DS4.11).
  Widget _sharedBanner(List<ConfigUseInfo> uses) {
    return testId(
      'designer.banner.shared',
      Container(
        color: Colors.blue.shade50,
        padding: const EdgeInsets.all(8),
        child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
          Text('Used in ${uses.length} places; every change applies to all of them:', style: const TextStyle(fontSize: 12)),
          for (final u in uses) ...[
            InkWell(
              onTap: (u.holderId ?? u.ownerId) == null ? null : () => widget.onOpenNode((u.holderId ?? u.ownerId)!),
              child: Text(u.where, style: const TextStyle(fontSize: 12, decoration: TextDecoration.underline)),
            ),
            // a copy of the form for this place only (DS4.11, D4b)
            if (u.nodeId != null && widget.onDuplicateForPlace != null)
              // a small icon: the banner stays as high as before D4b
              testId(
                'designer.banner.duplicateFor.${u.nodeId}',
                Tooltip(
                  message: 'Duplicate for this place',
                  child: InkWell(
                    onTap: () => widget.onDuplicateForPlace!(u),
                    child: Icon(Icons.call_split, size: 14, color: Colors.blue.shade700),
                  ),
                ),
              ),
          ],
        ]),
      ),
    );
  }

  /// The link of the inline forms [holder] in form [owner] (from its tree).
  String? _linkOf(String? owner, String? holder) {
    if (owner == null || holder == null) return null;
    final forms = widget.root.children.where((c) => c.isCollection && c.label == 'dataForms').firstOrNull;
    final tree = forms?.children.where((f) => f.label == owner).firstOrNull?.formTree;
    String? found;
    void walk(Object? n) {
      if (found != null) return;
      if (n is List) {
        for (final c in n) {
          walk(c);
        }
      } else if (n is Map) {
        if (n['kind'] == formRefKind && n['code'] == holder) {
          found = n['link'] as String?;
          return;
        }
        for (final v in n.values) {
          if (v is Map || v is List) walk(v);
        }
      }
    }
    walk(tree);
    return found;
  }

  /// The uses of this form as inline forms (a FormRef's `form`, DS4.11, DS4.21).
  List<ConfigUseInfo> get _inlineUses => [for (final u in _uses ?? const <ConfigUseInfo>[]) if (u.typeCode == 'FormRefForm') u];

  /// The pieces not drawn where the form is shown as inline forms: each
  /// use's link Input (code → the words on its box; DS4.11, D4b).
  Map<String, String> _notDrawn() {
    final out = <String, List<String>>{};
    for (final u in _inlineUses) {
      final link = _linkOf(u.ownerCode, u.holderCode);
      if (link == null) continue;
      final code = _form?.allBoxes.where((b) => b.isInput && b.binding == link).firstOrNull?.code;
      if (code != null) out.putIfAbsent(code, () => []).add('${u.holderCode} (${u.ownerCode})');
    }
    return {for (final e in out.entries) e.key: 'not drawn there: set by the server in inline forms ${e.value.join(', ')}'};
  }

  /// A line per use as inline forms (DS4.11, DS4.21; D4b), also for one use:
  /// "shown as inline forms in phones (contactForm): contact is not drawn
  /// there; Tables, inline forms and buttons are left out".
  Widget? _inlineFormsBanner(List<ConfigUseInfo> uses) {
    final inline = [for (final u in uses) if (u.typeCode == 'FormRefForm') u];
    if (inline.isEmpty) return null;
    return testId(
      'designer.banner.inlineForms',
      Container(
        color: Colors.blueGrey.shade50,
        padding: const EdgeInsets.all(8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final u in inline)
            testId(
              'designer.banner.inlineForms.${u.holderCode}',
              InkWell(
                onTap: u.holderId == null ? null : () => widget.onOpenNode(u.holderId!),
                child: Text(
                  'shown as inline forms in ${u.holderCode} (${u.ownerCode})'
                  '${_linkOf(u.ownerCode, u.holderCode) == null ? '' : ': ${_linkOf(u.ownerCode, u.holderCode)} is not drawn there'}'
                  '; Tables, inline forms and buttons are left out',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
        ]),
      ),
    );
  }

  /// The canvas marks of the "please check" lines (code → red, words).
  Map<String, (bool, String)> _checks() {
    final out = <String, (bool, String)>{};
    for (final l in widget.pleaseCheck?.lines ?? const <PasteLineInfo>[]) {
      final had = out[l.code];
      out[l.code] = ((had?.$1 ?? false) || l.red, [if (had != null) had.$2, l.words ?? l.line].join(' · '));
    }
    return out;
  }

  /// The lasting "please check" list after a paste (DS4.12, D4b): red and
  /// yellow lines, each a link selecting its piece, closed one by one or
  /// all; the removed reload entries as grey lines.
  Widget? _pleaseCheck(DesignerForm form) {
    final c = widget.pleaseCheck;
    if (c == null) return null;
    return testId(
      'designer.pleaseCheck',
      Container(
        color: Colors.orange.shade50,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(child: Text('Please check (after the paste):', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
            testId(
              'designer.pleaseCheck.close',
              IconButton(
                icon: const Icon(Icons.close, size: 14),
                tooltip: 'Close the list',
                visualDensity: VisualDensity.compact,
                onPressed: () => widget.onCloseCheck?.call(null),
              ),
            ),
          ]),
          for (final l in c.lines)
            testId(
              'designer.pleaseCheck.${l.code}',
              Row(children: [
                Icon(Icons.circle, size: 9, color: l.red ? Colors.red.shade600 : Colors.amber.shade700),
                const SizedBox(width: 6),
                Expanded(
                  child: InkWell(
                    onTap: () {
                      final id = form.boxByCode(l.code)?.id;
                      if (id != null) widget.onSelect(id);
                    },
                    child: Text('${l.code}: ${l.words ?? l.line}',
                        style: const TextStyle(fontSize: 12, decoration: TextDecoration.underline)),
                  ),
                ),
                testId(
                  'designer.pleaseCheck.${l.code}.close',
                  InkWell(onTap: () => widget.onCloseCheck?.call(l.code), child: const Icon(Icons.close, size: 12)),
                ),
              ]),
            ),
          for (final r in c.removed)
            Text(r, style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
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
    return atDesignerWidth(
      _width,
      (_) => testId(
        'designer.preview',
        FormRendererView(
          // rebuilt per version, record and mode; the open tab is the
          // editor's (DS3.11: kept across rebuilds, shared with the canvas)
          key: ValueKey('preview.${form.code}.$_version.$_recordId.$_asUser.${_width.name}'),
          form: description,
          entityId: _recordId,
          initialValues: values == null ? null : Map<String, dynamic>.of(values),
          preview: true,
          previewAsUser: _asUser,
          openTabs: widget.openPages == null ? null : Map.of(widget.openPages!),
          onTabChanged: widget.onOpenPage,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.kinds == null) return const Center(child: CircularProgressIndicator());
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
    final active = _active;
    final banner = _banner();
    final canvas = Focus(
      focusNode: _canvasFocus,
      onKeyEvent: _onCanvasKey,
      child: GestureDetector(
        onTap: () => _canvasFocus.requestFocus(),
        child: DesignerCanvas(
          form: form,
          selectedId: widget.selectedId,
          tool: active,
          verdicts: _verdictsFor(form, active),
          dragging: _dragging != null,
          flash: _flash,
          hidden: _asUser ? const {} : _hidden,
          width: _width,
          openPages: widget.openPages ?? const {},
          onOpenPage: widget.onOpenPage,
          selectedIds: widget.selectedIds,
          onHints: _hints,
          onSelectMore: widget.onSelectMore == null
              ? null
              : (id, range) {
                  _canvasFocus.requestFocus();
                  setState(() => _refusal = null);
                  widget.onSelectMore!(id, range: range);
                },
          onSelect: (id) {
            _canvasFocus.requestFocus();
            setState(() => _refusal = null);
            widget.onSelect(id);
          },
          onPlace: _place,
          onRefuse: _refuse,
          onPlus: _plus,
          onMoveColumn: _moveColumn,
          onDragStart: _dragStart,
          onDragEnd: _dragEnd,
          onMenu: widget.onMenu == null ? null : (b, at) => widget.onMenu!(b.id!, at),
          onOpenForm: widget.onOpenForm,
          notDrawn: _notDrawn(),
          onFormMenu: widget.onFormMenu,
          checks: _checks(),
        ),
      ),
    );
    final refusal = widget.pasteRefusal ?? _refusal;
    final check = _pleaseCheck(form);
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _toolbar(),
          if (refusal != null)
            testId(
              'designer.refusal',
              Container(
                color: Colors.red.shade50,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(children: [
                  Icon(Icons.block, size: 14, color: Colors.red.shade700),
                  const SizedBox(width: 6),
                  Expanded(child: Text(refusal, style: TextStyle(fontSize: 12, color: Colors.red.shade900))),
                ]),
              ),
            ),
          if (banner != null) banner,
          if (check != null && !_preview) check,
          if (widget.selectionBar != null && !_preview) widget.selectionBar!,
          const Divider(height: 1),
          Expanded(
            child: LayoutBuilder(builder: (context, c) {
              // the pane's width, for the toolbar's "scrolls" (FD83 A)
              final w = c.maxWidth;
              if (_narrowPane != w) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && _narrowPane != w) setState(() => _narrowPane = w);
                });
              }
              return _preview ? _previewPane(form) : canvas;
            }),
          ),
        ]),
      ),
      const VerticalDivider(width: 1, thickness: 1),
      SizedBox(
        width: 360,
        child: DesignerSidebar(
          form: form,
          slot: form.focusSlot(widget.selectedId),
          service: widget.service,
          version: _version,
          kinds: widget.kinds,
          table: table,
          tableEntity: tableEntity,
          tool: _tool,
          onTool: _setTool,
          onDragStart: _dragStart,
          onDragEnd: _dragEnd,
          onAddColumn: _addColumn,
          properties: widget.properties,
        ),
      ),
    ]);
  }
}
