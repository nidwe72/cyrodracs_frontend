// The tree editor of renderers and forms (renderables.md RN7.3, RN15.16;
// formDesigner.md DS5, DS6.2; mock-up mock-1b6; phase 1b-6): the steps on
// the tree (insert, move, delete, copy, rename; each saved at once as one
// step of the session's undo log), the tool row, the insert list, the
// property panel made from the kinds' descriptors (saved on Save) and the
// preview of the whole renderer with the selected piece outlined.

import 'package:flutter/material.dart';

import '../basic/render_query.dart';
import '../core/rendered.dart';
import '../models/app_config_node.dart';
import '../widgets/rendered/icon_names.dart';
import '../widgets/rendered/rendered_view.dart';
import '../widgets/test_id.dart';
import 'app_config_service.dart';
import 'config_kinds.dart';
import 'editor_tree.dart';
import 'pending_edits.dart';

/// The hint of a converted renderer (parley P123 A, P127 A): since the
/// switch (phase 1b-8) its tree is edited, and the first saved step deletes
/// the template; no tree is read-only any more ([EditorOwner.readOnly]
/// stays for a later lock).
const convertedTreeHint = 'converted; edit it in the tree';

/// Where a selected node stands in the editor's tree: its path from the
/// root ([path].last is the node) and the renderer or form it belongs to.
class TreePlace {
  TreePlace(this.path, this.kinds);

  final List<AppConfigNode> path;
  final ConfigKinds kinds;

  AppConfigNode get node => path.last;

  AppConfigNode? get container => path.length >= 2 ? path[path.length - 2] : null;

  /// The renderer or form (null outside them).
  EditorOwner? get owner {
    for (final n in path.reversed) {
      if (n is EditorNode) return n.owner;
    }
    final n = node;
    if (n.isEntityRenderer && n.rendererTree != null && n.id != null) {
      return EditorOwner(
          id: n.id!,
          code: n.label,
          form: false,
          converted: n.template?.isNotEmpty ?? false,
          entityType: n.entityValue);
    }
    if (n.typeCode == 'DataForm' && n.id != null && n.children.any((c) => c is EditorNode)) {
      return EditorOwner(id: n.id!, code: n.label, form: true, entityType: n.entityValue);
    }
    return null;
  }

  bool get readOnly => owner?.readOnly ?? false;

  /// A converted renderer's tree (it still has its template).
  bool get converted => owner?.converted ?? false;

  /// True for a piece (an Input or a Table of a tree form included).
  bool get isPiece => owner != null && kinds.isPiece(node.typeCode) && node.id != null;

  /// The node's kind holds pieces (a renderer, a slot, a box, an optional group).
  bool holds(AppConfigNode n) =>
      n.id != null && (n.isEntityRenderer || (kinds.kind(n.typeCode)?.childrenRelation != null && n.typeCode != 'DataForm'));

  List<AppConfigNode> piecesOf(AppConfigNode n) =>
      [for (final c in n.children) if (c.isInstance && kinds.isPiece(c.typeCode) && c.id != null) c];

  int get index => container == null ? -1 : piecesOf(container!).indexWhere((c) => identical(c, node));

  /// A move of the selected piece: up, down, into the piece above (→) or
  /// out of its box (←); null when it cannot go there.
  ({int parentId, int? position, String step})? move(String direction) {
    if (!isPiece || readOnly) return null;
    final c = container!;
    final i = index;
    final pieces = piecesOf(c);
    final code = node.label;
    switch (direction) {
      case 'up':
        return i > 0 ? (parentId: c.id!, position: i - 1, step: 'move $code up') : null;
      case 'down':
        return i >= 0 && i < pieces.length - 1 ? (parentId: c.id!, position: i + 1, step: 'move $code down') : null;
      case 'in':
        if (i <= 0) return null;
        final above = pieces[i - 1];
        final kind = kinds.kind(above.typeCode);
        final takes = kind?.childrenRelation != null || kind?.relation('content') != null;
        return takes ? (parentId: above.id!, position: null, step: 'move $code into ${above.label}') : null;
      case 'out':
        // the box it stands in: a slot's composite, or the box itself
        final slot = kinds.isSlotKind(c.typeCode ?? '') && c.typeCode != 'FormContent';
        final holderAt = path.length - (slot ? 3 : 2);
        if (holderAt < 1) return null;
        final holder = path[holderAt];
        final outer = path[holderAt - 1];
        if (!kinds.isPiece(holder.typeCode) || !holds(outer)) return null;
        final at = piecesOf(outer).indexWhere((p) => identical(p, holder));
        if (at < 0) return null;
        return (parentId: outer.id!, position: at + 1, step: 'move $code out of ${holder.label}');
    }
    return null;
  }

