// The descriptors of the configured kinds as the tree editor reads them
// (`configKinds`, metamodel.md MM8; renderables.md RN7.3, phase 1b-6): the
// property panel lists a kind's properties, the insert list the kinds a
// slot allows.

/// One property of a kind (a value stored in a child row of its type code).
class PropertyInfo {
  const PropertyInfo({
    required this.name,
    required this.typeCode,
    required this.javaType,
    this.multiValued = false,
    this.defaultValue,
    this.required = false,
    this.valueSet,
    this.enumValues,
    this.refersTo,
    this.askOnAdd = false,
  });

  factory PropertyInfo.fromJson(Map<String, dynamic> j) => PropertyInfo(
        name: j['name'] as String,
        typeCode: j['typeCode'] as String,
        javaType: j['javaType'] as String? ?? 'java.lang.String',
        multiValued: j['multiValued'] == true,
        defaultValue: j['default'] as String?,
        required: j['required'] == true,
        valueSet: j['valueSet'] as String?,
        enumValues: (j['enumValues'] as List?)?.map((e) => '$e').toList(),
        refersTo: j['refersTo'] as String?,
        askOnAdd: j['askOnAdd'] == true,
      );

  final String name;
  final String typeCode;
  final String javaType;
  final bool multiValued;
  final String? defaultValue;
  final bool required;

  /// A named set of values (`entityType`, `icon`); null: none.
  final String? valueSet;

  /// The names of an enum; null: not an enum.
  final List<String>? enumValues;

  /// The kind of code the value names (`form`, `provider`, `renderer`,
  /// `expression`; formDesigner.md DS3.6, D2-19): offered as a choice of
  /// the existing codes (`configChoices`); null: a plain value.
  final String? refersTo;

  /// Asked when the piece is added, and may be skipped (formDesigner.md
  /// DS4.1, D2-confirm 4: a Table's row form, a Tab's and a Step's label;
  /// one generic flag, rubber duck 11 C1).
  final bool askOnAdd;

  /// The value must be given (the descriptors' `required`; the designer's
  /// word, rubber duck 11 C2).
  bool get mandatory => required;

  bool get isBoolean => javaType == 'java.lang.Boolean' || javaType == 'boolean';

  /// Stored in the row's enum value (an enum or a value set), else in its code.
  bool get enumValued => enumValues != null || valueSet != null;
}

/// One relation of a kind: a single child (a slot, a layout, a rule) or a list.
class RelationInfo {
  const RelationInfo(
      {required this.name,
      this.multiple = false,
      this.ordered = false,
      this.allowedKinds = const [],
      this.typeCode,
      this.holds,
      this.actionTypes = const []});

  factory RelationInfo.fromJson(Map<String, dynamic> j) => RelationInfo(
        name: j['name'] as String,
        multiple: j['multiple'] == true,
        ordered: j['ordered'] == true,
        allowedKinds: [for (final k in (j['allowedKinds'] as List?) ?? const []) '$k'],
        typeCode: j['typeCode'] as String?,
        holds: j['holds'] as String?,
        actionTypes: [for (final t in (j['actionTypes'] as List?) ?? const []) '$t'],
      );

  /// What the pieces of this relation are (formDesigner.md DS3.8; phase
  /// D2a): `fields`, `actions`, `display`, `tabs`, `steps`; null: no rule
  /// (a layout, a rule, a list of values).
  final String? holds;

  /// For a relation that holds actions: the action types it runs (`ADD`).
  final List<String> actionTypes;

  final String name;
  final bool multiple;
  final bool ordered;
  final List<String> allowedKinds;

  /// A legacy relation's own type code (sort fields, table columns); null for the kinds' relations.
  final String? typeCode;
}

/// One kind.
class KindInfo {
  const KindInfo({required this.code, this.properties = const [], this.relations = const []});

  factory KindInfo.fromJson(Map<String, dynamic> j) => KindInfo(
        code: j['code'] as String,
        properties: [for (final p in (j['properties'] as List?) ?? const []) PropertyInfo.fromJson(Map<String, dynamic>.from(p as Map))],
        relations: [for (final r in (j['relations'] as List?) ?? const []) RelationInfo.fromJson(Map<String, dynamic>.from(r as Map))],
      );

