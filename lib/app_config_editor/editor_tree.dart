// The tree the configuration editor shows (renderables.md RN7.3, RN15.8;
// parley P122 A, P126 A; phase 1b-6): today's configuration tree, with the
// pieces of every renderer that has a tree below it, and every form that
// shown as Form › title › content slot › its Inputs, Tables and other
// pieces. The Inputs and Tables are the nodes AppConfigNode.fromJson reads
// from the form's tree (with their columns), so the detail panel edits them
// as before; every other
// piece is an [EditorNode] read from the tree JSON the server sends
// (`entityRenderers.tree`, `dataForms.tree`).

import '../core/models/app_config_node.dart';
import 'config_kinds.dart';

/// The renderer or form a piece belongs to.
class EditorOwner {
  const EditorOwner(
      {required this.id,
      required this.code,
      required this.form,
      this.readOnly = false,
      this.entityType});

  /// The renderer's or form's row id and code.
  final int id;
  final String code;

  /// True for a form, false for a renderer.
  final bool form;

  /// A tree that takes no steps. No tree sets it since the switch (phase
  /// 1b-8): a converted renderer was read-only until then (parley P123 A);
  /// it stays for a later lock.
  final bool readOnly;

  /// The entity type the pieces read.
  final String? entityType;
}

/// A node of a renderer's or form's tree in the editor: a piece, a slot, a
/// layout, hints or a rule ([piece] holds its JSON), or a slot that is not
/// stored yet ([emptySlot], shown so one can insert into it).
class EditorNode extends AppConfigNode {
  const EditorNode({
    required super.label,
    required super.children,
    required this.owner,
    super.id,
    super.typeCode,
    this.piece,
    this.emptySlot,
    this.slotOwnerId,
  }) : super(kind: AppConfigNodeKind.instance);

  /// The node's JSON from the tree (kind, id, code, its properties by name,
  /// `ids`); null for an empty slot.
  final Map<String, dynamic>? piece;

  /// The renderer or form it belongs to.
  final EditorOwner owner;

  /// An empty slot: the relation's name (`title`); its kind is [typeCode],
  /// its owner's row id [slotOwnerId].
  final String? emptySlot;
  final int? slotOwnerId;

  bool get isEmptySlot => emptySlot != null;

  /// A property's value as loaded (the default when none is stored).
  Object? value(String name) => piece?[name];

  /// True when the property [name] has a row of its own (not the default).
  bool stores(String name) => (piece?['ids'] as Map?)?.containsKey(name) ?? false;

  @override
  bool get isDeletable => !isEmptySlot;
}

/// Builds the editor's tree from today's tree [root]; [kinds] adds the
/// empty slots (null while the descriptors are loading).
AppConfigNode editorTree(AppConfigNode root, ConfigKinds? kinds) {
  return root.withChildren([
    for (final c in root.children)
      if (c.isCollection && c.label == 'entityRenderers')
        c.withChildren([for (final r in c.children) _renderer(r, kinds)])
      else if (c.isCollection && c.label == 'dataForms')
        c.withChildren([for (final f in c.children) _form(f, kinds)])
      else
        c,
  ]);
}

AppConfigNode _renderer(AppConfigNode r, ConfigKinds? kinds) {
  final tree = r.rendererTree;
  if (tree == null || r.id == null) return r;
  final owner = EditorOwner(
      id: r.id!,
      code: r.label,
      form: false,
      entityType: r.entityValue);
  return r.withChildren(_below(tree, owner, kinds, const {}));
}

AppConfigNode _form(AppConfigNode f, ConfigKinds? kinds) {
  final tree = f.formTree;
  // every form is shown as its tree (the flat form editor is gone since
  // 0.9.0, phase RFLAT); no tree, nothing below the form
  if (tree == null || f.id == null) return f.withChildren(const []);
  final content = tree['content'];
  // a flat form (a database before V0073: its content slot is not stored)
  // is shown read-only: nothing can be inserted into a slot without a row
  final flat = content is Map && content['id'] == null;
  final elements = <int, AppConfigNode>{
    for (final coll in f.children)
      if (coll.isCollection && coll.label == 'elements')
        for (final e in coll.children)
          if (e.id != null) e.id!: e,
  };
  final owner = EditorOwner(id: f.id!, code: f.label, form: true, readOnly: flat, entityType: f.entityValue);
  return f.withChildren(_below(tree, owner, kinds, elements));
}

/// One place of a tree node that holds pieces (formDesigner.md DS3.8;
/// phase D2b): a slot (a single relation whose one kind is a slot kind,
/// GroupContent, TableFooter …; [json] null while it is not stored) or the
/// node's own `children` list (a Box, a Tabs, a Wizard, a slot itself;
/// [children] true, [json] the node).
class SlotRef {
  const SlotRef({required this.name, required this.kind, this.json, this.children = false});

