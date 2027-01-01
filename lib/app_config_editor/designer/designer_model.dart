// What the designer's canvas draws (formDesigner.md DS3.3, DS3.4, DS3.8,
// DS3.9; phases D1b, D2b): a form (an owner node; list cells may follow,
// FD6 A) read from its tree (`dataForms.tree`, version 1) and the kind
// descriptions (`configKinds`): every slot of every piece with what it
// holds (fields, actions, display, tabs, steps; D2a's attribute), the
// children of a Box, a Tabs and a Wizard as places of the piece itself,
// the pages of Tabs and Wizards, the ghost buttons of the form and its
// Tables (from their flags, the off ones too), the badges, the red boxes of
// broken pieces and the ⚠ of checker warnings by node id. Read from the
// same JSON the tree editor reads, with the tree's own slot function
// ([pieceSlots]), so the canvas and the tree always show the same places.
//
// The model is a pure function of the form's tree, the kinds and the
// checker's issues; the rule "what fits where" ([placeVerdict]) is the
// server's (`Places`, `checkPlacement`, `refuseUndrawn`) read from the
// same descriptions: one rule table (RN15.3).

import '../../core/models/app_config_node.dart';
import '../app_config_service.dart';
import '../config_kinds.dart';
import '../editor_tree.dart' show pieceSlots;

/// The kind of an Input in the server's tree.
const inputKind = 'DataFormElement';

/// The kind of a Table in the server's tree.
const tableKind = 'Table';

/// The kind of inline forms (phase 3-10).
const formRefKind = 'FormRef';

/// The editors an Input never gets in the designer (no display editors
/// for Inputs, formDesigner.md DS4.5; 3-6 makes them display pieces).
const displayEditors = {'ALERT', 'BADGE', 'CHIP', 'CARD', 'STATUS_DOT'};

/// The form pieces (the server's `FORM_PIECE_TYPES`): drawn only where every
/// place up to the form's content draws fields (BUG-place, DS3.8).
const formPieceKinds = {'DataFormElement', 'Table', 'Action', 'Tabs', 'Tab', 'FormRef', 'Wizard', 'Step'};

/// What a place holds (formDesigner.md DS3.8; the descriptors' `holds`).
enum PlaceHolds {
  fields,
  actions,
  display,
  tabs,
  steps,
  none;

  static PlaceHolds of(String? word) => switch (word) {
        'fields' => fields,
        'actions' => actions,
        'display' => display,
        'tabs' => tabs,
        'steps' => steps,
        _ => none,
      };
}

/// One column of a Table (a header box).
class DesignerColumn {
  const DesignerColumn({required this.id, required this.code, this.key, this.header});

  final int? id;
  final String code;
  final String? key;
  final String? header;

  /// The header text, else the key, else the code.
  String get title => header ?? key ?? code;
}

/// A button the server draws without a row (DS3.8, DS3.9): the form's Save
/// and Delete from its flags, a Table's Add, Edit and Delete from its flags
/// (the off ones derived here: the server sends only the "on" ones), a
/// wizard's Cancel, Back, Next, Finish and summary. Faint, never dragged;
/// a click selects its [ownerId].
class DesignerGhost {
  const DesignerGhost({required this.ownerCode, required this.ownerId, required this.action, required this.on, this.reason});

  final String ownerCode;
  final int? ownerId;

  /// `save`, `delete`, `add`, `edit`, `cancel`, `back`, `next`, `finish`, `summary`.
  final String action;
  final bool on;

  /// Why it is off ("table not editable").
  final String? reason;

  /// "Delete · off", "Add · on", "Finish".
  String get text {
    final name = action[0].toUpperCase() + action.substring(1);
    if (const {'cancel', 'back', 'next', 'finish', 'summary'}.contains(action)) return name;
    return '$name · ${on ? 'on' : 'off'}${!on && reason != null ? ': $reason' : ''}';
  }

  String get testId => 'designer.ghost.$ownerCode.$action';
}

/// One place list of an owner (DS3.8): a slot of a piece or of the form
/// (a Group's content, a Table's footer, the form's title), or the
/// children of a Box, a Tabs or a Wizard ([children], places of the piece
/// itself). Its drop places are kept by index (D2-8).
class DesignerSlot {
  DesignerSlot({
    required this.name,
    required this.kind,
    required this.ownerId,
    required this.ownerCode,
    required this.ownerKind,
    required this.code,
    required this.holds,
    this.id,
    this.actionTypes = const [],
    this.allowed = const [],
    this.layout,
    this.layoutJson = const {},
    this.children = false,
    this.formContent = false,
  });

  /// The relation (`content`, `title`, `footer`; `children`).
  final String name;

  /// The slot's kind (`GroupContent`; for [children] the owner's kind).
  final String kind;

  /// The slot's row; null: not stored yet (the first drop creates it). For
  /// [children] the owner's row.
  final int? id;

  /// The owner's row (a step names it with the slot's name).
  final int? ownerId;
  final String ownerCode;
  final String ownerKind;

  /// The slot's code as stored, else `<owner>_<slot>`; for [children] the
  /// owner's code (the test ids of its places, D2-2).
  final String code;
  final PlaceHolds holds;
  final List<String> actionTypes;

  /// The kinds the descriptors allow here.
  final List<String> allowed;

  /// The layout kind (`FormLayout` when none is stored; a Box's children
  /// `HBoxLayout`, as the form view draws it).
  final String? layout;

  /// The layout row as the tree sends it (`columns`, `columnsWhenCompact`,
  /// `columnWeights`, `keepInOneLine`, its `id`); empty: the default.
  final Map<String, dynamic> layoutJson;

  /// The layout row's id; null: the default, not stored.
  int? get layoutId => (layoutJson['id'] as num?)?.toInt();

  /// A GridLayout's columns (2 by default), and on a compact container.
  int get columns => ((layoutJson['columns'] as num?)?.toInt() ?? 2).clamp(1, 99);
  int get columnsWhenCompact => ((layoutJson['columnsWhenCompact'] as num?)?.toInt() ?? 1).clamp(1, columns);