  final String code;
  final List<PropertyInfo> properties;
  final List<RelationInfo> relations;

  RelationInfo? relation(String name) => relations.where((r) => r.name == name).firstOrNull;

  /// The kind's list of pieces (`children`); null for a leaf.
  RelationInfo? get childrenRelation => relations.where((r) => r.name == 'children' && r.typeCode == null).firstOrNull;
}

/// All kinds by code.
class ConfigKinds {
  ConfigKinds(Iterable<KindInfo> kinds) : byCode = {for (final k in kinds) k.code: k};

  factory ConfigKinds.fromJson(List<Map<String, dynamic>> json) => ConfigKinds(json.map(KindInfo.fromJson));

  final Map<String, KindInfo> byCode;

  KindInfo? kind(String? code) => code == null ? null : byCode[code];

  /// The kinds that stand in a `children` list: the pieces (Inputs and Tables included).
  late final Set<String> pieceKinds = {
    for (final k in byCode.values) ...?k.childrenRelation?.allowedKinds,
  };

  bool isPiece(String? kind) => kind != null && pieceKinds.contains(kind);

  /// The layout kinds (those a `layout` relation allows).
  late final Set<String> layoutKinds = {
    for (final k in byCode.values) ...?k.relation('layout')?.allowedKinds,
  };

  /// True for a slot kind: a kind of a single relation that holds pieces
  /// itself (GroupTitle, GroupContent, AlertContent, EachEmpty, FormContent …).
  bool isSlotKind(String kind) => kind != 'EntityRenderer' && !isPiece(kind) && this.kind(kind)?.childrenRelation != null;

  /// The relation of [parentKind] that holds rows of [childKind]; null: none.
  RelationInfo? relationFor(String? parentKind, String childKind) => kind(parentKind)
      ?.relations
      .where((r) => r.typeCode == null && r.allowedKinds.contains(childKind))
      .firstOrNull;
}

/// The words of the editor for a kind: an Input is stored as `DataFormElement`.
String kindLabel(String? kind) => switch (kind) {
      'DataFormElement' => 'Input',
      null => '',
      _ => kind,
    };

/// The groups of the insert list (mock-up mock-1b6, screen 2), in order.
const insertGroups = <(String, List<String>)>[
  ('Words', ['Field', 'Text', 'Literal', 'Range', 'OptionalGroup']),
  ('Display', ['Badge', 'Chip', 'StatusDot', 'Icon', 'Image', 'Separator']),
  ('Boxes', ['Box', 'Group', 'Alert', 'Each']),
  ('Reuse, code', ['Ref', 'Injectable']),
  ('Spacers', ['Stretch', 'Spacing']),
];

/// The form's input fields (renderables.md RN15.3): the first group of a form's insert list.
/// FormRef since phase 3-10 (one form inside another, renderables.md RN15.16 "3-10 built").
const formFieldKinds = ['DataFormElement', 'Table', 'FormRef'];

/// The buttons of a form (phase 3-7, the Action leaf): the second group.
const formButtonKinds = ['Action'];

/// The tabs of a form (phase 3-9): a Tabs where fields stand, a Tab only in a Tabs.
const formTabKinds = ['Tabs', 'Tab'];

/// The wizard of a form (phase 3-11, FD14 A): a Wizard only in a form's
/// content slot (alone there: the server refuses anything beside it), a Step
/// only in a Wizard.
const formWizardKinds = ['Wizard', 'Step'];

/// Kinds only a form draws: never offered in a renderer (the server refuses them there).
const formOnlyKinds = [...formFieldKinds, ...formButtonKinds, ...formTabKinds, ...formWizardKinds];

/// The heading of the kinds a form stores but does not draw yet (parley P128 A).
/// The group of the other pieces in a form's insert list (drawn in forms since phase 3-6).
const formPiecesGroup = 'Pieces';
