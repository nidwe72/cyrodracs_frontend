// What the designer's canvas draws (formDesigner.md DS3.3, DS3.4; phase
// D1b): a form read from its tree (`dataForms.tree`, version 1) as boxes,
// with their badges, the red boxes of broken pieces and the ⚠ of checker
// warnings by node id. Read from the same JSON the tree editor reads, so
// the canvas and the tree always show the same rows.

import '../../core/models/app_config_node.dart';
import '../app_config_service.dart';

/// The kind of an Input in the server's tree.
const inputKind = 'DataFormElement';

/// The kind of a Table in the server's tree.
const tableKind = 'Table';

/// The editors an Input never gets in the designer (no display editors
/// for Inputs, formDesigner.md DS4.5; 3-6 makes them display pieces).
const displayEditors = {'ALERT', 'BADGE', 'CHIP', 'CARD', 'STATUS_DOT'};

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

/// One box of the canvas: a piece of the form's content slot.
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
    this.children = const [],
    this.problems = const [],
    this.warnings = const [],
    this.provider,
    this.rowForm,
    this.parentReference,
    this.actionType,
  });

  /// The kind (`DataFormElement`, `Table`, or one the canvas does not know).
  final String kind;
  final String code;
  final int? id;

  /// An Input's label (FD31 B); null: none stored (the app shows the code).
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

  /// The pieces inside a kind the canvas does not know (drawn as plain boxes).
  final List<DesignerBox> children;

  /// Why the piece cannot work (a red box, DS3.4); empty: it works.
  final List<String> problems;

  /// The checker's warnings on this piece (⚠, FD10 A).
  final List<String> warnings;

  /// A select's or a Table's provider; a Table's row form and its link.
  final String? provider;
  final String? rowForm;
  final String? parentReference;

  /// An Action's type (`SAVE`, `DELETE`; phase 3-7); null for other kinds.
  final String? actionType;

  bool get isAction => kind == 'Action';

  bool get isInput => kind == inputKind;
  bool get isTable => kind == tableKind;

  /// A kind the canvas knows (D1: Inputs and Tables, FD26 A; since 3-6
  /// the renderer pieces a form draws, renderables.md RN10; since 3-7 a
  /// stored Action, a known box "Action save2 · SAVE"). The kinds of later
  /// phases (Tabs, FormRef, Wizard) stay plain boxes.
  bool get known => isInput || isTable || !laterKinds.contains(kind);

  /// The form kinds of later phases (3-8 to 3-11): plain boxes on the canvas.
  static const laterKinds = {'Tabs', 'Tab', 'FormRef', 'Wizard', '?'};

  bool get broken => problems.isNotEmpty;

  /// The box's title: `Input founded · YEAR_PICKER`, `Table addresses`.
  String get title {
    if (isInput) return 'Input $code${editor == null ? '' : ' · $editor'}';
    if (isTable) return 'Table $code';
    if (isAction) return 'Action $code${actionType == null ? '' : ' · $actionType'}';
    return '$kind $code';
  }

  /// The second line: the label and the binding, or the row form and link.
  String get subtitle {
    final parts = <String>[
      if (label != null && label!.isNotEmpty) '"$label"',
      if (isInput && binding != null) 'binding $binding',
      if (!isInput && !isTable && binding != null) 'path $binding',
      if (isTable && rowForm != null) 'rows $rowForm',
      if (isTable && parentReference != null) 'link $parentReference',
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
        if (!editable || editabilityRule != null) '🔒${editabilityRule == null ? '' : ' $editabilityRule'}',
        if (warnings.isNotEmpty) '⚠ ${warnings.length}',
      ];
}

/// A form as the canvas draws it.
class DesignerForm {
  DesignerForm({
    required this.id,
    required this.code,
    this.entity,
    this.label,
    this.contentId,
    this.layout,
    this.boxes = const [],
  });

  final int id;
  final String code;

  /// The entity (the enum value, `CONTACT`).
  final String? entity;
  final String? label;

  /// The content slot's row id; null: not stored yet (an insert creates it
  /// through `slot: "content"`).
  final int? contentId;

  /// The content slot's layout kind (`FormLayout` when none is stored).
  final String? layout;
  final List<DesignerBox> boxes;

  /// Every box, nested ones included, in tree order.
  Iterable<DesignerBox> get allBoxes sync* {
    Iterable<DesignerBox> walk(List<DesignerBox> list) sync* {
      for (final b in list) {
        yield b;
        yield* walk(b.children);
      }
    }
    yield* walk(boxes);
  }