  /// A GridLayout's weights (`[2, 1]`); empty: equal.
  List<int> get columnWeights => [for (final w in (layoutJson['columnWeights'] as List?) ?? const []) if (w is num) w.toInt()];

  /// An HBoxLayout that stays side by side on a compact container.
  bool get keepInOneLine => layoutJson['keepInOneLine'] == true;
  final bool children;

  /// The form's own content slot (its places keep the D1 ids `designer.gap.N`).
  final bool formContent;

  /// The pieces in it, in order; set by the reader.
  List<DesignerBox> pieces = const [];

  /// The buttons drawn without rows in it (a Table's actions, the form's).
  List<DesignerGhost> ghosts = const [];

  /// The piece that owns it (null: the form).
  DesignerBox? owner;

  /// The slot its owner stands in (null: the form's own slot).
  DesignerSlot? get up => owner?.slot;

  /// Where a step puts something into this place: the owner's row and the
  /// slot's name (null for [children]; the server creates a missing slot).
  int? get parentId => ownerId;
  String? get slotName => children ? null : name;

  /// The test id prefix of its places: `designer.gap` for the form's
  /// content, else `designer.gap.<code>`.
  String get gapId => formContent ? 'designer.gap' : 'designer.gap.$code';

  /// The tag on its frame: "name · content (FormLayout)", "name_row (HBoxLayout)".
  String get tag {
    final l = layout == null ? '' : ' ($layout)';
    return children ? '$ownerCode$l' : '$ownerCode · $name$l';
  }

  /// The place's name for a refusal or a hover: "Group name · content".
  String get place => children ? '${kindLabel(ownerKind)} $ownerCode' : '${kindLabel(ownerKind)} $ownerCode · $name';

  /// A Wizard stands here: the form's content draws no place beside it (D2-11).
  bool get holdsWizard => pieces.any((p) => p.kind == 'Wizard');
}

/// One box of the canvas: a piece (or a ghost without a row).
class DesignerBox {
  DesignerBox({
    required this.kind,
    required this.code,
    this.id,
    this.label,
    this.binding,
    this.editor,
    this.mandatory = false,
    this.editable = true,
    this.visibilityRule,
    this.validityRule,
    this.editabilityRule,
    this.reloadOnChangeOf = const [],
    this.columns = const [],
    this.slots = const [],
    this.problems = const [],
    this.warnings = const [],
    this.provider,
    this.rowForm,
    this.parentReference,
    this.actionType,
    this.allowAdd = true,
    this.allowEdit = true,
    this.allowDelete = true,
    this.noList,
    this.embedded = const [],
    this.json = const {},
  });

  /// Inline forms (formDesigner.md DS4.21; phase D4b): the embedded form's
  /// pieces as they are drawn faintly inside the box, in tree order; the
  /// link's Input is marked ([EmbeddedPiece.setByServer]) and left out of
  /// the inline forms; Tables, inline forms and buttons are left out.
  final List<EmbeddedPiece> embedded;

  /// A select without a usable list (formDesigner.md DS4.9, FD87 D; phase
  /// D4b): "no list", "no renderer", "list venuesOfOrganiser does not
  /// exist"; null: it has both (or it is no select).
  final String? noList;

  /// The kind (`DataFormElement`, `Table`, `Group` …).
  final String kind;
  final String code;

  /// The row id; null: a ghost the server draws without a row.
  final int? id;

  /// An Input's label (FD31 B), a Tab's or Step's label, a piece's hint
  /// label; null: none stored.
  final String? label;
  final String? binding;
  final String? editor;
  final bool mandatory;
  final bool editable;
  final String? visibilityRule;
  final String? validityRule;
  final String? editabilityRule;
  final List<String> reloadOnChangeOf;

  /// A Table's columns.
  final List<DesignerColumn> columns;

  /// Its slots and children, in the order of its kind's relations.
  final List<DesignerSlot> slots;

  /// Why the piece cannot work (a red box, DS3.4); empty: it works.
  final List<String> problems;

  /// The checker's warnings on this piece (⚠, FD10 A).
  final List<String> warnings;

  /// A select's or a Table's list (provider); a Table's or FormRef's row
  /// form and its link.
  final String? provider;
  final String? rowForm;
  final String? parentReference;

  /// An Action's type (`SAVE`, `DELETE`; phase 3-7); null for other kinds.
  final String? actionType;

  /// A Table's flags (3-8): Add, Edit, Delete when editable.
  final bool allowAdd;
  final bool allowEdit;
  final bool allowDelete;

  /// The piece's JSON from the tree.
  final Map<String, dynamic> json;

  /// The slot it stands in; set by the reader.
  DesignerSlot? slot;

  bool get isAction => kind == 'Action';
  bool get isInput => kind == inputKind;
  bool get isTable => kind == tableKind;
  bool get isFormRef => kind == formRefKind;
  bool get isGhost => id == null;

  /// A page of a Tabs or a Wizard (drawn stacked in D2, FD39 B: one page at
  /// a time is D3).
  bool get isPage => kind == 'Tab' || kind == 'Step';

  /// A form piece (BUG-place's chain applies to it).
  bool get isFormPiece => formPieceKinds.contains(kind);

  bool get broken => problems.isNotEmpty;

  /// The layout hints (`stretch`, `columnSpan`) as the tree sends them.
  Map<String, dynamic> get hints => json['hints'] is Map ? (json['hints'] as Map).cast<String, dynamic>() : const {};

  /// Its share in an HBoxLayout; 0: none stored (an equal share, drawn as 1).
  int get stretch => (hints['stretch'] as num?)?.toInt() ?? 0;

  /// Its column span in a GridLayout (1 by default).
  int get columnSpan => ((hints['columnSpan'] as num?)?.toInt() ?? 1).clamp(1, 99);