  /// Where an insert goes: into the selected node when it holds pieces
  /// (at the end), else right after the selected piece; null: nowhere.
  ({int parentId, String? slot, int? position, String parentKind, AppConfigNode? holder})? get insertTarget {
    if (owner == null || readOnly) return null;
    final n = node;
    if (n is EditorNode && n.isEmptySlot) {
      return (parentId: n.slotOwnerId!, slot: n.emptySlot, position: null, parentKind: n.typeCode!, holder: null);
    }
    if (holds(n)) {
      return (parentId: n.id!, slot: null, position: null, parentKind: n.isEntityRenderer ? 'EntityRenderer' : n.typeCode!, holder: n);
    }
    if (isPiece && container != null && holds(container!)) {
      final c = container!;
      return (
        parentId: c.id!,
        slot: null,
        position: index + 1,
        parentKind: c.isEntityRenderer ? 'EntityRenderer' : c.typeCode!,
        holder: c
      );
    }
    return null;
  }
}

/// The groups of kinds the insert list offers for a parent of [parentKind]
/// (mock-up mock-1b6 screen 2; forms: Input and Table first, then the
/// kinds a form does not draw yet, parley P128 A); [holder] is the node
/// that takes the new piece (its layout, hints and rule are offered while
/// it has none).
List<(String, List<String>)> insertKinds(ConfigKinds kinds, String parentKind, {required bool form, AppConfigNode? holder}) {
  final allowed = kinds.kind(parentKind)?.childrenRelation?.allowedKinds ?? const <String>[];
  final out = <(String, List<String>)>[];
  if (form) {
    final fields = [for (final k in formFieldKinds) if (allowed.contains(k)) k];
    if (fields.isNotEmpty) out.add(('Form fields', fields));
    final buttons = [for (final k in formButtonKinds) if (allowed.contains(k)) k];
    if (buttons.isNotEmpty) out.add(('Buttons', buttons));
    // a Tabs holds only Tabs, a Tab stands only in a Tabs (phase 3-9; the server refuses it elsewhere)
    final tabs = [
      for (final k in formTabKinds)
        if (allowed.contains(k) && (k == 'Tab') == (parentKind == 'Tabs')) k,
    ];
    if (tabs.isNotEmpty) out.add(('Tabs', tabs));
    // a Wizard only in the content slot, a Step only in a Wizard (phase 3-11; the server refuses them elsewhere)
    final wizard = [
      for (final k in formWizardKinds)
        if (allowed.contains(k) && (k == 'Step' ? parentKind == 'Wizard' : parentKind == 'FormContent')) k,
    ];
    if (wizard.isNotEmpty) out.add(('Wizard', wizard));
    final rest = [for (final k in allowed) if (!formOnlyKinds.contains(k)) k];
    if (rest.isNotEmpty) out.add((formPiecesGroup, rest));
  } else {
    // a renderer never draws an input field, a table or an action (the server refuses them)
    final placed = <String>{...formOnlyKinds};
    for (final (name, group) in insertGroups) {
      final ks = [for (final k in group) if (allowed.contains(k)) k];
      placed.addAll(ks);
      if (ks.isNotEmpty) out.add((name, ks));
    }
    final rest = [for (final k in allowed) if (!placed.contains(k)) k];
    if (rest.isNotEmpty) out.add(('More', rest));
  }
  // a layout, hints and a rule for the holder while it has none
  if (holder != null) {
    final kind = kinds.kind(holder.isEntityRenderer ? 'EntityRenderer' : holder.typeCode);
    final present = {for (final c in holder.children) c.typeCode};
    final settings = <String>[];
    for (final rel in const ['layout', 'hints', 'visibilityRule']) {
      final r = kind?.relation(rel);
      if (r == null || r.multiple) continue;
      if (r.allowedKinds.any(present.contains)) continue;
      settings.addAll(r.allowedKinds);
    }
    if (settings.isNotEmpty) out.add(('Layout and rules', settings));
  }
  return out;
}