  /// The box with row id [id], or null.
  DesignerBox? box(int? id) => id == null ? null : allBoxes.where((b) => b.id == id).firstOrNull;

  /// The codes of all pieces (a new code must be new in the form, P92).
  Set<String> get codes => {for (final b in allBoxes) b.code};

  /// The bindings of the Inputs (✓ in the Fields tab).
  Set<String> get bindings => {for (final b in allBoxes) if (b.isInput && b.binding != null) b.binding!};
}

/// Reads form [formNode] (a `DataForm` node of the configuration tree) for
/// the canvas; [root] gives the providers and expressions a piece names
/// (a missing one makes it a red box), [issues] the checker's warnings.
DesignerForm? designerForm(AppConfigNode formNode, {AppConfigNode? root, List<ConfigIssueInfo> issues = const []}) {
  final tree = formNode.formTree;
  if (tree == null || formNode.id == null) return null;
  // the codes of each collection; null when the tree has no such collection
  Set<String>? names(String label) {
    final c = root?.children.where((c) => c.isCollection && c.label == label).firstOrNull;
    return c == null ? null : {for (final n in c.children) n.label};
  }
  final providers = names('entityProviders');
  final renderers = names('entityRenderers');
  final expressions = names('expressions');
  final byNode = <int, List<String>>{};
  for (final i in issues) {
    if (i.nodeId != null) byNode.putIfAbsent(i.nodeId!, () => []).add(i.message);
  }

  Map<String, dynamic> map(Object? o) => o is Map ? o.cast<String, dynamic>() : const <String, dynamic>{};
  String? rule(Map<String, dynamic> n, String name) => map(n[name])['expressionRef'] as String?;

  DesignerBox read(Map<String, dynamic> n) {
    final kind = n['kind'] as String? ?? '?';
    final id = (n['id'] as num?)?.toInt();
    final problems = <String>[];
    final binding = n['binding'] as String?;
    final problem = n['bindingProblem'] as String?;
    if (problem != null) problems.add('binding ${binding ?? ''}: $problem');
    final provider = n['entityProviderRef'] as String?;
    if (providers != null && provider != null && !providers.contains(provider)) {
      problems.add('provider $provider does not exist');
    }
    final renderer = n['entityRendererRef'] as String?;
    if (renderers != null && renderer != null && !renderers.contains(renderer)) {
      problems.add('renderer $renderer does not exist');
    }
    for (final r in const ['visibilityRule', 'validityRule', 'editabilityRule']) {
      final code = rule(n, r);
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
    final children = <DesignerBox>[];
    if (kind != inputKind && kind != tableKind) {
      for (final e in n.entries) {
        // a Group's or Alert's title is drawn by the form, not a box of its own
        if (e.key == 'title') continue;
        final v = e.value;
        if (v is List) {
          for (final c in v) {
            if (c is Map && c['kind'] != null) children.add(read(c.cast<String, dynamic>()));
          }
        } else if (v is Map && v['kind'] != null && v['children'] is List) {
          for (final c in v['children'] as List) {
            if (c is Map && c['kind'] != null) children.add(read(c.cast<String, dynamic>()));
          }
        }
      }
    }
    return DesignerBox(
      kind: kind,
      code: n['code'] as String? ?? kind,
      id: id,
      // a renderer piece's label is its hint label (phase 3-6)
      label: n['label'] as String? ?? map(n['hints'])['label'] as String?,
      binding: binding ?? (kind != inputKind && kind != tableKind ? n['path'] as String? : null),
      editor: n['editor'] as String?,
      mandatory: n['mandatory'] as bool? ?? false,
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
      children: children,
      problems: problems,
      warnings: [for (final i in ids) ...?byNode[i]],
      provider: provider,
      rowForm: n['dataFormRef'] as String?,
      parentReference: n['parentReference'] as String?,
      actionType: kind == 'Action' ? n['type'] as String? : null,
    );
  }

  final content = map(tree['content']);
  return DesignerForm(
    id: formNode.id!,
    code: formNode.label,
    entity: formNode.entityValue,
    label: formNode.formLabel,
    contentId: (content['id'] as num?)?.toInt(),
    layout: map(content['layout'])['kind'] as String? ?? 'FormLayout',
    boxes: [
      for (final c in (content['children'] as List?) ?? const [])
        if (c is Map) read(c.cast<String, dynamic>()),
    ],
  );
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