  /// Every piece inside, in tree order (not itself).
  Iterable<DesignerBox> get inside sync* {
    for (final s in slots) {
      for (final p in s.pieces) {
        yield p;
        yield* p.inside;
      }
    }
  }

  /// A form piece inside it (moving it then follows BUG-place's chain).
  bool get holdsFormPieces => inside.any((b) => b.isFormPiece);

  /// Inline forms' limits (`min`, `max`; D4b).
  int get minCount => (json['min'] as num?)?.toInt() ?? 0;
  int? get maxCount => (json['max'] as num?)?.toInt();

  /// "at least 1 · at most 3", "at most 3", "" (no limits).
  String get limits => [
        if (minCount > 0) 'at least $minCount',
        if (maxCount != null) 'at most $maxCount',
      ].join(' · ');

  /// The box's title: `Input founded · YEAR_PICKER`, `Table addresses`,
  /// `Tab tabDetails · "Details"`, `Inline forms · phones · phoneNumberForm
  /// · link contact · at most 3` (DS4.21).
  String get title {
    if (isInput) return 'Input $code${editor == null ? '' : ' · $editor'}';
    if (isAction) return 'Action $code${actionType == null ? '' : ' · $actionType'}';
    if (isFormRef) {
      return [
        'Inline forms',
        code,
        if (rowForm != null) rowForm!,
        if (parentReference != null) 'link $parentReference',
        if (limits.isNotEmpty) limits,
      ].join(' · ');
    }
    if (isPage) return '$kind $code · ${label == null || label!.isEmpty ? 'no label' : '"$label"'}';
    return '$kind $code';
  }

  /// The second line: the label and the binding, or the row form and link.
  String get subtitle {
    final parts = <String>[
      if (label != null && label!.isNotEmpty && !isPage) '"$label"',
      if (isInput && binding != null) 'binding $binding',
      if (!isInput && !isTable && !isFormRef && binding != null) 'path $binding',
      if (isTable && rowForm != null) 'rows $rowForm',
      if (isTable && parentReference != null) 'link $parentReference',
      if (isTable && provider != null) 'list $provider',
    ];
    return parts.join(' · ');
  }

  /// The badges (DS3.3): 👁 a visibility rule with the reload list, ↻ a
  /// reload without a rule, 🔒 not editable, ⚠ checker warnings.
  List<String> get badges => [
        if (visibilityRule != null)
          '👁 $visibilityRule${reloadOnChangeOf.isEmpty ? '' : ' ← ${reloadOnChangeOf.join(', ')}'}',
        if (visibilityRule == null && reloadOnChangeOf.isNotEmpty) '↻ ${reloadOnChangeOf.join(', ')}',
        if (validityRule != null) '✓ $validityRule',
        if ((isInput || isTable || isFormRef) && (!editable || editabilityRule != null))
          '🔒${editabilityRule == null ? '' : ' $editabilityRule'}',
        if (warnings.isNotEmpty) '⚠ ${warnings.length}',
      ];
}

/// One piece of an embedded form drawn faintly inside an inline forms'
/// box (DS4.21): its code and box title; [setByServer] for the link's
/// Input ("contact: set by the server").
class EmbeddedPiece {
  const EmbeddedPiece({required this.code, required this.title, this.setByServer = false, this.locked = false});

  final String code;
  final String title;
  final bool setByServer;
  final bool locked;
}

/// The kinds an embedded form never draws in inline forms (DS4.21): its
/// own Tables, inline forms and buttons.
const embeddedLeftOut = {'Table', 'FormRef', 'Action'};

/// The pieces of form [tree] (a form's tree JSON) as inline forms draw
/// them with the link [link] (DS4.21): containers are walked, the link's
/// Input marked, Tables, inline forms and buttons left out.
List<EmbeddedPiece> embeddedPieces(Map<String, dynamic>? tree, String? link) {
  final out = <EmbeddedPiece>[];
  void walk(Object? n) {
    if (n is List) {
      for (final c in n) {
        walk(c);
      }
      return;
    }
    if (n is! Map) return;
    final kind = n['kind'] as String?;
    if (kind != null && embeddedLeftOut.contains(kind)) return;
    final code = n['code'] as String?;
    if (kind == inputKind && code != null) {
      final binding = n['binding'] as String?;
      out.add(EmbeddedPiece(
        code: code,
        title: '$code${n['editor'] == null ? '' : ' · ${n['editor']}'}',
        setByServer: link != null && binding == link,
        locked: n['editable'] == false,
      ));
    } else if (kind == 'Field' && code != null) {
      out.add(EmbeddedPiece(code: code, title: '$code · ${n['path'] ?? ''}', locked: true));
    }
    for (final e in n.entries) {
      if (e.key == 'children' || e.value is Map) walk(e.value);
    }
  }
  walk(tree?['content']);
  return out;
}

/// A form as the canvas draws it: an owner node with its slots (title,
/// content; the actions as ghosts), FD6 A.
class DesignerForm {
  DesignerForm({
    required this.id,
    required this.code,
    this.entity,
    this.label,
    this.fillsWindow = false,
    this.save = true,
    this.delete = false,
    this.slots = const [],
    this.actions = const [],
  });

  final int id;
  final String code;

  /// The entity (the enum value, `CONTACT`).
  final String? entity;
  final String? label;

  /// The form's height is "fill the window" (3-9, DS3.9).
  final bool fillsWindow;

  /// The flags Save and Delete (3-7).
  final bool save;
  final bool delete;

  /// The form's slots that hold pieces (title, content).
  final List<DesignerSlot> slots;

  /// The ghost buttons of the form's actions (DS3.9).
  final List<DesignerGhost> actions;

  /// The content slot.
  DesignerSlot? get content => slots.where((s) => s.formContent).firstOrNull;

  /// The content slot's row id (null: not stored yet).
  int? get contentId => content?.id;

  /// The content's pieces at the top level.
  List<DesignerBox> get boxes => content?.pieces ?? const [];