/// A code for a new [kind] that its renderer or form does not have yet.
String suggestCode(String kind, Set<String> taken) {
  final base = switch (kind) {
    'DataFormElement' => 'input',
    _ => kind[0].toLowerCase() + kind.substring(1),
  };
  var n = 1;
  while (taken.contains('$base$n')) {
    n++;
  }
  return '$base$n';
}

/// The required properties of [kind] without a default (BUG-insert, decided
/// A, phase 3-7): a node of [kind] inserted without them does not load
/// (`MISSING_REQUIRED`), so the server refuses the insert; the insert
/// dialog and the designer's Pieces tab ask for them and send them with it.
List<PropertyInfo> requiredProperties(ConfigKinds? kinds, String kind) => [
      for (final p in kinds?.kind(kind)?.properties ?? const <PropertyInfo>[])
        if (p.required && p.defaultValue == null && !p.multiValued) p,
    ];

/// Why the [values] of the required [properties] are not complete; null: complete.
String? requiredValuesProblem(List<PropertyInfo> properties, Map<String, String> values) {
  for (final p in properties) {
    final v = (values[p.name] ?? '').trim();
    if (v.isEmpty) return '${p.name} is required';
    if ((p.javaType == 'java.lang.Integer' || p.javaType == 'int') && int.tryParse(v) == null) {
      return '${p.name} must be a whole number';
    }
  }
  return null;
}

/// The [values] of [properties] as the insert sends them (an enum or a value
/// set in the row's enum value, else in its code).
List<ChildValueInput> requiredValueInputs(List<PropertyInfo> properties, Map<String, String> values) => [
      for (final p in properties)
        p.enumValued
            ? ChildValueInput.enumValue(p.typeCode, values[p.name]?.trim())
            : ChildValueInput.text(p.typeCode, values[p.name]?.trim()),
    ];

/// The fields of required [properties] (BUG-insert): a dropdown for an enum
/// and the icon set, a checkbox for a yes/no, else a text field. Writes
/// into [values] and calls [onChanged]; test ids `<idPrefix>.<name>`.
class RequiredValuesFields extends StatefulWidget {
  const RequiredValuesFields(
      {super.key, required this.properties, required this.values, required this.onChanged, required this.idPrefix});

  final List<PropertyInfo> properties;
  final Map<String, String> values;
  final VoidCallback onChanged;
  final String idPrefix;

  @override
  State<RequiredValuesFields> createState() => _RequiredValuesFieldsState();
}

class _RequiredValuesFieldsState extends State<RequiredValuesFields> {
  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final p in widget.properties) Padding(padding: const EdgeInsets.only(top: 8), child: _field(p)),
    ]);
  }

  void _set(PropertyInfo p, String? v) {
    setState(() {
      if (v == null || v.isEmpty) {
        widget.values.remove(p.name);
      } else {
        widget.values[p.name] = v;
      }
    });
    widget.onChanged();
  }

  Widget _field(PropertyInfo p) {
    final id = '${widget.idPrefix}.${p.name}';
    final label = '${p.name} *';
    if (p.isBoolean) {
      widget.values.putIfAbsent(p.name, () => 'false');
      return testId(
          id,
          CheckboxListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(label),
            value: widget.values[p.name] == 'true',
            onChanged: (b) => _set(p, '${b ?? false}'),
          ));
    }
    final choices = p.enumValues ?? (p.valueSet == 'icon' ? rendererIcons.keys.toList() : null);
    if (choices != null) {
      final v = widget.values[p.name];
      return testId(
          id,
          DropdownButtonFormField<String>(
            initialValue: choices.contains(v) ? v : null,
            isExpanded: true,
            decoration: InputDecoration(labelText: label, isDense: true),
            items: [for (final e in choices) DropdownMenuItem(value: e, child: Text(e))],
            onChanged: (e) => _set(p, e),
          ));
    }
    return testId(
        id,
        TextFormField(
          initialValue: widget.values[p.name],
          decoration: InputDecoration(
            labelText: label,
            isDense: true,
            helperText: p.valueSet == null ? null : 'one of the set ${p.valueSet}',
          ),
          onChanged: (v) => _set(p, v),
        ));
  }
}

