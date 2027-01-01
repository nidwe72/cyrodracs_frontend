// The tree editor of renderers and forms (renderables.md RN7.3, RN15.16;
// formDesigner.md DS5, DS6.2; mock-up mock-1b6; phase 1b-6): the steps on
// the tree (insert, move, delete, copy, rename; each saved at once as one
// step of the session's undo log), the tool row, the insert list, the
// property panel made from the kinds' descriptors (saved on Save) and the
// preview of the whole renderer with the selected piece outlined.

import 'designer/path_rule.dart';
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
    // a renderer without a tree too: it takes its first piece here (since
    // renderables.md phase 1b-9 there is no template to give it a text)
    if (n.isEntityRenderer && n.id != null) {
      return EditorOwner(
          id: n.id!,
          code: n.label,
          form: false,
          entityType: n.entityValue);
    }
    if (n.typeCode == 'DataForm' && n.id != null && n.children.any((c) => c is EditorNode)) {
      return EditorOwner(id: n.id!, code: n.label, form: true, entityType: n.entityValue);
    }
    return null;
  }

  bool get readOnly => owner?.readOnly ?? false;


  /// True for a piece (an Input or a Table of a tree form included).
  bool get isPiece => owner != null && kinds.isPiece(node.typeCode) && node.id != null;

  /// The node's kind holds pieces (a renderer, a slot, a box, an optional group).
  bool holds(AppConfigNode n) =>
      n.id != null && (n.isEntityRenderer || (kinds.kind(n.typeCode)?.childrenRelation != null && n.typeCode != 'DataForm'));

  List<AppConfigNode> piecesOf(AppConfigNode n) =>
      [for (final c in n.children) if (c.isInstance && kinds.isPiece(c.typeCode) && c.id != null) c];

  int get index => container == null ? -1 : piecesOf(container!).indexWhere((c) => identical(c, node));

  /// A move of the selected piece: up, down, into the piece above (→) or
  /// out of its box (←); null when it cannot go there. Into a piece means
  /// into its first slot that takes it (content before title; a Tabs or a
  /// Wizard: its first page's content; formDesigner.md DS4.2, D2-3, D2-11).
  ({int parentId, String? slot, int? position, String step})? move(String direction) {
    if (!isPiece || readOnly) return null;
    final c = container!;
    final i = index;
    final pieces = piecesOf(c);
    final code = node.label;
    switch (direction) {
      case 'up':
        return i > 0 ? (parentId: c.id!, slot: null, position: i - 1, step: 'move $code up') : null;
      case 'down':
        return i >= 0 && i < pieces.length - 1 ? (parentId: c.id!, slot: null, position: i + 1, step: 'move $code down') : null;
      case 'in':
        if (i <= 0) return null;
        final into = intoSlot(kinds, pieces[i - 1], node.typeCode);
        return into == null ? null : (parentId: into.parentId, slot: into.slot, position: null, step: 'move $code into ${pieces[i - 1].label}');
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
        return (parentId: outer.id!, slot: null, position: at + 1, step: 'move $code out of ${holder.label}');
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

/// The first place of [piece] (a node of the editor's tree) that takes a
/// piece of [kind]: content before title, the children of a Box; a Tabs or
/// a Wizard: its first page's content (formDesigner.md DS4.2, D2-3,
/// D2-11). The step names the owner and the slot (the server creates a
/// missing one); null: none takes it.
({int parentId, String? slot})? intoSlot(ConfigKinds kinds, AppConfigNode piece, String? kind) {
  final json = piece is EditorNode ? piece.piece : null;
  if (json == null || piece.id == null) return null;
  if (json['kind'] == 'Tabs' || json['kind'] == 'Wizard') {
    final pages = [for (final c in piece.children) if (c.typeCode == 'Tab' || c.typeCode == 'Step') c];
    return pages.isEmpty || kind == 'Tab' || kind == 'Step' ? null : intoSlot(kinds, pages.first, kind);
  }
  final slots = pieceSlots(kinds, json)..sort((a, b) => _slotOrder(a.name).compareTo(_slotOrder(b.name)));
  for (final s in slots) {
    final rel = kinds.kind(s.kind)?.childrenRelation;
    if (rel == null || (kind != null && !rel.allowedKinds.contains(kind))) continue;
    final holds = rel.holds;
    final formPiece = formOnlyKinds.contains(kind);
    final ok = switch (holds) {
      'fields' => kind != 'Tab' && kind != 'Step' && kind != 'Wizard',
      'tabs' => kind == 'Tab',
      'steps' => kind == 'Step',
      'actions' => kind == 'Action',
      _ => !formPiece,
    };
    if (ok) return (parentId: piece.id!, slot: s.children ? null : s.name);
  }
  return null;
}

int _slotOrder(String name) => switch (name) { 'content' => 0, 'children' => 1, _ => 2 };

/// The groups of kinds the insert list offers for a parent of [parentKind]
/// (mock-up mock-1b6 screen 2; forms: Input and Table first, then the
/// kinds a form does not draw yet, parley P128 A); [holder] is the node
/// that takes the new piece (its layout, hints and rule are offered while
/// it has none).
List<(String, List<String>)> insertKinds(ConfigKinds kinds, String parentKind, {required bool form, AppConfigNode? holder}) {
  final relation = kinds.kind(parentKind)?.childrenRelation;
  final allowed = relation?.allowedKinds ?? const <String>[];
  final out = <(String, List<String>)>[];
  if (form) {
    // what the place holds, from the kind descriptions (formDesigner.md DS3.8;
    // phase D2b: the hand-written Tab and Wizard rules went): a Tab only among
    // Tabs, a Step only in a Wizard, Actions only where actions are held, no
    // field where only display pieces are drawn, a Wizard only in the content
    bool fits(String k) => switch (relation?.holds) {
          'tabs' => k == 'Tab',
          'steps' => k == 'Step',
          'actions' => k == 'Action',
          'fields' => k != 'Tab' && k != 'Step' && (k != 'Wizard' || parentKind == 'FormContent'),
          _ => !formOnlyKinds.contains(k),
        };
    final ok = [for (final k in allowed) if (fits(k)) k];
    final fields = [for (final k in formFieldKinds) if (ok.contains(k)) k];
    if (fields.isNotEmpty) out.add(('Form fields', fields));
    final buttons = [for (final k in formButtonKinds) if (ok.contains(k)) k];
    if (buttons.isNotEmpty) out.add(('Buttons', buttons));
    final tabs = [for (final k in formTabKinds) if (ok.contains(k)) k];
    if (tabs.isNotEmpty) out.add(('Tabs', tabs));
    final wizard = [for (final k in formWizardKinds) if (ok.contains(k)) k];
    if (wizard.isNotEmpty) out.add(('Wizard', wizard));
    final rest = [for (final k in ok) if (!formOnlyKinds.contains(k)) k];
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

/// The mandatory properties of [kind] without a default (BUG-insert, decided
/// A, phase 3-7): a node of [kind] inserted without them does not load
/// (`MISSING_REQUIRED`), so the server refuses the insert; the insert
/// dialog and the designer's Pieces tab ask for them and send them with it.
List<PropertyInfo> requiredProperties(ConfigKinds? kinds, String kind) => [
      for (final p in kinds?.kind(kind)?.properties ?? const <PropertyInfo>[])
        if (p.mandatory && p.defaultValue == null && !p.multiValued) p,
    ];

/// The properties asked when a [kind] is added: the mandatory ones and those
/// "asked when added, may be skipped" (`askOnAdd`: a Table's row form, a
/// Tab's and a Step's label; formDesigner.md DS4.1, D2-confirm 4; phase D2b).
List<PropertyInfo> askedProperties(ConfigKinds? kinds, String kind) => [
      for (final p in kinds?.kind(kind)?.properties ?? const <PropertyInfo>[])
        if (!p.multiValued && ((p.mandatory && p.defaultValue == null) || p.askOnAdd)) p,
    ];

/// Why the [values] of the asked [properties] are not complete; null:
/// complete. A value asked when added may be [skipped] ("Skip for now").
String? requiredValuesProblem(List<PropertyInfo> properties, Map<String, String> values, {Set<String> skipped = const {}}) {
  for (final p in properties) {
    if (skipped.contains(p.name)) continue;
    final v = (values[p.name] ?? '').trim();
    if (v.isEmpty) return p.askOnAdd && !p.mandatory ? '${p.name}: fill it in or skip it for now' : '${p.name} is required';
    if ((p.javaType == 'java.lang.Integer' || p.javaType == 'int') && int.tryParse(v) == null) {
      return '${p.name} must be a whole number';
    }
  }
  return null;
}

/// The [values] of [properties] as the insert sends them (an enum or a value
/// set in the row's enum value, else in its code); skipped and empty ones
/// are not sent.
List<ChildValueInput> requiredValueInputs(List<PropertyInfo> properties, Map<String, String> values,
        {Set<String> skipped = const {}}) =>
    [
      for (final p in properties)
        if (!skipped.contains(p.name) && (values[p.name] ?? '').trim().isNotEmpty)
          p.enumValued
              ? ChildValueInput.enumValue(p.typeCode, values[p.name]?.trim())
              : ChildValueInput.text(p.typeCode, values[p.name]?.trim()),
    ];

/// The codes a property naming a form, list or renderer may take
/// (`configChoices`, formDesigner.md DS3.6, D2-19).
typedef ChoicesOf = Future<List<String>> Function(String refersTo);

/// The fields of asked [properties] (BUG-insert): a dropdown for an enum,
/// the icon set and (D2-19) the codes a property names, a checkbox for a
/// yes/no, else a text field; a value asked when added gets "Skip for
/// now" ([skipped]). Writes into [values] and calls [onChanged]; test ids
/// `<idPrefix>.<name>`, `requiredValues.skip.<name>`.
class RequiredValuesFields extends StatefulWidget {
  const RequiredValuesFields(
      {super.key,
      required this.properties,
      required this.values,
      required this.onChanged,
      required this.idPrefix,
      this.skipped,
      this.choices});

  final List<PropertyInfo> properties;
  final Map<String, String> values;
  final VoidCallback onChanged;
  final String idPrefix;
  final Set<String>? skipped;
  final ChoicesOf? choices;

  @override
  State<RequiredValuesFields> createState() => _RequiredValuesFieldsState();
}

class _RequiredValuesFieldsState extends State<RequiredValuesFields> {
  final Map<String, List<String>> _codes = {};

  @override
  void initState() {
    super.initState();
    for (final p in widget.properties) {
      final r = p.refersTo;
      final load = widget.choices;
      if (r == null || load == null) continue;
      load(r).then((codes) {
        if (mounted) setState(() => _codes[p.name] = codes);
      }).catchError((Object _) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final p in widget.properties) Padding(padding: const EdgeInsets.only(top: 8), child: _withSkip(p)),
    ]);
  }

  Widget _withSkip(PropertyInfo p) {
    final skipped = widget.skipped;
    if (!p.askOnAdd || p.mandatory || skipped == null) return _field(p);
    final off = skipped.contains(p.name);
    return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      Expanded(child: IgnorePointer(ignoring: off, child: Opacity(opacity: off ? 0.4 : 1, child: _field(p)))),
      testId(
        'requiredValues.skip.${p.name}',
        TextButton(
          onPressed: () {
            setState(() => off ? skipped.remove(p.name) : skipped.add(p.name));
            widget.onChanged();
          },
          child: Text(off ? 'Fill in' : 'Skip for now'),
        ),
      ),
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
    final label = p.mandatory ? '${p.name} *' : p.name;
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
    final choices = p.enumValues ?? (p.valueSet == 'icon' ? rendererIcons.keys.toList() : _codes[p.name]);
    if (choices != null) {
      final v = widget.values[p.name];
      return testId(
          id,
          DropdownButtonFormField<String>(
            initialValue: choices.contains(v) ? v : null,
            isExpanded: true,
            decoration: InputDecoration(labelText: p.refersTo == 'provider' ? '$label (a list)' : label, isDense: true),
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

/// Asks for the values of a new [kind] (BUG-insert; the designer's Pieces
/// tab; D2b: those asked when added with "Skip for now", the codes a
/// property names as a choice): the values to send with the insert, null
/// when cancelled. Without such properties it returns an empty list at once.
Future<List<ChildValueInput>?> showRequiredValuesDialog(BuildContext context,
    {required String kind, required List<PropertyInfo> properties, ChoicesOf? choices}) async {
  if (properties.isEmpty) return const [];
  final values = <String, String>{};
  final skipped = <String>{};
  return showDialog<List<ChildValueInput>>(
    context: context,
    builder: (context) => StatefulBuilder(builder: (context, setState) {
      final problem = requiredValuesProblem(properties, values, skipped: skipped);
      return AlertDialog(
        title: Text('New ${kindLabel(kind)}'),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('A ${kindLabel(kind)} asks for these values:', style: const TextStyle(fontSize: 13)),
              RequiredValuesFields(
                  properties: properties,
                  values: values,
                  skipped: skipped,
                  choices: choices,
                  idPrefix: 'requiredValues.value',
                  onChanged: () => setState(() {})),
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
              onPressed: problem == null
                  ? () => Navigator.pop(context, requiredValueInputs(properties, values, skipped: skipped))
                  : null,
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
    {required List<(String, List<String>)> groups,
    required Set<String> taken,
    required String where,
    ConfigKinds? kinds,
    ChoicesOf? choices}) {
  return showDialog<(String, String, List<ChildValueInput>)>(
    context: context,
    builder: (_) => _InsertDialog(groups: groups, taken: taken, where: where, kinds: kinds, choices: choices),
  );
}

class _InsertDialog extends StatefulWidget {
  const _InsertDialog({required this.groups, required this.taken, required this.where, this.kinds, this.choices});

  final List<(String, List<String>)> groups;
  final Set<String> taken;
  final String where;
  final ConfigKinds? kinds;
  final ChoicesOf? choices;

  @override
  State<_InsertDialog> createState() => _InsertDialogState();
}

class _InsertDialogState extends State<_InsertDialog> {
  String? _kind;
  final _code = TextEditingController();
  /// The required values of the chosen kind, by property name.
  final Map<String, String> _values = {};

  List<PropertyInfo> get _required => _kind == null ? const [] : askedProperties(widget.kinds, _kind!);

  /// The values skipped for now (asked when added, D2b).
  final Set<String> _skipped = {};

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
    final missing = required.isEmpty ? null : requiredValuesProblem(required, _values, skipped: _skipped);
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
                        if (old != k) {
                          _values.clear();
                          _skipped.clear();
                        }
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
              skipped: _skipped,
              choices: widget.choices,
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
                ? () => Navigator.pop(context, (_kind!, _code.text.trim(), requiredValueInputs(required, _values, skipped: _skipped)))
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
/// moves ↑ ↓ → ← (also Alt+arrow), delete, duplicate, rename, undo and redo with
/// the names of their steps, and the save state of the last step.
class TreeToolRow extends StatelessWidget {
  const TreeToolRow({
    super.key,
    required this.onInsert,
    required this.canMove,
    required this.onMove,
    required this.onDelete,
    required this.onDuplicate,
    this.duplicateGreyed,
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
  /// Duplicate (Ctrl+D; FD75 A: the tree's Copy… became Duplicate, no dialog).
  final VoidCallback? onDuplicate;

  /// Why Duplicate is greyed (a Wizard, D2-24); null: not greyed for a reason.
  final String? duplicateGreyed;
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
          _button('duplicate', Icons.copy, duplicateGreyed == null ? 'Duplicate (Ctrl+D)' : 'Duplicate: $duplicateGreyed',
              onDuplicate),
          _button('rename', Icons.drive_file_rename_outline, 'Rename (F2)', onRename),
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
    this.choices,
    this.askRule,
    this.afterRuleSaved,
    this.extra,
    this.choiceList,
    this.askLimit,
  });

  final EditorNode node;

  /// The choices of a property with their grey lines (`configChoiceList`:
  /// a FormRef's `form`, a Wizard's `afterFinish`; formDesigner.md DS4.10,
  /// DS4.21; phase D4b); null: the plain codes of [choices].
  final Future<List<ConfigChoice>> Function(String kind, String property)? choiceList;

  /// Asked before inline forms' new limits are saved when they lower
  /// `max` or raise `min` (DS4.21, FD60 A); false: not saved. Null: no question.
  final Future<bool> Function({required int formRefId, int? min, int? max})? askLimit;

  /// Called after a container's rule was saved (the tidy-up, DS4.19; D3b).
  final void Function(int containerId)? afterRuleSaved;

  /// More of the panel below Save (the designer's layout and hints, D3b).
  final Widget? extra;

  /// The codes a property names (D2-19, refersTo): a dropdown instead of a
  /// text; null: a text.
  final ChoicesOf? choices;

  /// Asked before a container's new or changed visibility rule is saved
  /// (formDesigner.md DS4.19, D2-27); false: not saved. Null: no question.
  final Future<bool> Function({required int containerId, String? expressionRef, String? path, required bool not})? askRule;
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

/// The properties whose choices come with grey lines from
/// `configChoiceList` in the piece panel (D4b).
const choiceListProperties = {'FormRef.form', 'Wizard.afterFinish'};

/// The kinds of a form whose visibility rule hides the fields inside them
/// (formDesigner.md DS4.19): their panel has a Rules section (D2b).
const ruleContainerKinds = {'Box', 'Group', 'Alert', 'Tabs', 'Tab', 'Wizard', 'Step'};

class _PiecePanelState extends State<PiecePanel> {
  final _text = <String, TextEditingController>{};
  final _values = <String, String?>{};
  final _choices = <String, Future<List<String>>>{};

  /// The properties with choices and grey lines (D4b), by property name.
  final _choiceLists = <String, Future<List<ConfigChoice>>>{};
  String? _error;
  bool _saving = false;

  // the Rules section of a container (D2b): the rule's expression, path and "not"
  final _rulePath = TextEditingController();
  String? _ruleExpression;
  bool _ruleNot = false;

  KindInfo? get _kind => widget.kinds.kind(widget.node.typeCode);

  /// A container of a form with a visibility rule of its own.
  bool get _hasRules =>
      widget.node.owner.form &&
      ruleContainerKinds.contains(widget.node.typeCode) &&
      (_kind?.relations.any((r) => r.name == 'visibilityRule') ?? false);

  Map? get _rule => widget.node.value('visibilityRule') as Map?;

  bool get _ruleChanged =>
      _hasRules &&
      ((_ruleExpression ?? '') != (_rule?['expressionRef'] as String? ?? '') ||
          _rulePath.text.trim() != (_rule?['path'] as String? ?? '') ||
          _ruleNot != (_rule?['negate'] == true));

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
      if (choiceListProperties.contains('${widget.node.typeCode}.${p.name}') && widget.choiceList != null) {
        _choiceLists[p.name] = widget.choiceList!(widget.node.typeCode!, p.name).catchError((Object _) => const <ConfigChoice>[]);
      } else if (p.refersTo != null && widget.choices != null) {
        _choices[p.name] = widget.choices!(p.refersTo!);
      }
    }
    // inline forms' link: the links the chosen form's choice names (DS4.21)
    if (widget.node.typeCode == 'FormRef' && _choiceLists.containsKey('form')) _choiceLists['link'] = _choiceLists['form']!;
    if (_hasRules) {
      _ruleExpression = _rule?['expressionRef'] as String?;
      _rulePath.text = _rule?['path'] as String? ?? '';
      _ruleNot = _rule?['negate'] == true;
      _choices['visibilityRule'] = widget.choices?.call('expression') ?? Future.value(const []);
    }
    widget.pending?.attach(this, piece: widget.node.label, count: () => _changeCount, save: _save);
  }

  @override
  void dispose() {
    widget.pending?.detach(this);
    for (final c in _text.values) {
      c.dispose();
    }
    _rulePath.dispose();
    super.dispose();
  }

  String? _current(PropertyInfo p) => _text.containsKey(p.name) ? _text[p.name]!.text : _values[p.name];

  int get _changeCount =>
      (_kind?.properties ?? const []).where((p) => (_current(p) ?? '') != (_loaded(p) ?? '')).length + (_ruleChanged ? 1 : 0);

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
    if (_ruleChanged) {
      // the rule row is made with its first value and deleted with its last (ChildValue)
      final expr = _ruleExpression;
      final path = _rulePath.text.trim();
      final any = (expr ?? '').isNotEmpty || path.isNotEmpty;
      out.add(ChildValueInput.text('VisibilityRule/VisibilityExpressionRef', (expr ?? '').isEmpty ? null : expr));
      out.add(ChildValueInput.text('VisibilityRule/VisibilityRulePath', path.isEmpty ? null : path));
      out.add(ChildValueInput.text('VisibilityRule/VisibilityRuleNegate', any && _ruleNot ? 'true' : null));
    }
    return out;
  }

  /// Saves the changed properties as one step (FD34 B); true when saved.
  /// A container's new or changed visibility rule asks the visibility
  /// question first (DS4.19): Cancel saves nothing, also when Save came
  /// from the Save / Discard / Stay question (the admin then stays).
  Future<bool> _save() async {
    final id = widget.node.id;
    if (id == null) return false;
    final path = _rulePath.text.trim();
    if (_ruleChanged &&
        widget.askRule != null &&
        ((_ruleExpression ?? '').isNotEmpty || path.isNotEmpty) &&
        !await widget.askRule!(
            containerId: id, expressionRef: _ruleExpression, path: path.isEmpty ? null : path, not: _ruleNot)) {
      return false;
    }
    // inline forms' new limits that stored records may break (DS4.21, FD60 A)
    if (widget.node.typeCode == 'FormRef' && widget.askLimit != null) {
      int? number(String name) => int.tryParse((_text[name]?.text ?? '').trim());
      String? stored(String name) {
        final p = _prop(name);
        return p == null ? null : _loaded(p);
      }
      final oldMin = int.tryParse(stored('min') ?? '') ?? 0;
      final oldMax = int.tryParse(stored('max') ?? '');
      final min = number('min') ?? 0;
      final max = number('max');
      final lowersMax = max != null && (oldMax == null || max < oldMax);
      final raisesMin = min > oldMin;
      if ((lowersMax || raisesMin) &&
          !await widget.askLimit!(formRefId: id, min: raisesMin ? min : null, max: lowersMax ? max : null)) {
        return false;
      }
    }
    if (!mounted) return false;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      widget.service.nextStep = 'change ${widget.node.label}';
      final ruleSaved = _ruleChanged && ((_ruleExpression ?? '').isNotEmpty || path.isNotEmpty);
      final tree = await widget.service.setChildValues(id, values: _changes());
      if (tree != null) widget.onTreeChanged(tree);
      if (tree != null && ruleSaved) widget.afterRuleSaved?.call(id);
      return tree != null;
    } catch (e) {
      if (mounted) setState(() => _error = e is ConfigChangeException ? e.message : '$e');
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  PropertyInfo? _prop(String name) => _kind?.properties.where((p) => p.name == name).firstOrNull;

  /// A property with choices and their grey lines (D4b): a FormRef's form
  /// (not offered ones greyed with the reason), its link (the links of the
  /// chosen form), a Wizard's after Finish (with "none: back to the list").
  Widget _choiceField(PropertyInfo p, bool readOnly, String label, String id) => FutureBuilder<List<ConfigChoice>>(
        future: _choiceLists[p.name],
        builder: (context, snap) {
          final all = snap.data ?? const <ConfigChoice>[];
          final now = _text[p.name]!.text;
          final link = widget.node.typeCode == 'FormRef' && p.name == 'link';
          final List<(String code, String? grey, bool offered)> entries;
          if (link) {
            final form = _text['form']?.text ?? '';
            final links = all.where((c) => c.code == form).firstOrNull?.links ?? const <String>[];
            entries = [for (final l in {...links, if (now.isNotEmpty) now}) (l, null, true)];
          } else {
            entries = [
              if (p.name == 'afterFinish') ('', 'none: back to the list', true),
              for (final c in all) (c.code, c.grey, c.offered),
              if (now.isNotEmpty && !all.any((c) => c.code == now)) (now, null, true),
            ];
          }
          final codes = {for (final e in entries) e.$1};
          return testId(
              id,
              DropdownButtonFormField<String>(
                key: ValueKey('$id.${snap.hasData}.${link ? _text['form']?.text : ''}'),
                initialValue: codes.contains(now) ? now : null,
                isExpanded: true,
                decoration: InputDecoration(labelText: label, isDense: true),
                selectedItemBuilder: (_) => [
                  for (final e in entries) Text(e.$1.isEmpty ? (e.$2 ?? '(none)') : e.$1, overflow: TextOverflow.ellipsis),
                ],
                items: [
                  for (final e in entries)
                    DropdownMenuItem(
                      value: e.$1,
                      enabled: e.$3,
                      child: testId(
                        '$id.${e.$1.isEmpty ? 'none' : e.$1}',
                        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                          Text(e.$1.isEmpty ? (e.$2 ?? '(none)') : e.$1,
                              style: e.$3 ? null : TextStyle(color: Colors.grey.shade500)),
                          if (e.$1.isNotEmpty && e.$2 != null)
                            Text(e.$2!, style: TextStyle(fontSize: 11, color: Colors.grey.shade600), overflow: TextOverflow.ellipsis),
                        ]),
                      ),
                    ),
                ],
                onChanged: readOnly
                    ? null
                    : (c) => setState(() {
                          _text[p.name]!.text = c ?? '';
                          // a new form: its only link at once, else the admin picks
                          if (widget.node.typeCode == 'FormRef' && p.name == 'form') {
                            final links = all.where((x) => x.code == c).firstOrNull?.links ?? const <String>[];
                            final l = _text['link'];
                            if (l != null && !links.contains(l.text)) l.text = links.length == 1 ? links.single : '';
                          }
                        }),
              ));
        },
      );

  Widget _field(PropertyInfo p, bool readOnly) {
    final label = p.name + (p.required ? ' *' : '');
    final id = 'pieceEditor.prop.${p.name}';
    if (_choiceLists.containsKey(p.name) && _text.containsKey(p.name)) return _choiceField(p, readOnly, label, id);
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
    final codes = _choices[p.name];
    if (codes != null && !p.multiValued) {
      // the codes the property names (D2-19): a dropdown; "list" for a provider
      return FutureBuilder<List<String>>(
        future: codes,
        builder: (context, snap) {
          final now = _text[p.name]!.text;
          final items = {'', ...?snap.data, if (now.isNotEmpty) now}.toList();
          final what = p.refersTo == 'provider' ? '$label (a list)' : label;
          return testId(
              id,
              DropdownButtonFormField<String>(
                key: ValueKey('$id.${snap.hasData}'),
                initialValue: now,
                isExpanded: true,
                decoration: InputDecoration(labelText: what, isDense: true),
                items: [for (final c in items) DropdownMenuItem(value: c, child: Text(c.isEmpty ? '(none)' : c))],
                onChanged: readOnly ? null : (c) => setState(() => _text[p.name]!.text = c ?? ''),
              ));
        },
      );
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

  /// The Rules section of a container (formDesigner.md DS4.19; D2b): its
  /// visibility rule hides every field inside; an expression or a path,
  /// "not" turns it round.
  /// A Tabs' or Wizard's rule hides the whole bar or wizard (FD86 A).
  List<Widget> _rules(bool readOnly) => [
        const SizedBox(height: 8),
        testId('pieceEditor.rules', Text('Rules', style: Theme.of(context).textTheme.titleSmall)),
        Text('Visible only when the rule holds; the fields inside are hidden with it.',
            style: TextStyle(fontSize: 11, color: Colors.grey.shade700)),
        const SizedBox(height: 4),
        FutureBuilder<List<String>>(
          future: _choices['visibilityRule'],
          builder: (context, snap) {
            final items = {'', ...?snap.data, if (_ruleExpression != null) _ruleExpression!}.toList();
            return testId(
                'pieceEditor.rule.expression',
                DropdownButtonFormField<String>(
                  key: ValueKey('rule.${snap.hasData}'),
                  initialValue: _ruleExpression ?? '',
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Visibility expression', isDense: true),
                  items: [
                    for (final c in items) DropdownMenuItem(value: c, child: Text(c.isEmpty ? '(none — always visible)' : c)),
                  ],
                  onChanged: readOnly ? null : (c) => setState(() => _ruleExpression = (c ?? '').isEmpty ? null : c),
                ));
          },
        ),
        const SizedBox(height: 8),
        // or a path rule: "visible when [field ▾] is set / is not set" (FD81, D3b)
        PathRuleField(
          id: 'pieceEditor.rule',
          service: widget.service,
          formCode: widget.node.owner.code,
          path: _rulePath.text.trim().isEmpty ? null : _rulePath.text.trim(),
          notSet: _ruleNot,
          readOnly: readOnly,
          onChanged: (p, not) => setState(() {
            _rulePath.text = p ?? '';
            _ruleNot = p != null && not;
          }),
        ),
        // an expression rule keeps its "not" (no path: the path's own is "is not set")
        if (_rulePath.text.trim().isEmpty && (_ruleExpression ?? '').isNotEmpty)
          testId(
              'pieceEditor.rule.not',
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('not (visible when the expression does not hold)'),
                value: _ruleNot,
                onChanged: readOnly ? null : (b) => setState(() => _ruleNot = b ?? false),
              )),
        const SizedBox(height: 8),
      ];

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
      if (node.isEmptySlot)
        const Padding(
          padding: EdgeInsets.only(top: 12),
          child: Text('Empty slot: select it and insert a piece (the slot is stored with it).'),
        ),
      const SizedBox(height: 8),
      if (!node.isEmptySlot && props.isEmpty) const Text('No properties.'),
      for (final p in props) Padding(padding: const EdgeInsets.only(bottom: 8), child: _field(p, readOnly)),
      if (_hasRules) ..._rules(readOnly),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: testId('pieceEditor.error', Text(_error!, style: const TextStyle(color: Colors.red))),
        ),
      if (!node.isEmptySlot && (props.isNotEmpty || _hasRules))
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
      // the designer's layout, hints and title below Save: they save on their own
      if (widget.extra != null) widget.extra!,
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