  /// The relation's name (`content`, `title`, `footer`; `children`).
  final String name;

  /// The slot's kind (`GroupContent`); for [children] the node's own kind.
  final String kind;
  final Map<String, dynamic>? json;
  final bool children;
}

/// The places of the tree node [json] that hold pieces, in the order of
/// its kind's relations: the one function the tree (its empty slots) and
/// the designer's model (its slots and drop places) read (phase D2b).
List<SlotRef> pieceSlots(ConfigKinds kinds, Map<String, dynamic> json) {
  final kindCode = json['kind'] as String?;
  final kind = kinds.kind(kindCode);
  if (kind == null) return const [];
  final out = <SlotRef>[];
  for (final r in kind.relations) {
    if (r.typeCode != null) continue; // legacy lists (columns, sort fields)
    if (r.multiple) {
      if (r.name == 'children') out.add(SlotRef(name: 'children', kind: kindCode!, json: json, children: true));
      continue;
    }
    final slotKind = r.allowedKinds.length == 1 ? r.allowedKinds.first : null;
    if (slotKind == null || !kinds.isSlotKind(slotKind)) continue;
    final v = json[r.name];
    out.add(SlotRef(name: r.name, kind: slotKind, json: v is Map ? Map<String, dynamic>.from(v) : null));
  }
  return out;
}

/// The nodes below the tree node [json]: its layout, rule and hints, its
/// slots (stored or empty) and its pieces, in that order.
List<AppConfigNode> _below(Map<String, dynamic> json, EditorOwner owner, ConfigKinds? kinds, Map<int, AppConfigNode> elements) {
  final out = <AppConfigNode>[];
  final kind = kinds?.kind(json['kind'] as String?);
  final single = <String>[];
  final lists = <String>[];
  if (kind != null) {
    for (final r in kind.relations) {
      if (r.typeCode != null) continue; // legacy lists (sort fields) stay out of the tree
      (r.multiple ? lists : single).add(r.name);
    }
  } else {
    for (final e in json.entries) {
      if (e.value is Map && (e.value as Map).containsKey('kind')) single.add(e.key);
      if (e.value is List && (e.value as List).isNotEmpty && (e.value as List).first is Map) lists.add(e.key);
    }
  }
  // layout, rule and hints first, then the slots
  single.sort((a, b) => _rank(a).compareTo(_rank(b)));
  for (final name in single) {
    final child = json[name];
    if (child is Map) {
      out.add(_node(Map<String, dynamic>.from(child), owner, kinds, elements));
    } else if (kinds != null && kind != null) {
      final slot = pieceSlots(kinds, json).where((s) => s.name == name && !s.children).firstOrNull;
      if (slot != null && json['id'] != null) {
        out.add(EditorNode(
          label: '${json['code']}_$name',
          typeCode: slot.kind,
          owner: owner,
          emptySlot: name,
          slotOwnerId: (json['id'] as num).toInt(),
          children: const [],
        ));
      }
    }
  }
  for (final name in lists) {
    final list = json[name];
    if (list is! List) continue;
    for (final c in list) {
      if (c is Map) out.add(_node(Map<String, dynamic>.from(c), owner, kinds, elements));
    }
  }
  return out;
}

int _rank(String relation) => switch (relation) {
      'layout' => 0,
      'visibilityRule' => 1,
      'validityRule' => 2,
      'editabilityRule' => 3,
      'hints' => 4,
      _ => 5,
    };

AppConfigNode _node(Map<String, dynamic> json, EditorOwner owner, ConfigKinds? kinds, Map<int, AppConfigNode> elements) {
  final id = (json['id'] as num?)?.toInt();
  final element = id == null ? null : elements[id];
  if (element != null) return element; // an Input or Table: today's node, today's panel
  return EditorNode(
    label: json['code'] as String? ?? json['kind'] as String? ?? '?',
    id: id,
    typeCode: json['kind'] as String?,
    owner: owner,
    piece: json,
    children: _below(json, owner, kinds, elements),
  );
}

/// The codes of the pieces in [node] and below (the renderer's or form's
/// codes for the uniqueness check, parley P92).
Set<String> pieceCodes(AppConfigNode node, ConfigKinds kinds) {
  final out = <String>{};
  void walk(AppConfigNode n) {
    for (final c in n.children) {
      if (c.isInstance && kinds.isPiece(c.typeCode)) out.add(c.label);
      walk(c);
    }
  }
  walk(node);
  return out;
}