/// Asks for the required values of a new [kind] (BUG-insert; the designer's
/// Pieces tab): the values to send with the insert, null when cancelled.
/// Without required properties it returns an empty list at once.
Future<List<ChildValueInput>?> showRequiredValuesDialog(BuildContext context,
    {required String kind, required List<PropertyInfo> properties}) async {
  if (properties.isEmpty) return const [];
  final values = <String, String>{};
  return showDialog<List<ChildValueInput>>(
    context: context,
    builder: (context) => StatefulBuilder(builder: (context, setState) {
      final problem = requiredValuesProblem(properties, values);
      return AlertDialog(
        title: Text('New ${kindLabel(kind)}'),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('A ${kindLabel(kind)} needs these values:', style: const TextStyle(fontSize: 13)),
              RequiredValuesFields(
                  properties: properties, values: values, idPrefix: 'requiredValues.value', onChanged: () => setState(() {})),
              if (problem != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(problem, style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                ),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          testId(
            'requiredValues.ok',
            FilledButton(
              onPressed: problem == null ? () => Navigator.pop(context, requiredValueInputs(properties, values)) : null,
              child: const Text('Add'),
            ),
          ),
        ],
      );
    }),
  );
}

/// The insert list: the kinds by group, the new node's code (new in the
/// renderer or form, parley P92) and (BUG-insert, phase 3-7) the required
/// values of the chosen kind, read from [kinds]. Returns the kind, the code
/// and the values to send with the insert.
Future<(String, String, List<ChildValueInput>)?> showInsertDialog(BuildContext context,
    {required List<(String, List<String>)> groups, required Set<String> taken, required String where, ConfigKinds? kinds}) {
  return showDialog<(String, String, List<ChildValueInput>)>(
    context: context,
    builder: (_) => _InsertDialog(groups: groups, taken: taken, where: where, kinds: kinds),
  );
}

class _InsertDialog extends StatefulWidget {
  const _InsertDialog({required this.groups, required this.taken, required this.where, this.kinds});

  final List<(String, List<String>)> groups;
  final Set<String> taken;
  final String where;
  final ConfigKinds? kinds;

  @override
  State<_InsertDialog> createState() => _InsertDialogState();
}

class _InsertDialogState extends State<_InsertDialog> {
  String? _kind;
  final _code = TextEditingController();
  /// The required values of the chosen kind, by property name.
  final Map<String, String> _values = {};

  List<PropertyInfo> get _required => _kind == null ? const [] : requiredProperties(widget.kinds, _kind!);

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  String? get _problem {
    final c = _code.text.trim();
    if (_kind == null) return 'Choose a kind';
    if (c.isEmpty) return 'A code is needed';
    if (widget.taken.contains(c)) return "'$c' is taken in this renderer or form";
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final problem = _problem;
    final required = _required;
    final missing = required.isEmpty ? null : requiredValuesProblem(required, _values);
    return AlertDialog(
      title: Text('Insert ${widget.where}'),
      content: SizedBox(
        width: 380,
        height: 470,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: ListView(children: [
              for (final (name, kinds) in widget.groups) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 2),
                  child: Text(name, style: TextStyle(fontSize: 12, color: Colors.grey.shade700, fontWeight: FontWeight.w500)),
                ),
                for (final k in kinds)
                  testId(
                    'treeEditor.insert.kind.$k',
                    ListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      selected: _kind == k,
                      title: Text(kindLabel(k)),
                      onTap: () => setState(() {
                        final old = _kind;
                        _kind = k;
                        if (old != k) _values.clear();
                        if (_code.text.isEmpty || (old != null && _code.text == suggestCode(old, widget.taken))) {
                          _code.text = suggestCode(k, widget.taken);
                        }
                      }),
                    ),
                  ),
              ],
            ]),
          ),
          testId(
            'treeEditor.insert.code',
            TextField(
              controller: _code,
              decoration: InputDecoration(labelText: 'Code', errorText: _kind == null ? null : problem),
              onChanged: (_) => setState(() {}),
            ),
          ),
          // the chosen kind's required values (BUG-insert): sent with the insert
          if (required.isNotEmpty)
            RequiredValuesFields(
              key: ValueKey('required.$_kind'),
              properties: required,
              values: _values,
              idPrefix: 'treeEditor.insert.value',
              onChanged: () => setState(() {}),
            ),
          if (missing != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: testId('treeEditor.insert.missing',
                  Text(missing, style: TextStyle(fontSize: 12, color: Colors.grey.shade700))),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        testId(
          'treeEditor.insert.ok',
          FilledButton(
            onPressed: problem == null && missing == null
                ? () => Navigator.pop(context, (_kind!, _code.text.trim(), requiredValueInputs(required, _values)))
                : null,
            child: const Text('Insert'),
          ),
        ),
      ],
    );
  }
}