  /// A form whose content holds a Wizard (its own buttons, DS3.9).
  bool get isWizard => content?.holdsWizard ?? false;

  /// Every slot, nested ones included, in tree order.
  Iterable<DesignerSlot> get allSlots sync* {
    Iterable<DesignerSlot> walk(List<DesignerSlot> list) sync* {
      for (final s in list) {
        yield s;
        for (final p in s.pieces) {
          yield* walk(p.slots);
        }
      }
    }
    yield* walk(slots);
  }

  /// Every box (ghosts excluded), nested ones included, in tree order.
  Iterable<DesignerBox> get allBoxes sync* {
    for (final s in slots) {
      for (final b in s.pieces) {
        yield b;
        yield* b.inside;
      }
    }
  }

  /// The box with row id [id], or null.
  DesignerBox? box(int? id) => id == null ? null : allBoxes.where((b) => b.id == id).firstOrNull;

  /// The box with code [code], or null.
  DesignerBox? boxByCode(String code) => allBoxes.where((b) => b.code == code).firstOrNull;

  /// The slot with row id [id] (a stored slot selected in the tree), or null.
  DesignerSlot? slotById(int? id) => id == null ? null : allSlots.where((s) => !s.children && s.id == id).firstOrNull;

  /// The codes of all pieces (a new code must be new in the form, P92).
  Set<String> get codes => {for (final b in allBoxes) b.code};

  /// The bindings of the Inputs (✓ in the Fields tab).
  Set<String> get bindings => {for (final b in allBoxes) if (b.isInput && b.binding != null) b.binding!};

  /// The place the Pieces tab offers its kinds for (DS3.6): the slot of the
  /// selected piece, a selected stored slot, else the form's content.
  DesignerSlot? focusSlot(int? selectedId) {
    final s = slotById(selectedId);
    if (s != null) return s;
    final b = box(selectedId);
    if (b != null) {
      // a container: its first slot that holds pieces; else where it stands
      final inner = b.slots.where((s) => s.holds != PlaceHolds.none).firstOrNull;
      if (inner != null && b.slots.length == 1) return inner;
      return b.slot ?? content;
    }
    return content;
  }
}