/// Asks for a code (rename, copy): new in the renderer or form.
Future<String?> showCodeDialog(BuildContext context,
    {required String title, required String initial, required Set<String> taken}) {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(builder: (context, setState) {
      final c = controller.text.trim();
      final problem = c.isEmpty ? 'A code is needed' : (taken.contains(c) ? "'$c' is taken in this renderer or form" : null);
      return AlertDialog(
        title: Text(title),
        content: testId(
          'treeEditor.code',
          TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(labelText: 'Code', errorText: problem),
            onChanged: (_) => setState(() {}),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          testId('treeEditor.code.ok',
              FilledButton(onPressed: problem == null ? () => Navigator.pop(context, c) : null, child: const Text('OK'))),
        ],
      );
    }),
  );
}

/// The tool row over the tree (mock-up mock-1b6 screen 1): insert, the
/// moves ↑ ↓ → ← (also Alt+arrow), delete, copy, rename, undo and redo with
/// the names of their steps, and the save state of the last step.
class TreeToolRow extends StatelessWidget {
  const TreeToolRow({
    super.key,
    required this.onInsert,
    required this.canMove,
    required this.onMove,
    required this.onDelete,
    required this.onCopy,
    required this.onRename,
    required this.onUndo,
    required this.onRedo,
    this.onRestore,
    required this.session,
    required this.lastStep,
    this.undoTip,
    this.redoTip,
  });

  /// The tooltips of undo and redo when the editor knows more than the
  /// step's name (its form, FD29 A); null: "Undo: <step>".
  final String? undoTip;
  final String? redoTip;

  final VoidCallback? onInsert;
  /// Whether the selected piece can move in a direction (up, down, in, out).
  final bool Function(String direction) canMove;
  final void Function(String direction) onMove;
  final VoidCallback? onDelete;
  final VoidCallback? onCopy;
  final VoidCallback? onRename;
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;

  /// Puts the whole configuration back to the session copy (FD23 A).
  final VoidCallback? onRestore;
  final ConfigSessionInfo session;
  final ValueNotifier<ConfigStepResult?> lastStep;

  Widget _button(String id, IconData icon, String tip, VoidCallback? onPressed) => testId(
        'treeEditor.$id',
        IconButton(
          icon: Icon(icon, size: 16),
          tooltip: tip,
          padding: const EdgeInsets.all(4),
          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
          onPressed: onPressed,
        ),
      );

  VoidCallback? _moveCallback(String d) => canMove(d) ? () => onMove(d) : null;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.grey.shade50,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          _button('insert', Icons.add, 'Insert …', onInsert),
          _button('up', Icons.arrow_upward, 'Move up (Alt+↑)', _moveCallback('up')),
          _button('down', Icons.arrow_downward, 'Move down (Alt+↓)', _moveCallback('down')),
          _button('in', Icons.arrow_forward, 'Into the piece above (Alt+→)', _moveCallback('in')),
          _button('out', Icons.arrow_back, 'Out of its box (Alt+←)', _moveCallback('out')),
          _button('delete', Icons.delete_outline, 'Delete', onDelete),
          _button('copy', Icons.copy, 'Copy', onCopy),
          _button('rename', Icons.drive_file_rename_outline, 'Rename', onRename),
          _button('undo', Icons.undo,
              session.undoSteps.isEmpty ? 'Nothing to undo' : undoTip ?? 'Undo: ${session.undoSteps.first}', onUndo),
          _button('redo', Icons.redo,
              session.redoSteps.isEmpty ? 'Nothing to redo' : redoTip ?? 'Redo: ${session.redoSteps.first}', onRedo),
          _button('restore', Icons.settings_backup_restore,
              'Restore all: back to the session copy${session.copyTakenAt == null ? '' : ' of ${session.copyTakenAt}'}', onRestore),
        ]),
        ValueListenableBuilder<ConfigStepResult?>(
          valueListenable: lastStep,
          builder: (context, r, _) {
            if (r == null) return const SizedBox.shrink();
            final (text, color) = switch (r.state) {
              ConfigStepState.saved => ('saved · checked${r.step == null ? '' : ': ${r.step}'}', Colors.green.shade700),
              ConfigStepState.notSaved => ('not saved: changed elsewhere; reload', Colors.orange.shade800),
              ConfigStepState.refused => ('refused: ${r.message ?? ''}', Colors.red.shade700),
            };
            return Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
              child: testId('treeEditor.saveState',
                  Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: color))),
            );
          },
        ),
      ]),
    );
  }
}

/// The property panel of a piece, slot, layout, hints or rule (mock-up
/// mock-1b6 screen 3): the kind's properties from its descriptor (a check
/// box for a yes/no value, a choice for an enum, else a text; a list as
/// comma separated text), saved together on Save (parley P132 A); below
/// it the preview of the renderer with the piece outlined (P131 A).
class PiecePanel extends StatefulWidget {
  const PiecePanel({
    super.key,
    required this.node,
    required this.kinds,
    required this.service,
    required this.onTreeChanged,
    this.renderQuery = const RenderQuery(),
    this.pending,
  });

  final EditorNode node;
  final ConfigKinds kinds;
  final AppConfigService service;
  final void Function(AppConfigNode tree) onTreeChanged;
  final RenderQuery renderQuery;

  /// The editor's unsaved changes (FD34 B, FD30 A): the panel reports its
  /// changes there, so leaving the piece asks Save / Discard / Stay.
  final PendingEdits? pending;

  @override
  State<PiecePanel> createState() => _PiecePanelState();
}

class _PiecePanelState extends State<PiecePanel> {
  final _text = <String, TextEditingController>{};
  final _values = <String, String?>{};
  String? _error;
  bool _saving = false;

  KindInfo? get _kind => widget.kinds.kind(widget.node.typeCode);

  String? _loaded(PropertyInfo p) {
    final v = widget.node.value(p.name);
    if (v == null) return null;
    if (v is List) return v.join(', ');
    return '$v';
  }

  @override
  void initState() {
    super.initState();
    for (final p in _kind?.properties ?? const <PropertyInfo>[]) {
      final v = _loaded(p);
      if (p.isBoolean || (p.enumValues != null && !p.multiValued)) {
        _values[p.name] = v;
      } else {
        _text[p.name] = TextEditingController(text: v ?? '');
      }
    }
    widget.pending?.attach(this, piece: widget.node.label, count: () => _changeCount, save: _save);
  }

  @override
  void dispose() {
    widget.pending?.detach(this);
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  String? _current(PropertyInfo p) => _text.containsKey(p.name) ? _text[p.name]!.text : _values[p.name];

  int get _changeCount => (_kind?.properties ?? const []).where((p) => (_current(p) ?? '') != (_loaded(p) ?? '')).length;

  bool get _dirty => _changeCount > 0;

  int _reported = 0;

  /// Tells the editor when the number of unsaved changes moved (after the frame).
  void _report() {
    final n = _changeCount;
    if (n == _reported) return;
    _reported = n;
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.pending?.changed());
  }