/// Reads form [formNode] (a `DataForm` node of the configuration tree) for
/// the canvas with the [kinds]; [root] gives the providers and expressions
/// a piece names (a missing one makes it a red box), [issues] the
/// checker's warnings.
DesignerForm? designerForm(AppConfigNode formNode,
    {required ConfigKinds kinds, AppConfigNode? root, List<ConfigIssueInfo> issues = const []}) {
  final tree = formNode.formTree;
  if (tree == null || formNode.id == null) return null;
  // the codes of each collection; null when the tree has no such collection
  Set<String>? names(String label) {
    final c = root?.children.where((c) => c.isCollection && c.label == label).firstOrNull;
    return c == null ? null : {for (final n in c.children) n.label};
  }
  // the forms' trees by code, for the inline forms' embedded pieces (D4b)
  final formTrees = <String, Map<String, dynamic>?>{
    for (final f in root?.children.where((c) => c.isCollection && c.label == 'dataForms').firstOrNull?.children ??
        const <AppConfigNode>[])
      f.label: f.formTree,
  };
  final providers = names('entityProviders');
  final renderers = names('entityRenderers');
  final expressions = names('expressions');
  final byNode = <int, List<String>>{};
  for (final i in issues) {
    if (i.nodeId != null) byNode.putIfAbsent(i.nodeId!, () => []).add(i.message);
  }

  Map<String, dynamic> map(Object? o) => o is Map ? o.cast<String, dynamic>() : const <String, dynamic>{};
  String? rule(Map<String, dynamic> n, String name) {
    final r = map(n[name]);
    final e = r['expressionRef'] as String?;
    if (e != null) return e;
    final p = r['path'] as String?;
    return p == null ? null : '${r['not'] == true ? 'not ' : ''}$p';
  }

  int? idOf(Map<String, dynamic> n) => (n['id'] as num?)?.toInt();

  late DesignerBox Function(Map<String, dynamic> n) read;

  /// The slots of the piece or form [n] (owner [ownerId], [ownerCode]).
  List<DesignerSlot> slotsOf(Map<String, dynamic> n, {required bool form}) {
    final out = <DesignerSlot>[];
    final ownerCode = n['code'] as String? ?? '?';
    final ownerKind = n['kind'] as String? ?? '?';
    for (final ref in pieceSlots(kinds, n)) {
      final kindInfo = kinds.kind(ref.kind);
      final rel = kindInfo?.childrenRelation;
      if (rel == null) continue;
      final json = ref.json;
      final slot = DesignerSlot(
        name: ref.name,
        kind: ref.kind,
        id: json == null ? null : idOf(json),
        ownerId: idOf(n),
        ownerCode: ownerCode,
        ownerKind: ownerKind,
        code: ref.children ? ownerCode : (json?['code'] as String? ?? '${ownerCode}_${ref.name}'),
        holds: PlaceHolds.of(rel.holds),
        actionTypes: rel.actionTypes,
        allowed: rel.allowedKinds,
        layout: ref.children && ownerKind != 'Box'
            ? null
            : map(json?['layout'])['kind'] as String? ?? (ref.children && ownerKind == 'Box' ? 'HBoxLayout' : 'FormLayout'),
        layoutJson: ref.children && ownerKind != 'Box' ? const {} : map(json?['layout']),
        children: ref.children,
        formContent: form && ref.name == 'content',
      );
      final pieces = <DesignerBox>[];
      for (final c in (json?['children'] as List?) ?? const []) {
        if (c is! Map) continue;
        final b = read(c.cast<String, dynamic>());
        if (b.isGhost && (b.isAction || c['kind'] == 'Action')) continue; // drawn as ghosts
        b.slot = slot;
        pieces.add(b);
      }
      slot.pieces = pieces;
      out.add(slot);
    }
    return out;
  }

  read = (Map<String, dynamic> n) {
    final kind = n['kind'] as String? ?? '?';
    final id = idOf(n);
    final problems = <String>[];
    final binding = n['binding'] as String?;
    final problem = n['bindingProblem'] as String?;
    if (problem != null) problems.add('binding ${binding ?? ''}: $problem');
    final provider = n['entityProviderRef'] as String?;
    final renderer = n['entityRendererRef'] as String?;
    final select = kind == inputKind && n['editor'] == 'ENTITY_SELECT';
    final listMissing = providers != null && provider != null && !providers.contains(provider);
    final rendererMissing = renderers != null && renderer != null && !renderers.contains(renderer);
    // a select says what it lacks with ⚠ (DS4.9, D4b); other pieces stay red
    String? noList;
    if (select) {
      noList = [
        if (provider == null) 'no list' else if (listMissing) 'list $provider does not exist',
        if (renderer == null) 'no renderer' else if (rendererMissing) 'renderer $renderer does not exist',
      ].join(', ');
      if (noList.isEmpty) noList = null;
    } else {
      if (listMissing) problems.add('list $provider does not exist');
      if (rendererMissing) problems.add('renderer $renderer does not exist');
    }
    for (final r in const ['visibilityRule', 'validityRule', 'editabilityRule']) {
      final code = map(n[r])['expressionRef'] as String?;
      if (expressions != null && code != null && !expressions.contains(code)) problems.add('expression $code does not exist');
    }
    // the ids of the piece and of its rows: a warning on any of them is the piece's
    final ids = <int>{
      if (id != null) id,
      for (final v in map(n['ids']).values)
        if (v is num) v.toInt(),
      for (final r in const ['visibilityRule', 'validityRule', 'editabilityRule'])
        if (map(n[r])['id'] is num) (map(n[r])['id'] as num).toInt(),
    };
    final isTable = kind == tableKind;
    final isRef = kind == formRefKind;
    final box = DesignerBox(
      kind: kind,
      code: n['code'] as String? ?? kind,
      id: id,
      // a renderer piece's label is its hint label (phase 3-6)
      label: n['label'] as String? ?? map(n['hints'])['label'] as String?,
      binding: binding ?? (kind != inputKind && !isTable && !isRef ? n['path'] as String? : null),
      editor: n['editor'] as String?,
      mandatory: n['mandatory'] as bool? ?? false,
      // a Table is read-only unless stored editable, inline forms editable unless stored off (3-10)
      editable: n['editable'] as bool? ?? (kind != inputKind && kind != tableKind),
      visibilityRule: rule(n, 'visibilityRule'),
      validityRule: rule(n, 'validityRule'),
      editabilityRule: rule(n, 'editabilityRule'),
      reloadOnChangeOf: [for (final r in (n['reloadOnChangeOf'] as List?) ?? const []) '$r'],
      columns: [
        for (final c in (n['tableColumns'] as List?) ?? const [])
          if (c is Map)
            DesignerColumn(
              id: (c['id'] as num?)?.toInt(),
              code: c['code'] as String? ?? '',
              key: c['key'] as String?,
              header: c['header'] as String?,
            ),
      ],
      slots: slotsOf(n, form: false),
      problems: problems,
      warnings: [for (final i in ids) ...?byNode[i]],
      provider: provider,
      rowForm: isRef ? n['form'] as String? : n['dataFormRef'] as String?,
      parentReference: isRef ? n['link'] as String? : n['parentReference'] as String?,
      actionType: kind == 'Action' ? n['type'] as String? : null,
      allowAdd: n['allowAdd'] as bool? ?? true,
      allowEdit: n['allowEdit'] as bool? ?? true,
      allowDelete: n['allowDelete'] as bool? ?? true,
      noList: noList,
      embedded: isRef ? embeddedPieces(formTrees[n['form']], n['link'] as String?) : const [],
      json: n,
    );
    for (final s in box.slots) {
      s.owner = box;
    }
    if (isTable) _tableGhosts(box);
    return box;
  };

  final slots = slotsOf(tree, form: true);
  final save = tree['save'] != false;
  final delete = tree['delete'] == true;
  final form = DesignerForm(
    id: formNode.id!,
    code: formNode.label,
    entity: formNode.entityValue,
    label: formNode.formLabel,
    fillsWindow: tree['height'] == 'fillWindow',
    save: save,
    delete: delete,
    slots: slots,
    actions: const [],
  );
  final code = formNode.label;
  final wizard = form.isWizard;
  // the wizard's summary (DS3.9): a faint ghost on the last step's page while
  // the Wizard's `summary` is on (the default)
  for (final w in form.allBoxes.where((b) => b.kind == 'Wizard' && b.json['summary'] != false)) {
    final steps = [for (final s in w.slots) ...s.pieces.where((p) => p.kind == 'Step')];
    final last = steps.lastOrNull?.slots.firstOrNull;
    if (last != null && w.id != null) {
      last.ghosts = [...last.ghosts, DesignerGhost(ownerCode: w.code, ownerId: w.id!, action: 'summary', on: true)];
    }
  }
  return DesignerForm(
    id: form.id,
    code: form.code,
    entity: form.entity,
    label: form.label,
    fillsWindow: form.fillsWindow,
    save: save,
    delete: delete,
    slots: slots,
    actions: wizard
        ? [
            // a wizard form has its own buttons (DS3.9, D2-12): fixed, no flags
            for (final a in const ['cancel', 'back', 'next', 'finish'])
              DesignerGhost(ownerCode: code, ownerId: form.id, action: a, on: true),
          ]
        : [
            DesignerGhost(ownerCode: code, ownerId: form.id, action: 'save', on: save),
            DesignerGhost(ownerCode: code, ownerId: form.id, action: 'delete', on: delete),
          ],
  );
}