  List<ChildValueInput> _changes() {
    final out = <ChildValueInput>[];
    for (final p in _kind?.properties ?? const <PropertyInfo>[]) {
      final now = _current(p) ?? '';
      if (now == (_loaded(p) ?? '')) continue;
      ChildValueInput one(String? v) => p.enumValued ? ChildValueInput.enumValue(p.typeCode, v) : ChildValueInput.text(p.typeCode, v);
      if (p.multiValued) {
        final parts = [for (final s in now.split(',')) if (s.trim().isNotEmpty) s.trim()];
        out.addAll(parts.isEmpty ? [one(null)] : parts.map(one));
      } else {
        out.add(one(now.isEmpty ? null : now));
      }
    }
    return out;
  }

  /// Saves the changed properties as one step (FD34 B); true when saved.
  Future<bool> _save() async {
    final id = widget.node.id;
    if (id == null) return false;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      widget.service.nextStep = 'change ${widget.node.label}';
      final tree = await widget.service.setChildValues(id, values: _changes());
      if (tree != null) widget.onTreeChanged(tree);
      return tree != null;
    } catch (e) {
      if (mounted) setState(() => _error = e is ConfigChangeException ? e.message : '$e');
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(PropertyInfo p, bool readOnly) {
    final label = p.name + (p.required ? ' *' : '');
    final id = 'pieceEditor.prop.${p.name}';
    if (p.isBoolean) {
      final v = (_values[p.name] ?? p.defaultValue ?? 'false').toLowerCase() == 'true';
      return testId(
          id,
          CheckboxListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(label),
            value: v,
            onChanged: readOnly ? null : (b) => setState(() => _values[p.name] = '${b ?? false}'),
          ));
    }
    if (p.enumValues != null && !p.multiValued) {
      final items = ['', ...p.enumValues!];
      final v = _values[p.name] ?? '';
      return testId(
          id,
          DropdownButtonFormField<String>(
            initialValue: items.contains(v) ? v : '',
            decoration: InputDecoration(labelText: label, isDense: true),
            items: [
              for (final e in items)
                DropdownMenuItem(value: e, child: Text(e.isEmpty ? '(default${p.defaultValue == null ? '' : ': ${p.defaultValue}'})' : e)),
            ],
            onChanged: readOnly ? null : (e) => setState(() => _values[p.name] = (e == null || e.isEmpty) ? null : e),
          ));
    }
    return testId(
        id,
        TextField(
          controller: _text[p.name],
          readOnly: readOnly,
          decoration: InputDecoration(
            labelText: label,
            isDense: true,
            hintText: p.defaultValue == null ? (p.multiValued ? 'a, b, c' : null) : 'default: ${p.defaultValue}',
            helperText: p.valueSet == null ? null : 'one of the set ${p.valueSet}',
          ),
          onChanged: (_) => setState(() {}),
        ));
  }

  @override
  Widget build(BuildContext context) {
    final node = widget.node;
    final readOnly = node.owner.readOnly;
    final props = _kind?.properties ?? const <PropertyInfo>[];
    _report();
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text('${kindLabel(node.typeCode)} · ${node.label}',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
      Text('${node.owner.form ? 'form' : 'renderer'} ${node.owner.code}',
          style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
      if (node.owner.converted) const ConvertedHint(),
      if (node.isEmptySlot)
        const Padding(
          padding: EdgeInsets.only(top: 12),
          child: Text('Empty slot: select it and insert a piece (the slot is stored with it).'),
        ),
      const SizedBox(height: 8),
      if (!node.isEmptySlot && props.isEmpty) const Text('No properties.'),
      for (final p in props) Padding(padding: const EdgeInsets.only(bottom: 8), child: _field(p, readOnly)),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: testId('pieceEditor.error', Text(_error!, style: const TextStyle(color: Colors.red))),
        ),
      if (!node.isEmptySlot && props.isNotEmpty)
        Align(
          alignment: Alignment.centerLeft,
          child: testId(
            'pieceEditor.save',
            FilledButton(
              onPressed: readOnly || _saving || !_dirty ? null : _save,
              child: Text(_dirty ? 'Save' : 'Saved'),
            ),
          ),
        ),
      if (!node.owner.form) ...[
        const Divider(height: 32),
        RendererPreview(
          key: ValueKey('preview.${node.owner.code}'),
          renderer: node.owner.code,
          highlight: node.isEmptySlot ? null : node.label,
          query: widget.renderQuery,
          version: widget.service.session?.version,
        ),
      ],
    ]);
  }
}