/// A Table's ghost buttons from its flags, the off ones too (DS3.8, rubber
/// duck 6c): Add in its actions slot, Edit and Delete in its rowActions.
void _tableGhosts(DesignerBox t) {
  for (final s in t.slots) {
    final types = s.holds == PlaceHolds.actions ? s.actionTypes : const <String>[];
    s.ghosts = [
      for (final type in types)
        () {
          final flag = switch (type) {
            'ADD' => t.allowAdd,
            'EDIT' => t.allowEdit,
            'DELETE' => t.allowDelete,
            _ => true,
          };
          final on = t.editable && flag;
          return DesignerGhost(
            ownerCode: t.code,
            ownerId: t.id,
            action: type.toLowerCase(),
            on: on,
            reason: on ? null : (!t.editable ? 'table not editable' : 'allow${type[0]}${type.substring(1).toLowerCase()} off'),
          );
        }(),
    ];
  }
}

// -----------------------------------------------------------------------------
// What fits where (DS3.8)
// -----------------------------------------------------------------------------

/// What is being placed: its kind, its words for a refusal, and for a move
/// the box itself.
class Placing {
  const Placing({required this.kind, required this.label, this.moving, this.actionType});

  final String kind;

  /// "Website", "Input email", "Table phones".
  final String label;

  /// The box being moved (null: something new).
  final DesignerBox? moving;
  final String? actionType;

  /// It is, or holds, a form piece (BUG-place's chain applies).
  bool get needsDrawnChain => formPieceKinds.contains(kind) || (moving?.holdsFormPieces ?? false);
}

/// The verdict on one place for what is being placed: blue ([ok]) or red
/// with the [reason] in the admin's words; [rule] the visibility rule of a
/// container on the way (the badge "👁 isOrganisation").
class PlaceVerdict {
  const PlaceVerdict.ok({this.rule})
      : ok = true,
        reason = null;
  const PlaceVerdict.refused(this.reason)
      : ok = false,
        rule = null;

  final bool ok;
  final String? reason;
  final String? rule;
}

String _a(String kind) {
  final w = kindLabel(kind);
  return '${RegExp('^[AEIOU]').hasMatch(w) ? 'an' : 'a'} $w';
}

/// Whether a piece of [kind] standing in [slot] is drawn there (the
/// server's `refuseUndrawn`, step by step).
bool _drawnIn(String kind, DesignerSlot slot) => switch (slot.holds) {
      PlaceHolds.fields => kind != 'Tab' && kind != 'Step',
      PlaceHolds.tabs => kind == 'Tab',
      PlaceHolds.steps => kind == 'Step',
      PlaceHolds.actions => kind == 'Action',
      _ => false,
    };

/// The box whose place does not draw fields on the way up from [slot] to
/// the form's content (BUG-place's chain); null: the chain draws fields.
DesignerBox? undrawnAbove(DesignerSlot slot) {
  for (var s = slot; s.owner != null; s = s.up!) {
    final owner = s.owner!;
    final up = owner.slot;
    if (up == null) return null;
    if (!_drawnIn(owner.kind, up)) return up.owner ?? owner;
  }
  return null;
}

/// The visibility rule of the nearest container above [slot] (DS4.19's badge).
String? ruleAbove(DesignerSlot slot) {
  for (DesignerSlot? s = slot; s != null; s = s.up) {
    final r = s.owner?.visibilityRule;
    if (r != null) return r;
  }
  return null;
}

/// May [what] go to place [index] of [slot] (DS3.8)? The server's rule
/// read from the same descriptions: the kinds the slot allows, what it
/// holds, a Wizard alone in an empty form content, and for a form piece (or
/// a container holding one) every place up to the content drawing fields.
PlaceVerdict placeVerdict(DesignerSlot slot, Placing what) {
  final kind = what.kind;
  final into = slot.place;
  String no(String why) => '${what.label} cannot go into $into: $why';
  final moving = what.moving;
  if (moving != null) {
    for (DesignerSlot? s = slot; s != null; s = s.up) {
      if (identical(s.owner, moving)) return PlaceVerdict.refused(no('it would stand inside itself'));
    }
  }
  if (slot.holdsWizard && !(moving != null && moving.kind == 'Wizard' && identical(moving.slot, slot))) {
    return PlaceVerdict.refused(no('a wizard stands alone in its form'));
  }
  if (kind == 'Wizard') {
    final others = slot.pieces.where((p) => !identical(p, moving));
    if (!slot.formContent || others.isNotEmpty) {
      return PlaceVerdict.refused(no('a wizard is its own form: make a new form'));
    }
  }
  switch (slot.holds) {
    case PlaceHolds.tabs:
      if (kind != 'Tab') return PlaceVerdict.refused(no('a Tabs holds only Tabs; put it into a Tab\'s content'));
    case PlaceHolds.steps:
      if (kind != 'Step') return PlaceVerdict.refused(no('a Wizard holds only Steps; put it into a Step\'s content'));
    case PlaceHolds.actions:
      if (kind != 'Action') return PlaceVerdict.refused(no('it holds Actions only (${slot.actionTypes.join(', ')})'));
      if (what.actionType != null && slot.actionTypes.isNotEmpty && !slot.actionTypes.contains(what.actionType)) {
        return PlaceVerdict.refused(no('it runs ${slot.actionTypes.join(', ')} only'));
      }
    case PlaceHolds.fields:
      if (kind == 'Tab') return PlaceVerdict.refused(no('a Tab stands only among the Tabs of a Tabs'));
      if (kind == 'Step') return PlaceVerdict.refused(no('a Step stands only among the Steps of a Wizard'));
    case PlaceHolds.display:
    case PlaceHolds.none:
      if (what.needsDrawnChain) {
        return PlaceVerdict.refused(no(formPieceKinds.contains(kind)
            ? 'no field is drawn there (it shows ${slot.holds == PlaceHolds.display ? 'text and display pieces' : 'nothing'} only)'
            : 'it holds fields, and no field is drawn there'));
      }
  }
  if (slot.allowed.isNotEmpty && !slot.allowed.contains(kind)) {
    return PlaceVerdict.refused(no('${_a(kind)} cannot stand there'));
  }
  if (what.needsDrawnChain) {
    final blocker = undrawnAbove(slot);
    if (blocker != null) return PlaceVerdict.refused(no('it stands inside the ${kindLabel(blocker.kind)} ${blocker.code}'));
  }
  return PlaceVerdict.ok(rule: ruleAbove(slot));
}

/// The kinds the Pieces tab offers for [slot] (DS3.6): those that fit,
/// without Inputs (from the Fields tab) and Actions (FD41 A); a Wizard
/// that does not fit comes greyed with its reason.
List<(String kind, String? greyed)> pieceKindsFor(DesignerSlot slot) {
  final out = <(String, String?)>[];
  for (final k in slot.allowed) {
    if (k == inputKind || k == 'Action') continue;
    final v = placeVerdict(slot, Placing(kind: k, label: kindLabel(k)));
    if (v.ok) {
      out.add((k, null));
    } else if (k == 'Wizard' && slot.holds == PlaceHolds.fields) {
      // greyed only where fields stand: elsewhere a wizard never fits
      out.add((k, 'a wizard is its own form: make a new form'));
    }
  }
  return out;
}

// -----------------------------------------------------------------------------
// Pages (DS3.10, phase D3b)
// -----------------------------------------------------------------------------

/// A bar of pages: a Tabs or a Wizard (its children are pages).
bool isPageBar(DesignerBox b) => b.kind == 'Tabs' || b.kind == 'Wizard';

/// The pages of bar [bar], in order.
List<DesignerBox> pagesOf(DesignerBox bar) => [for (final s in bar.slots) ...s.pieces.where((p) => p.isPage)];

/// Whether node [id] is [b], a piece inside it, one of its slots or a column
/// of a Table inside it.
bool holdsNode(DesignerBox b, int? id) {
  if (id == null) return false;
  if (b.id == id) return true;
  bool slotHolds(DesignerSlot s) => s.id == id && !s.children;
  if (b.slots.any(slotHolds) || b.columns.any((c) => c.id == id)) return true;
  for (final p in b.inside) {
    if (p.id == id || p.slots.any(slotHolds) || p.columns.any((c) => c.id == id)) return true;
  }
  return false;
}

/// The open page of [bar] (DS3.10): the one kept in [openPages] (bar code
/// → page code), else the page holding the selected node [selectedId], else
/// the first; null: no pages.
DesignerBox? openPageOf(DesignerBox bar, int? selectedId, Map<String, String> openPages) {
  final pages = pagesOf(bar);
  if (pages.isEmpty) return null;
  // the page the editor keeps open wins (it follows the selection itself, and
  // a header held while dragging opens another page with the piece selected)
  final kept = pages.where((p) => p.code == openPages[bar.code]).firstOrNull;
  if (kept != null) return kept;
  for (final p in pages) {
    if (holdsNode(p, selectedId)) return p;
  }
  return pages.first;
}

/// The pages that must be open to show node [id] (bar code → page code),
/// outermost first; empty when it stands on no page.
Map<String, String> pagesShowing(DesignerForm form, int? id) {
  final out = <String, String>{};
  if (id == null) return out;
  for (final bar in form.allBoxes.where(isPageBar)) {
    for (final p in pagesOf(bar)) {
      if (holdsNode(p, id)) out[bar.code] = p.code;
    }
  }
  return out;
}

/// The marks of page [page] on its bar (DS3.10): [hidden] are the codes of
/// the pieces hidden for the chosen record.
({bool empty, bool hidden, bool problem, bool noLabel}) pageMarks(DesignerBox page, Set<String> hidden) {
  final pieces = [for (final s in page.slots) ...s.pieces];
  final all = page.inside.toList();
  return (
    empty: pieces.isEmpty,
    hidden: pieces.isNotEmpty && pieces.every((p) => hidden.contains(p.code)),
    problem: page.broken || page.warnings.isNotEmpty || all.any((b) => b.broken || b.warnings.isNotEmpty),
    noLabel: page.label == null || page.label!.trim().isEmpty,
  );
}

/// A new code for a page from [base] (`tab`, `step`) with the smallest free
/// number from 1, as the server names the first Tab of a wrap (`tab1`).
String newPageCode(String base, Set<String> taken) {
  var n = 1;
  while (taken.contains('$base$n')) {
    n++;
  }
  return '$base$n';
}

// -----------------------------------------------------------------------------
// Wrap and unwrap (DS4.3, phase D3b)
// -----------------------------------------------------------------------------

/// The kinds a selection can be wrapped in (no Wizard: a wizard is its own form).
const wrapKinds = ['Group', 'Box', 'Grid', 'Tabs'];

/// Where [b] stands, in the words of a refusal: "the Box name_row".
String _standsIn(DesignerBox b) {
  final o = b.slot?.owner;
  return o == null ? 'the form' : 'the ${kindLabel(o.kind)} ${o.code}';
}

/// Why [boxes] cannot be wrapped in [kind] (the server's refusals, K3);
/// null: they can.
String? wrapGreyed(List<DesignerBox> boxes, String kind) {
  if (boxes.isEmpty) return 'nothing selected';
  for (final b in boxes) {
    if (b.kind == 'Tab') return 'a tab stands only in a tab bar: ${b.code} cannot be wrapped';
    if (b.kind == 'Step') return 'a step stands only in a wizard: ${b.code} cannot be wrapped';
    if (b.kind == 'Wizard') return 'a wizard must stay alone in its form: ${b.code}';
  }
  final slot = boxes.first.slot;
  if (boxes.any((b) => !identical(b.slot, slot))) {
    final seen = <DesignerSlot?>{};
    final parts = [
      for (final b in boxes)
        if (seen.add(b.slot)) '${b.code} stands in ${_standsIn(b)}',
    ];
    return 'not side by side in one place: ${parts.join(', ')}';
  }
  if (slot == null) return 'the form itself cannot be wrapped';
  final container = kind == 'Grid' ? 'Box' : kind;
  final v = placeVerdict(slot, Placing(kind: container, label: 'A new ${kind == 'Grid' ? 'Grid' : kind}'));
  if (!v.ok) return v.reason;
  // the pieces must fit inside the new container: a form piece needs a place that draws fields
  if (slot.holds != PlaceHolds.fields && boxes.any((b) => b.isFormPiece || b.holdsFormPieces)) {
    return 'no field is drawn there';
  }
  return null;
}