/// The hint line of a converted renderer: its tree is edited here.
class ConvertedHint extends StatelessWidget {
  const ConvertedHint({super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: testId(
          'treeEditor.converted',
          Row(children: [
            Icon(Icons.edit_note, size: 14, color: Colors.grey.shade700),
            const SizedBox(width: 6),
            Flexible(child: Text(convertedTreeHint, style: TextStyle(color: Colors.grey.shade800))),
          ]),
        ),
      );
}

/// The preview of a renderer (parley P131 A): a record of its entity type
/// drawn by the render query in a context, with the trace, the selected
/// piece ([highlight]) outlined; a note when that piece is not drawn for
/// this record. [version] reloads it after every step.
class RendererPreview extends StatefulWidget {
  const RendererPreview({super.key, required this.renderer, this.highlight, this.query = const RenderQuery(), this.version});

  final String renderer;
  final String? highlight;
  final RenderQuery query;
  final String? version;

  @override
  State<RendererPreview> createState() => _RendererPreviewState();
}

class _RendererPreviewState extends State<RendererPreview> {
  List<RenderedRecord> _records = const [];
  int? _recordId;
  RenderContext _context = RenderContext.page;
  RenderedRecord? _drawn;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  @override
  void didUpdateWidget(RendererPreview old) {
    super.didUpdateWidget(old);
    if (old.version != widget.version) _draw();
  }

  Future<void> _loadRecords() async {
    try {
      final page = await widget.query.list(renderer: widget.renderer, size: 50);
      if (!mounted) return;
      setState(() {
        _records = page.items;
        _recordId = page.items.isEmpty ? null : page.items.first.recordId;
      });
      await _draw();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _draw() async {
    final id = _recordId;
    if (id == null) return;
    try {
      final r = await widget.query.render(renderer: widget.renderer, recordId: id, context: _context, trace: true);
      if (mounted) {
        setState(() {
          _drawn = r;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  bool _drawsHighlight(Object? node) {
    if (node is! FilledNode) return false;
    if (node.pieces?.contains(widget.highlight) ?? false) return true;
    if (node.spanPieces.any((s) => s?.contains(widget.highlight) ?? false)) return true;
    return node.children.any(_drawsHighlight);
  }

  @override
  Widget build(BuildContext context) {
    final drawn = _drawn;
    final tree = drawn?.value.drawableTree;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Text('Preview', style: TextStyle(fontWeight: FontWeight.w500)),
        const SizedBox(width: 12),
        if (_records.isNotEmpty)
          Flexible(
            child: testId(
              'treeEditor.preview.record',
              DropdownButton<int>(
                isExpanded: true,
                value: _recordId,
                items: [
                  for (final r in _records)
                    DropdownMenuItem(value: r.recordId, child: Text('${r.recordId}: ${r.value.plain}', overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) {
                  setState(() => _recordId = v);
                  _draw();
                },
              ),
            ),
          ),
        const SizedBox(width: 12),
        testId(
          'treeEditor.preview.context',
          DropdownButton<RenderContext>(
            value: _context,
            items: [for (final c in RenderContext.values) DropdownMenuItem(value: c, child: Text(c.name))],
            onChanged: (c) {
              setState(() => _context = c ?? RenderContext.page);
              _draw();
            },
          ),
        ),
      ]),
      const SizedBox(height: 8),
      if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
      if (_records.isEmpty && _error == null) const Text('No record of its entity type to show.'),
      if (drawn != null)
        testId(
          'treeEditor.preview',
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300)),
            child: RenderedView(drawn.value, context: _context, highlight: widget.highlight),
          ),
        ),
      if (drawn != null && widget.highlight != null && tree != null && !_drawsHighlight(tree))
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text("'${widget.highlight}' is not drawn for this record.",
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
        ),
    ]);
  }
}