/// What an unwrap of [box] does (DS4.3): its pieces, what goes with it, its
/// rule and the pieces that keep a rule of their own.
class UnwrapInfo {
  const UnwrapInfo({
    required this.code,
    required this.pieces,
    this.goes = const [],
    this.rule,
    this.ruleTargets = 0,
    this.ownRules = const [],
  });

  final String code;

  /// The pieces that take the container's place, in order.
  final List<DesignerBox> pieces;

  /// What goes with it: "title "Organisation"", "the labels Details, Addresses",
  /// "columns 2", "after Finish: eventForm".
  final List<String> goes;

  /// The rule written on the pieces with the tick on (the container's, or
  /// the pages' rules for a Tabs or a Wizard); null: none.
  final String? rule;

  /// The number of pieces that get the rule.
  final int ruleTargets;

  /// The pieces that keep a rule of their own.
  final List<String> ownRules;
}

/// Why [box] cannot be unwrapped; null: it can (a Group, Box, Tabs or Wizard).
String? unwrapGreyed(DesignerBox box) {
  if (box.kind == 'Tab') return "a tab's pieces cannot stand in a tab bar: use Move to tab or Delete";
  if (box.kind == 'Step') return "a step's pieces cannot stand in a wizard: use Move to step or Delete";
  if (!const {'Group', 'Box', 'Tabs', 'Wizard'}.contains(box.kind)) return 'only a Group, Box, Tabs or Wizard can be unwrapped';
  return null;
}

/// What an unwrap of [box] does, read from its tree JSON.
UnwrapInfo unwrapInfo(DesignerBox box) {
  final pages = isPageBar(box) ? pagesOf(box) : const <DesignerBox>[];
  final pieces = isPageBar(box)
      ? [for (final p in pages) for (final s in p.slots) ...s.pieces]
      : [for (final s in box.slots) if (s.holds == PlaceHolds.fields || s.children) ...s.pieces];
  final goes = <String>[];
  Map<String, dynamic> map(Object? o) => o is Map ? o.cast<String, dynamic>() : const {};
  if (box.kind == 'Group') {
    final title = (map(box.json['title'])['children'] as List?)?.whereType<Map>().map((c) => c['value']).whereType<String>().join(' ');
    if (title != null && title.isNotEmpty) goes.add('the title "$title"');
  }
  final layout = map(box.json['layout']);
  if (layout['kind'] == 'GridLayout') goes.add('the grid layout, columns ${layout['columns'] ?? 2}');
  if (pages.isNotEmpty) {
    goes.add('the ${box.kind == 'Wizard' ? 'steps' : 'tabs'} ${pages.map((p) => p.label == null || p.label!.isEmpty ? p.code : p.label!).join(', ')}');
  }
  if (box.kind == 'Wizard') {
    if (box.json['afterFinish'] is String) goes.add('after Finish: ${box.json['afterFinish']}');
    if (box.json['summary'] != false) goes.add('the summary of the last step');
  }
  // the rule: the container's, else the pages' (each on its own pieces)
  String? rule = box.visibilityRule;
  var targets = 0;
  final own = <String>[];
  if (rule != null) {
    for (final p in pieces) {
      if (p.visibilityRule == null) {
        targets++;
      } else {
        own.add(p.code);
      }
    }
  } else {
    final ruled = [for (final p in pages) if (p.visibilityRule != null) p];
    if (ruled.isNotEmpty) {
      rule = ruled.map((p) => p.visibilityRule!).toSet().join(', ');
      for (final p in ruled) {
        for (final s in p.slots) {
          for (final x in s.pieces) {
            if (x.visibilityRule == null) {
              targets++;
            } else {
              own.add(x.code);
            }
          }
        }
      }
    }
  }
  return UnwrapInfo(code: box.code, pieces: pieces, goes: goes, rule: rule, ruleTargets: targets, ownRules: own);
}

/// A Step's code from its label (formDesigner.md DS4.10 G14; phase D4b):
/// "Notes" → `notes`, "Series and year" → `seriesAndYear`, a taken code
/// gets the smallest free number; without a label `step1`, `step2` … (D3).
String stepCodeFrom(String? label, Set<String> taken) {
  final words = [for (final w in (label ?? '').split(RegExp(r'[^A-Za-z0-9]+'))) if (w.isNotEmpty) w];
  if (words.isEmpty || !RegExp('^[A-Za-z]').hasMatch(words.first)) return newPageCode('step', taken);
  final base = [
    words.first.toLowerCase(),
    for (final w in words.skip(1)) w[0].toUpperCase() + w.substring(1).toLowerCase(),
  ].join();
  return newCode(base, taken);
}

/// A new code for a piece from [base] that form [taken] does not have
/// yet: [base] itself, else with the smallest number (P92).
String newCode(String base, Set<String> taken) {
  if (!taken.contains(base)) return base;
  var n = 2;
  while (taken.contains('$base$n')) {
    n++;
  }
  return '$base$n';
}

/// "foundedYear" → "Founded year": the label of a new Input when the
/// server sends none (the server's own rule, `FieldLabels`).
String labelOf(String field) {
  final words = field
      .replaceAllMapped(RegExp(r'([a-z0-9])([A-Z])'), (m) => '${m[1]} ${m[2]}')
      .replaceAll('_', ' ')
      .toLowerCase()
      .trim();
  return words.isEmpty ? field : words[0].toUpperCase() + words.substring(1);
}
