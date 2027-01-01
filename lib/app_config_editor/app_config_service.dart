import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:graphql/client.dart';
import '../models/app_config_node.dart';
import '../backend_url.dart';

class BindingCompletion {
  final String segment;
  final String javaType;
  final bool leaf;
  final String? suggestedElementType;
  final String? referencedEntityType;

  /// Asked for a form (formDesigner.md DS3.6): an Input of the form is
  /// bound to this path already (✓ in the designer's Fields tab).
  final bool bound;

  /// Asked for a form: the label a new Input gets (`foundedYear` →
  /// "Founded year", FD31 B).
  final String? suggestedLabel;

  /// Asked for a form (phase D2a, X17): an Input or a table of the form
  /// edits the value; a bound value without it is only shown.
  final bool edited;

  const BindingCompletion({
    required this.segment,
    required this.javaType,
    required this.leaf,
    this.suggestedElementType,
    this.referencedEntityType,
    this.bound = false,
    this.suggestedLabel,
    this.edited = false,
  });

  factory BindingCompletion.fromJson(Map<String, dynamic> json) {
    return BindingCompletion(
      segment: json['segment'] as String,
      javaType: json['javaType'] as String,
      leaf: json['leaf'] as bool,
      suggestedElementType: json['suggestedElementType'] as String?,
      referencedEntityType: json['referencedEntityType'] as String?,
      bound: json['bound'] as bool? ?? false,
      suggestedLabel: json['suggestedLabel'] as String?,
      edited: json['edited'] as bool? ?? false,
    );
  }
}

/// A many-to-one link of another entity type to a form's entity: a
/// candidate for a Table (formDesigner.md DS3.6, DS4.1; `ReverseLinkProposal`).
class ReverseLink {
  const ReverseLink({
    required this.suggestedCode,
    required this.entityType,
    required this.entityLabel,
    required this.linkField,
    this.forms = const [],
    this.suggestedForm,
    this.suggestedColumns = const [],
    this.bound = false,
    this.suggestedByRule = false,
  });

  factory ReverseLink.fromJson(Map<String, dynamic> j) => ReverseLink(
        suggestedCode: j['suggestedCode'] as String? ?? '',
        entityType: j['entityType'] as String? ?? '',
        entityLabel: j['entityLabel'] as String? ?? '',
        linkField: j['linkField'] as String? ?? '',
        forms: [for (final f in (j['forms'] as List?) ?? const []) '$f'],
        suggestedForm: j['suggestedForm'] as String?,
        suggestedColumns: [for (final c in (j['suggestedColumns'] as List?) ?? const []) '$c'],
        bound: j['bound'] as bool? ?? false,
        suggestedByRule: j['suggestedByRule'] as bool? ?? false,
      );

  /// The row form was picked by the fixed rule among two or more forms
  /// (FD45 A, phase D2a): the properties say "chosen for you".
  final bool suggestedByRule;

  /// The new Table's code (the plural of the entity, `addresses`).
  final String suggestedCode;
  final String entityType;
  final String entityLabel;

  /// The link on the row entity (`contact` of `Address.contact`).
  final String linkField;

  /// The forms of the row entity; [suggestedForm] the only one, else the
  /// one the fixed rule picks (FD45 A); null: none.
  final List<String> forms;
  final String? suggestedForm;
  final List<String> suggestedColumns;

  /// A Table of the form shows these rows already.
  final bool bound;
}

/// The fields of a form's entity for the designer's Fields tab
/// (`bindingProposals(formCode)`, formDesigner.md DS3.6).
class FormFieldProposals {
  const FormFieldProposals({required this.entityLabel, required this.completions, this.reverseLinks = const []});

  final String entityLabel;
  final List<BindingCompletion> completions;
  final List<ReverseLink> reverseLinks;
}

/// One use of a code in the configuration (`ConfigUse`, formDesigner.md
/// DS6.3): a reload entry of a piece (cleaned up with a delete), a form
/// use (menu entry, row form), a provider, renderer or expression use.
class ConfigUseInfo {
  const ConfigUseInfo({
    required this.code,
    required this.kind,
    this.typeCode,
    this.nodeId,
    this.holderId,
    this.holderCode,
    this.holderType,
    this.ownerId,
    this.ownerCode,
    this.ownerType,
    this.cleanedUp = false,
  });

  factory ConfigUseInfo.fromJson(Map<String, dynamic> j) => ConfigUseInfo(
        code: j['code'] as String? ?? '',
        kind: j['kind'] as String? ?? '',
        typeCode: j['typeCode'] as String?,
        nodeId: (j['nodeId'] as num?)?.toInt(),
        holderId: (j['holderId'] as num?)?.toInt(),
        holderCode: j['holderCode'] as String?,
        holderType: j['holderType'] as String?,
        ownerId: (j['ownerId'] as num?)?.toInt(),
        ownerCode: j['ownerCode'] as String?,
        ownerType: j['ownerType'] as String?,
        cleanedUp: j['cleanedUp'] as bool? ?? false,
      );

  final String code;

  /// FORM, PROVIDER, RENDERER, EXPRESSION or RELOAD.
  final String kind;
  final String? typeCode;
  final int? nodeId;
  final int? holderId;
  final String? holderCode;
  final String? holderType;
  final int? ownerId;
  final String? ownerCode;
  final String? ownerType;

  /// Removed together with a delete of the piece (a reload entry).
  final bool cleanedUp;

  /// "the Input firstName of contactForm" or "the menu entry contacts".
  String get where {
    final holder = holderCode == null ? '' : '${holderType == 'DataFormElement' ? 'Input' : holderType ?? ''} $holderCode'.trim();
    final owner = ownerCode == null ? '' : '${ownerType == 'DataForm' ? 'form' : ownerType ?? ''} $ownerCode'.trim();
    if (holder.isEmpty) return owner;
    if (owner.isEmpty || holderCode == ownerCode) return holder;
    return '$holder of $owner';
  }
}

/// A child inserted together with its parent in one change
/// (`InsertChildInput`, formDesigner.md DS6.2): a Table's columns.
class InsertChild {
  const InsertChild({required this.typeCode, required this.code, this.values = const [], this.children = const []});

  final String typeCode;
  final String code;
  final List<ChildValueInput> values;
  final List<InsertChild> children;

  Map<String, dynamic> toJson() => {
        'typeCode': typeCode,
        'code': code,
        'values': values.map((v) => v.toJson()).toList(),
        if (children.isNotEmpty) 'children': children.map((c) => c.toJson()).toList(),
      };
}

/// One stored record for the designer's record picker (`records`,
/// formDesigner.md DS3.5): its id and its label (by a renderer, else "#id").
class RecordOption {
  const RecordOption(this.id, this.label);

  final int id;
  final String label;
}

class EntityOption {
  final int id;
  final String label;

  const EntityOption({required this.id, required this.label});

  factory EntityOption.fromJson(Map<String, dynamic> json) {
    return EntityOption(
      id: (json['id'] as num).toInt(),
      label: json['label'] as String,
    );
  }
}

class ElementState {
  final bool visible;
  final List<EntityOption>? options;
  /// Current value of a read-only (dotted) element; meant only when
  /// [hasValue] (then null means "empty").
  final dynamic value;
  final bool hasValue;
  /// Result of the element's editability rule; null without a rule.
  final bool? editable;
  /// Text of the referenced record of a locked select (F8); no options then.
  final String? label;
  /// A locked select names a record that does not exist (any more).
  final bool missing;
  /// A select with too many candidates to list (F9): no options; the user
  /// types to search ([AppConfigService.fetchEntitySelectCandidates]);
  /// [label] is the current value's text, [totalCount] the number of all.
  final bool searchable;
  final int? totalCount;
  /// A display piece's render in context page (`{plain, filled}`, the
  /// transport shape of [RenderedView]); a container's title. Null when the
  /// piece is hidden or not a piece (renderables.md RN10, phase 3-6).
  final Map<String, dynamic>? filled;

  /// Another piece on the same value writes it for this record (formDesigner.md
  /// DS4.20, FD65 A; phase D2a): its code; null: this element writes itself.
  final String? writtenBy;

  const ElementState({required this.visible, this.options, this.value, this.hasValue = false, this.editable,
      this.label, this.missing = false, this.searchable = false, this.totalCount, this.filled, this.writtenBy});

  factory ElementState.fromJson(Map<String, dynamic> json) {
    return ElementState(
      visible: json['visible'] as bool? ?? true,
      value: json['value'],
      hasValue: json['hasValue'] as bool? ?? false,
      editable: json['editable'] as bool?,
      label: json['label'] as String?,
      missing: json['missing'] as bool? ?? false,
      searchable: json['searchable'] as bool? ?? false,
      totalCount: (json['totalCount'] as num?)?.toInt(),
      filled: json['filled'] is Map ? Map<String, dynamic>.from(json['filled'] as Map) : null,
      writtenBy: json['writtenBy'] as String?,
      options: json['options'] != null
          ? (json['options'] as List<dynamic>)
              .map((e) => EntityOption.fromJson(e as Map<String, dynamic>))
              .toList()
          : null,
    );
  }
}

/// The readable text of a failed request: the backend's messages, else
/// the transport error.
String _errorText(OperationException e) {
  if (e.graphqlErrors.isNotEmpty) {
    return e.graphqlErrors.map((g) => g.message).join('\n');
  }
  return 'Request failed: ${e.linkException ?? e}';
}

/// One single-value child for [AppConfigService.setChildValues].
class ChildValueInput {
  final String typeCode;
  final String? code;
  final String? enumValue;

  /// A text value; empty or null deletes the child.
  const ChildValueInput.text(this.typeCode, String? value)
      : code = value,
        enumValue = null;

  /// An enum value; empty or null deletes the child.
  const ChildValueInput.enumValue(this.typeCode, String? value, {this.code})
      : enumValue = value;

  Map<String, dynamic> toJson() => {
        'typeCode': typeCode,
        'code': (code == null || code!.isEmpty) && enumValue == null ? null : code,
        'enumValue': (enumValue == null || enumValue!.isEmpty) ? null : enumValue,
      };
}

/// One row of the rule tidy-up (DS4.3): the [piece], [what] goes or comes
/// ("rule isOrganisation", "reload kind") and, for a kept row, why.
class TidyRowInfo {
  final String piece;
  final String what;
  final String? reason;

  const TidyRowInfo({required this.piece, required this.what, this.reason});

  factory TidyRowInfo.fromJson(Map<String, dynamic> json) =>
      TidyRowInfo(piece: json['piece'] as String? ?? '', what: json['what'] as String? ?? '', reason: json['reason'] as String?);
}

/// The tidy-up the server proposes after a container got a rule (DS4.3,
/// FD52 A): the rows that go ([outRows]), come ([inRows]) and stay
/// ([kept], with their reasons); nothing to propose when both lists are empty.
class RuleTidyUpInfo {
  final String? rule;
  final List<TidyRowInfo> outRows;
  final List<TidyRowInfo> inRows;
  final List<TidyRowInfo> kept;
  final String? note;

  const RuleTidyUpInfo({this.rule, this.outRows = const [], this.inRows = const [], this.kept = const [], this.note});

  bool get proposes => outRows.isNotEmpty || inRows.isNotEmpty;

  factory RuleTidyUpInfo.fromJson(Map<String, dynamic> json) {
    List<TidyRowInfo> rows(Object? l) =>
        [for (final r in (l as List?) ?? const []) if (r is Map) TidyRowInfo.fromJson(r.cast<String, dynamic>())];
    return RuleTidyUpInfo(
        rule: json['rule'] as String?,
        outRows: rows(json['outRows']),
        inRows: rows(json['inRows']),
        kept: rows(json['kept']),
        note: json['note'] as String?);
  }
}

/// A problem in the stored configuration (`ConfigIssue` in the backend).
class ConfigIssueInfo {
  final String code;
  final String severity;
  final int? nodeId;
  final String message;

  const ConfigIssueInfo({required this.code, required this.severity, this.nodeId, required this.message});

  factory ConfigIssueInfo.fromJson(Map<String, dynamic> json) => ConfigIssueInfo(
        code: json['code'] as String,
        severity: json['severity'] as String,
        nodeId: (json['nodeId'] as num?)?.toInt(),
        message: json['message'] as String,
      );
}

/// An editor session (renderables.md RN7.3, formDesigner.md DS5.8; phase
/// 1b-6): an id made when the configuration editor opens, and the
/// configuration version of the last tree it saw.
class ConfigEditSession {
  ConfigEditSession({String? id, this.version}) : id = id ?? _newId();

  /// The session id; the server's session copy and undo log belong to it.
  final String id;

  /// The configuration version the next step is made on; null: not checked.
  String? version;

  // on the web an int is a JS number: 1 << 32 would be 0 there
  static final _random = Random();

  static String _newId() =>
      'cfg-${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}-${_random.nextInt(0x3fffffff).toRadixString(36)}';

  /// The GraphQL input `ConfigEditInput` of a step named [step].
  Map<String, dynamic> edit(String? step) => {
        'session': id,
        if (version != null) 'version': version,
        if (step != null) 'step': step,
      };
}

/// What happened to the last step.
enum ConfigStepState {
  /// Saved (and checked by the server).
  saved,

  /// Not saved: the configuration was changed elsewhere (FD25 A); reload.
  notSaved,

  /// Refused: it would break loading or a structure rule (FD22 A); nothing changed.
  refused,
}

/// The result of one step: its state, its name and the server's message.
class ConfigStepResult {
  const ConfigStepResult(this.state, {this.step, this.message});

  final ConfigStepState state;
  final String? step;
  final String? message;
}

/// A refused or failed configuration mutation; [conflict]: made on an older
/// configuration version (changed elsewhere).
class ConfigChangeException implements Exception {
  ConfigChangeException(this.message, {this.conflict = false});

  final String message;
  final bool conflict;

  @override
  String toString() => 'Exception: $message';
}

/// A session's copy time and the names of its undo steps (newest first)
/// and redo steps (next first), with their targets (FD35 A, phase D2a:
/// [undo] and [redo] in the same order).
class ConfigSessionInfo {
  const ConfigSessionInfo(
      {this.copyTakenAt, this.undoSteps = const [], this.redoSteps = const [], this.undo = const [], this.redo = const []});

  final String? copyTakenAt;
  final List<String> undoSteps;
  final List<String> redoSteps;
  final List<ConfigEditStepInfo> undo;
  final List<ConfigEditStepInfo> redo;
}

/// One step of the undo log with its target (`ConfigEditStep`, formDesigner.md
/// DS5.4; FD35 A): the form or renderer it changed and the pieces it touched.
class ConfigEditStepInfo {
  const ConfigEditStepInfo({required this.name, required this.targetKind, this.targetId, this.targetCode, this.nodeIds = const []});

  factory ConfigEditStepInfo.fromJson(Map<String, dynamic> j) => ConfigEditStepInfo(
        name: j['name'] as String? ?? '',
        targetKind: j['targetKind'] as String? ?? 'NONE',
        targetId: (j['targetId'] as num?)?.toInt(),
        targetCode: j['targetCode'] as String?,
        nodeIds: [for (final n in (j['nodeIds'] as List?) ?? const []) (n as num).toInt()],
      );

  final String name;

  /// `FORM`, `RENDERER` or `NONE` (a step outside forms and renderers).
  final String targetKind;
  final int? targetId;
  final String? targetCode;
  final List<int> nodeIds;
}

/// The answer of `recordsAStepWouldHurt` (formDesigner.md DS4.19; FD48 A,
/// FD49 A, FD60 A, FD66 A): the new visibility rules a step puts on fields,
/// those fields, and the stored records that would lose a value.
class StepHurtInfo {
  const StepHurtInfo(
      {this.rules = const [], this.fields = const [], this.count = 0, this.capped = false, this.exampleId, this.exampleLabel, this.exampleCount});

  factory StepHurtInfo.fromJson(Map<String, dynamic> j) => StepHurtInfo(
        rules: [for (final r in (j['rules'] as List?) ?? const []) '$r'],
        fields: [for (final f in (j['fields'] as List?) ?? const []) '$f'],
        count: (j['count'] as num?)?.toInt() ?? 0,
        capped: j['capped'] as bool? ?? false,
        exampleId: (j['exampleId'] as num?)?.toInt(),
        exampleLabel: j['exampleLabel'] as String?,
        exampleCount: (j['exampleCount'] as num?)?.toInt(),
      );

  final List<String> rules;
  final List<String> fields;
  final int count;
  final bool capped;
  final int? exampleId;
  final String? exampleLabel;

  /// The limit mode (formDesigner.md DS4.21, D4): the example's number of
  /// children; null in the visibility mode.
  final int? exampleCount;

  /// The step gives no field a new rule: nothing to ask.
  bool get none => rules.isEmpty;
}

/// What changing a Table to inline forms or back would do
/// (`configKindChange`, formDesigner.md DS4.17).
class KindChangeInfo {
  const KindChangeInfo({required this.allowed, this.reason, this.removes = const [], this.warnings = const []});

  factory KindChangeInfo.fromJson(Map<String, dynamic> j) => KindChangeInfo(
        allowed: j['allowed'] as bool? ?? false,
        reason: j['reason'] as String?,
        removes: [for (final r in (j['removes'] as List?) ?? const []) '$r'],
        warnings: [for (final w in (j['warnings'] as List?) ?? const []) '$w'],
      );

  final bool allowed;
  final String? reason;
  final List<String> removes;
  final List<String> warnings;
}

/// One choice of a property (`configChoiceList`, formDesigner.md DS4.9,
/// DS4.10, DS4.21; phase D4a): its [code], whether it is [offered] (a
/// greyed one is shown with its reason), the grey line of a form ([note])
/// or of a list or renderer ([hint]).
class ConfigChoice {
  const ConfigChoice({required this.code, this.offered = true, this.note, this.hint});

  factory ConfigChoice.fromJson(Map<String, dynamic> j) => ConfigChoice(
        code: j['code'] as String? ?? '',
        offered: j['offered'] as bool? ?? true,
        note: j['note'] as String?,
        hint: j['hint'] as String?,
      );

  final String code;
  final bool offered;
  final String? note;
  final String? hint;

  /// The grey line shown under the entry: the note or the hint.
  String? get grey => note ?? hint;

  /// The links a form choice names in its note ("link contact" → contact,
  /// "link employee or employer · …" → employee, employer).
  List<String> get links {
    final n = note;
    if (n == null || !n.startsWith('link ')) return const [];
    final first = n.substring(5).split(' · ').first;
    return [for (final l in first.split(' or ')) if (l.trim().isNotEmpty) l.trim()];
  }
}

/// One line of a paste plan per pasted piece (formDesigner.md DS4.12):
/// `FITS`, `MATCHED`, `RULE` (yellow), `MISSING`, `LINK`, `TWIN` (red).
class PasteLineInfo {
  const PasteLineInfo({required this.sourceCode, required this.code, required this.line, this.words});

  factory PasteLineInfo.fromJson(Map<String, dynamic> j) => PasteLineInfo(
        sourceCode: j['sourceCode'] as String? ?? '',
        code: j['code'] as String? ?? '',
        line: j['line'] as String? ?? 'FITS',
        words: j['words'] as String?,
      );

  final String sourceCode;

  /// The piece's code in the target form.
  final String code;
  final String line;
  final String? words;

  bool get red => const {'MISSING', 'LINK', 'TWIN'}.contains(line);
  bool get yellow => const {'MATCHED', 'RULE'}.contains(line);
}

/// What a paste would do (`configPastePlan`): refused with a [reason], or
/// the lines per piece and the reload entries it removes.
class PastePlanInfo {
  const PastePlanInfo({required this.allowed, this.reason, this.pieces = const [], this.removedReloads = const []});

  factory PastePlanInfo.fromJson(Map<String, dynamic> j) => PastePlanInfo(
        allowed: j['allowed'] as bool? ?? false,
        reason: j['reason'] as String?,
        pieces: [for (final p in (j['pieces'] as List?) ?? const []) if (p is Map) PasteLineInfo.fromJson(p.cast<String, dynamic>())],
        removedReloads: [for (final r in (j['removedReloads'] as List?) ?? const []) '$r'],
      );

  final bool allowed;
  final String? reason;
  final List<PasteLineInfo> pieces;
  final List<String> removedReloads;
}

/// One piece of a proposed wizard step (formDesigner.md DS4.22).
class WizardPieceInfo {
  const WizardPieceInfo({required this.id, required this.code, this.ticked = true, this.reason});

  factory WizardPieceInfo.fromJson(Map<String, dynamic> j) => WizardPieceInfo(
        id: (j['id'] as num?)?.toInt() ?? 0,
        code: j['code'] as String? ?? '',
        ticked: j['ticked'] as bool? ?? true,
        reason: j['reason'] as String?,
      );

  final int id;
  final String code;
  final bool ticked;
  final String? reason;
}

/// One proposed step of a new wizard.
class WizardStepInfo {
  const WizardStepInfo({this.label, this.code, this.ticked = true, this.reason, this.pieces = const []});

  factory WizardStepInfo.fromJson(Map<String, dynamic> j) => WizardStepInfo(
        label: j['label'] as String?,
        code: j['code'] as String?,
        ticked: j['ticked'] as bool? ?? true,
        reason: j['reason'] as String?,
        pieces: [for (final p in (j['pieces'] as List?) ?? const []) if (p is Map) WizardPieceInfo.fromJson(p.cast<String, dynamic>())],
      );

  final String? label;
  final String? code;
  final bool ticked;
  final String? reason;
  final List<WizardPieceInfo> pieces;
}

/// The proposal of "New wizard from this form" (`configWizardProposal`).
class WizardProposalInfo {
  const WizardProposalInfo({required this.code, this.label, this.steps = const [], this.leftOut = const []});

  factory WizardProposalInfo.fromJson(Map<String, dynamic> j) => WizardProposalInfo(
        code: j['code'] as String? ?? '',
        label: j['label'] as String?,
        steps: [for (final s in (j['steps'] as List?) ?? const []) if (s is Map) WizardStepInfo.fromJson(s.cast<String, dynamic>())],
        leftOut: [for (final r in (j['leftOut'] as List?) ?? const []) if (r is Map) TidyRowInfo.fromJson(r.cast<String, dynamic>())],
      );

  final String code;
  final String? label;
  final List<WizardStepInfo> steps;
  final List<TidyRowInfo> leftOut;
}

class BindingProposalResponse {
  final String entityLabel;
  final List<BindingCompletion> completions;

  const BindingProposalResponse({
    required this.entityLabel,
    required this.completions,
  });

  factory BindingProposalResponse.fromJson(Map<String, dynamic> json) {
    return BindingProposalResponse(
      entityLabel: json['entityLabel'] as String,
      completions: (json['completions'] as List<dynamic>)
          .map((e) => BindingCompletion.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

// ---------------------------------------------------------------------------
// GraphQL query fragments — define which fields to fetch
// ---------------------------------------------------------------------------

const _appConfigFields = r'''
  fragment AppConfigFields on AppConfig {
    id
    code
    version
    dataForms {
      id code entity label
      tree
    }
    entityProviders {
      id code entityType
      filterInjectableRef
      filterNodes { id parentId code type field operator value values expressionRef }
      sortFields { id code field direction }
    }
    entityRenderers { id code entityType hasTree tree }
    viewNodes { id parentId code type label entityProviderRef dataFormRef addFormRef allowAdd content tableColumns { id code key header entityRendererRef restrictByVisibleRows } }
    expressions { id code type baseClass expression description }
  }

  # Views and filter nodes come as flat lists with their parent's id
  # (library gap B3, appConfig.md AC1): GraphQL has no recursive queries,
  # so a nested query would stop at the levels written out. AppConfigNode
  # builds the trees of any depth (models/flat_tree.dart).
''';

class AppConfigService {
  /// The editor session of this service (renderables.md RN7.3,
  /// formDesigner.md DS5.8; phase 1b-6): when set, every configuration
  /// mutation carries it with the version of the last tree (an older one is
  /// refused, FD25 A), and the server keeps the session copy and its undo
  /// log. Null: mutations run as before (no version check, no log).
  ConfigEditSession? session;

  /// The name of the next mutation's step in the undo log ("move city up");
  /// taken by that mutation.
  String? nextStep;

  /// The result of the last mutation: saved, not saved (changed elsewhere)
  /// or refused, for the editor's save state.
  final ValueNotifier<ConfigStepResult?> lastStep = ValueNotifier(null);

  static final _defaultClient = GraphQLClient(
    link: HttpLink('$backendUrl/graphql'),
    cache: GraphQLCache(),
  );

  static GraphQLClient? _clientOverride;

  /// Set by widget tests to a client on a fake link; null in the app.
  /// Setting it also forgets the cached entity type names, so one test's
  /// answer does not leak into the next.
  static GraphQLClient? get clientOverride => _clientOverride;
  static set clientOverride(GraphQLClient? client) {
    _clientOverride = client;
    _entityTypeNames = null;
    _expressionImports = null;
    _configKinds = null;
  }

  static GraphQLClient get _client => _clientOverride ?? _defaultClient;

  /// The pending or finished request of [fetchEntityTypeNames]; null after
  /// a failure, so the next call asks again.
  static Future<List<String>>? _entityTypeNames;

  /// The pending or finished request of [fetchExpressionImports]; null after
  /// a failure, so the next call asks again.
  static Future<String>? _expressionImports;

  // ---------------------------------------------------------------------------
  // Read
  // ---------------------------------------------------------------------------

  Future<AppConfigNode?> fetchTree() async {
    final result = await _client.query(QueryOptions(
      document: gql('''
        query { appConfig { ...AppConfigFields } }
        $_appConfigFields
      '''),
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) {
      throw Exception('Failed to load AppConfig: ${result.exception}');
    }
    final tree = AppConfigNode.fromJson(result.data!['appConfig'] as Map<String, dynamic>);
    session?.version = tree.configVersion;
    return tree;
  }

  // ---------------------------------------------------------------------------
  // Mutations – all return the updated tree on success
  // ---------------------------------------------------------------------------

  Future<AppConfigNode?> _mutateWithVars(String mutation, Map<String, dynamic> variables) async {
    final session = this.session;
    final step = nextStep;
    nextStep = null;
    final vars = Map<String, dynamic>.of(variables);
    if (session != null && mutation.contains(r'$edit')) vars['edit'] = session.edit(step);
    final result = await _client.mutate(MutationOptions(
      document: gql('''
        $mutation
        $_appConfigFields
      '''),
      variables: vars,
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) {
      final e = result.exception!;
      final conflict = e.graphqlErrors.any((g) => g.extensions?['reason'] == 'VERSION_CONFLICT');
      final message = _errorText(e);
      lastStep.value = ConfigStepResult(
          conflict ? ConfigStepState.notSaved : ConfigStepState.refused, step: step, message: message);
      throw ConfigChangeException(message, conflict: conflict);
    }
    final data = result.data!;
    for (final value in data.values) {
      if (value is Map<String, dynamic> && value.containsKey('code')) {
        final tree = AppConfigNode.fromJson(value);
        if (session != null && tree.configVersion != null) session.version = tree.configVersion;
        lastStep.value = ConfigStepResult(ConfigStepState.saved, step: step);
        return tree;
      }
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // The tree editor and its safety net (renderables.md RN7.3, formDesigner.md
  // DS5.3-DS5.5, DS6.2; phase 1b-6)
  // ---------------------------------------------------------------------------

  /// Inserts a node of [typeCode] with [code] under [parentId] (into its slot
  /// [slot] when given, created when missing) at [position] among the
  /// pieces there (from 0; null: the end), with its [values]. One step.
  Future<AppConfigNode?> insertNode({
    required int parentId,
    String? slot,
    required String typeCode,
    required String code,
    int? position,
    List<ChildValueInput> values = const [],
    List<InsertChild> children = const [],
  }) {
    return _mutateWithVars(
      r'''
        mutation InsertNode($input: InsertNodeInput!, $edit: ConfigEditInput) {
          insertConfigNode(input: $input, edit: $edit) { ...AppConfigFields }
        }
      ''',
      {
        'input': {
          'parentId': parentId,
          if (slot != null) 'slot': slot,
          'typeCode': typeCode,
          'code': code,
          if (position != null) 'position': position,
          'values': values.map((v) => v.toJson()).toList(),
          if (children.isNotEmpty) 'children': children.map((c) => c.toJson()).toList(),
        },
      },
    );
  }

  /// Moves piece [id] under [parentId] at [position] (from 0; null: the end).
  /// One step; the server renumbers the siblings.
  Future<AppConfigNode?> moveNode(int id, {required int parentId, int? position}) {
    return _mutateWithVars(
      r'''
        mutation MoveNode($id: Int!, $parentId: Int!, $position: Int, $edit: ConfigEditInput) {
          moveConfigNode(id: $id, parentId: $parentId, position: $position, edit: $edit) { ...AppConfigFields }
        }
      ''',
      {'id': id, 'parentId': parentId, if (position != null) 'position': position},
    );
  }

  /// Undoes the session's newest step (the server's undo log, FD24 A).
  /// Moves the pieces [ids] under [parentId] (into its slot [slot] when
  /// given, created when missing; formDesigner.md DS4.2, phase D2a) at
  /// [position] (among the pieces there without them; null: the end), in
  /// their order. One step.
  Future<AppConfigNode?> moveNodes(List<int> ids, {required int parentId, String? slot, int? position}) {
    return _mutateWithVars(
      r'''
        mutation MoveNodes($ids: [Int!]!, $parentId: Int!, $slot: String, $position: Int, $edit: ConfigEditInput) {
          moveConfigNodes(ids: $ids, parentId: $parentId, slot: $slot, position: $position, edit: $edit) { ...AppConfigFields }
        }
      ''',
      {'ids': ids, 'parentId': parentId, if (slot != null) 'slot': slot, if (position != null) 'position': position},
    );
  }

  // ---------------------------------------------------------------------------
  // D3 (formDesigner.md DS4.3, DS4.6, DS4.13; phase D3b, the calls of RD3A)
  // ---------------------------------------------------------------------------

  /// Deletes the pieces [ids] in one step ("delete 3 pieces").
  Future<AppConfigNode?> deleteNodes(List<int> ids) {
    return _mutateWithVars(
      r'''
        mutation DeleteNodes($ids: [Int!]!, $edit: ConfigEditInput) {
          deleteConfigNodes(ids: $ids, edit: $edit) { ...AppConfigFields }
        }
      ''',
      {'ids': ids},
    );
  }

  /// Sets [values] (by property name: `editable`, `mandatory`) on the
  /// pieces [ids] in one step.
  Future<AppConfigNode?> setNodesValues(List<int> ids, List<ChildValueInput> values) {
    return _mutateWithVars(
      r'''
        mutation SetNodesValues($ids: [Int!]!, $values: [ChildValueInput!]!, $edit: ConfigEditInput) {
          setConfigNodesValues(ids: $ids, values: $values, edit: $edit) { ...AppConfigFields }
        }
      ''',
      {'ids': ids, 'values': [for (final v in values) v.toJson()]},
    );
  }

  /// Wraps the sibling pieces [ids] in a new container of [kind] (`Group`,
  /// `Box`, `Grid`, `Tabs`) coded [code], with [values] by name (`title`,
  /// `columns`, `label`); one step.
  Future<AppConfigNode?> wrapNodes(List<int> ids, {required String kind, required String code, List<ChildValueInput> values = const []}) {
    return _mutateWithVars(
      r'''
        mutation WrapNodes($ids: [Int!]!, $kind: String!, $code: String!, $values: [ChildValueInput!], $edit: ConfigEditInput) {
          wrapConfigNodes(ids: $ids, kind: $kind, code: $code, values: $values, edit: $edit) { ...AppConfigFields }
        }
      ''',
      {'ids': ids, 'kind': kind, 'code': code, 'values': [for (final v in values) v.toJson()]},
    );
  }

  /// Unwraps container [id] (Group, Box, Tabs, Wizard); [keepRule] writes
  /// its rule on every piece without one (the server's default); one step.
  Future<AppConfigNode?> unwrapNode(int id, {bool keepRule = true}) {
    return _mutateWithVars(
      r'''
        mutation UnwrapNode($id: Int!, $keepRule: Boolean, $edit: ConfigEditInput) {
          unwrapConfigNode(id: $id, keepRule: $keepRule, edit: $edit) { ...AppConfigFields }
        }
      ''',
      {'id': id, 'keepRule': keepRule},
    );
  }

  /// Sets the layout of [ownerId] (slot null for a Box, `content` for a
  /// Group, Tab, Step or Form) to [kind] with [values] by property name.
  Future<AppConfigNode?> setLayout(int ownerId, {String? slot, required String kind, List<ChildValueInput> values = const []}) {
    return _mutateWithVars(
      r'''
        mutation SetLayout($ownerId: Int!, $slot: String, $kind: String!, $values: [ChildValueInput!], $edit: ConfigEditInput) {
          setConfigLayout(ownerId: $ownerId, slot: $slot, kind: $kind, values: $values, edit: $edit) { ...AppConfigFields }
        }
      ''',
      {'ownerId': ownerId, if (slot != null) 'slot': slot, 'kind': kind, 'values': [for (final v in values) v.toJson()]},
    );
  }

  /// Sets the layout hints of piece [id] (`stretch`, `columnSpan`, …); an
  /// empty value removes one.
  Future<AppConfigNode?> setNodeHints(int id, List<ChildValueInput> values) {
    return _mutateWithVars(
      r'''
        mutation SetNodeHints($id: Int!, $values: [ChildValueInput!]!, $edit: ConfigEditInput) {
          setConfigNodeHints(id: $id, values: $values, edit: $edit) { ...AppConfigFields }
        }
      ''',
      {'id': id, 'values': [for (final v in values) v.toJson()]},
    );
  }

  /// What the tidy-up proposes for container [containerId] and its rule
  /// (DS4.3, FD52 A).
  Future<RuleTidyUpInfo> fetchRuleTidyUp(int containerId) async {
    final result = await _client.query(QueryOptions(
      document: gql(r'''
        query RuleTidyUp($containerId: Int!) {
          configRuleTidyUp(containerId: $containerId) {
            rule note
            outRows { piece what reason }
            inRows { piece what reason }
            kept { piece what reason }
          }
        }
      '''),
      variables: {'containerId': containerId},
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) throw Exception('${result.exception}');
    return RuleTidyUpInfo.fromJson((result.data!['configRuleTidyUp'] as Map).cast<String, dynamic>());
  }

  /// Applies the tidy-up of container [containerId] (recomputed on the server); one step.
  Future<AppConfigNode?> applyRuleTidyUp(int containerId) {
    return _mutateWithVars(
      r'''
        mutation ApplyRuleTidyUp($containerId: Int!, $edit: ConfigEditInput) {
          applyConfigRuleTidyUp(containerId: $containerId, edit: $edit) { ...AppConfigFields }
        }
      ''',
      {'containerId': containerId},
    );
  }

  /// Changes Table [id] to inline forms (kind `FormRef`) or back (`Table`),
  /// one step (formDesigner.md DS4.17); the new row has a new id.
  Future<AppConfigNode?> changeKind(int id, String kind) {
    return _mutateWithVars(
      r'''
        mutation ChangeKind($id: Int!, $kind: String!, $edit: ConfigEditInput) {
          changeConfigNodeKind(id: $id, kind: $kind, edit: $edit) { ...AppConfigFields }
        }
      ''',
      {'id': id, 'kind': kind},
    );
  }

  /// What [changeKind] would do, without a write.
  Future<KindChangeInfo> fetchKindChange(int id, String kind) async {
    final result = await _client.query(QueryOptions(
      document: gql(r'''
        query KindChange($id: Int!, $kind: String!) {
          configKindChange(id: $id, kind: $kind) { allowed reason removes warnings }
        }
      '''),
      variables: {'id': id, 'kind': kind},
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) throw Exception(_errorText(result.exception!));
    return KindChangeInfo.fromJson((result.data?['configKindChange'] as Map? ?? const {}).cast<String, dynamic>());
  }

  /// The stored records a step would hurt (formDesigner.md DS4.19): the
  /// pieces [nodeIds] moved or the [bindings] of a piece being added into
  /// ([parentId], [slot]), or container [containerId] with a new rule.
  Future<StepHurtInfo> fetchStepHurt({
    required String formCode,
    List<int>? nodeIds,
    List<String>? bindings,
    int? parentId,
    String? slot,
    int? containerId,
    String? expressionRef,
    String? path,
    bool? not,
    int? formRefId,
    int? min,
    int? max,
  }) async {
    final result = await _client.query(QueryOptions(
      document: gql(r'''
        query StepHurt($input: StepHurtInput!) {
          recordsAStepWouldHurt(input: $input) { rules fields count capped exampleId exampleLabel exampleCount }
        }
      '''),
      variables: {
        'input': {
          'formCode': formCode,
          if (nodeIds != null) 'nodeIds': nodeIds,
          if (bindings != null) 'bindings': bindings,
          if (parentId != null) 'parentId': parentId,
          if (slot != null) 'slot': slot,
          if (containerId != null) 'containerId': containerId,
          if (expressionRef != null) 'expressionRef': expressionRef,
          if (path != null) 'path': path,
          if (not != null) 'not': not,
          if (formRefId != null) 'formRefId': formRefId,
          if (min != null) 'min': min,
          if (max != null) 'max': max,
        },
      },
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) throw Exception(_errorText(result.exception!));
    return StepHurtInfo.fromJson((result.data?['recordsAStepWouldHurt'] as Map? ?? const {}).cast<String, dynamic>());
  }

  /// The codes a property naming a [refersTo] (`form`, `provider`,
  /// `renderer`, `expression`) may take (formDesigner.md DS3.6, D2-19).
  Future<List<String>> fetchChoices(String refersTo, {int? ownerId}) async {
    final result = await _client.query(QueryOptions(
      document: gql(r'''
        query ConfigChoices($refersTo: String!, $ownerId: Int) {
          configChoices(refersTo: $refersTo, ownerId: $ownerId)
        }
      '''),
      variables: {'refersTo': refersTo, if (ownerId != null) 'ownerId': ownerId},
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) throw Exception(_errorText(result.exception!));
    return [for (final c in (result.data?['configChoices'] as List?) ?? const []) '$c'];
  }

  // ---------------------------------------------------------------------------
  // D4 (formDesigner.md DS4.9–DS4.12, DS4.21, DS4.22; phase D4b, the calls
  // of RD4A)
  // ---------------------------------------------------------------------------

  /// The choices of property [property] of a piece of [kind] standing in
  /// form [formId] (`FormRef.form`, `Table.dataFormRef`, `Wizard.afterFinish`,
  /// `DataFormElement.entityProviderRef` / `entityRendererRef`); [pieceId]
  /// the piece (null while adding), [binding] the field of an Input being added.
  Future<List<ConfigChoice>> fetchChoiceList(String kind, String property,
      {required int formId, int? pieceId, String? binding}) async {
    final result = await _client.query(QueryOptions(
      document: gql(r'''
        query ChoiceList($kind: String!, $property: String!, $formId: Int!, $pieceId: Int, $binding: String) {
          configChoiceList(kind: $kind, property: $property, formId: $formId, pieceId: $pieceId, binding: $binding) {
            code offered note hint
          }
        }
      '''),
      variables: {
        'kind': kind,
        'property': property,
        'formId': formId,
        if (pieceId != null) 'pieceId': pieceId,
        if (binding != null) 'binding': binding,
      },
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) throw Exception(_errorText(result.exception!));
    return [
      for (final c in (result.data?['configChoiceList'] as List?) ?? const [])
        if (c is Map) ConfigChoice.fromJson(c.cast<String, dynamic>()),
    ];
  }

  /// What pasting the pieces [ids] into ([parentId], [slot]) at [position]
  /// would do, without a write (DS4.12).
  Future<PastePlanInfo> fetchPastePlan(List<int> ids, {required int parentId, String? slot, int? position}) async {
    final result = await _client.query(QueryOptions(
      document: gql(r'''
        query PastePlan($ids: [Int!]!, $parentId: Int!, $slot: String, $position: Int) {
          configPastePlan(ids: $ids, parentId: $parentId, slot: $slot, position: $position) {
            allowed reason removedReloads
            pieces { sourceCode code line words }
          }
        }
      '''),
      variables: {'ids': ids, 'parentId': parentId, if (slot != null) 'slot': slot, if (position != null) 'position': position},
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) throw Exception(_errorText(result.exception!));
    return PastePlanInfo.fromJson((result.data?['configPastePlan'] as Map? ?? const {}).cast<String, dynamic>());
  }

  /// Pastes copies of the pieces [ids] into ([parentId], [slot]) at
  /// [position] (null: the end); one step, all or nothing.
  Future<AppConfigNode?> pasteNodes(List<int> ids, {required int parentId, String? slot, int? position}) {
    return _mutateWithVars(
      r'''
        mutation Paste($ids: [Int!]!, $parentId: Int!, $slot: String, $position: Int, $edit: ConfigEditInput) {
          pasteConfigNodes(ids: $ids, parentId: $parentId, slot: $slot, position: $position, edit: $edit) { ...AppConfigFields }
        }
      ''',
      {'ids': ids, 'parentId': parentId, if (slot != null) 'slot': slot, if (position != null) 'position': position},
    );
  }

  /// Copies the form a use row [useRowId] opens as [newCode] (null: the
  /// smallest free number) and points only that row at the copy (DS4.11).
  Future<AppConfigNode?> duplicateFormForPlace(int useRowId, {String? newCode}) {
    return _mutateWithVars(
      r'''
        mutation DuplicateFormForPlace($useRowId: Int!, $newCode: String, $edit: ConfigEditInput) {
          duplicateFormForPlace(useRowId: $useRowId, newCode: $newCode, edit: $edit) { ...AppConfigFields }
        }
      ''',
      {'useRowId': useRowId, if (newCode != null) 'newCode': newCode},
    );
  }

  /// Creates the list and / or renderer Input [inputId] lacks and sets
  /// them (DS4.9, "Create list …"); one step.
  Future<AppConfigNode?> createListFor(int inputId) {
    return _mutateWithVars(
      r'''
        mutation CreateListFor($inputId: Int!, $edit: ConfigEditInput) {
          createListFor(inputId: $inputId, edit: $edit) { ...AppConfigFields }
        }
      ''',
      {'inputId': inputId},
    );
  }

  /// The steps "New wizard from this form" proposes for form [formId] (DS4.22).
  Future<WizardProposalInfo> fetchWizardProposal(int formId) async {
    final result = await _client.query(QueryOptions(
      document: gql(r'''
        query WizardProposal($formId: Int!) {
          configWizardProposal(formId: $formId) {
            code label
            steps { label code ticked reason pieces { id code ticked reason } }
            leftOut { piece what reason }
          }
        }
      '''),
      variables: {'formId': formId},
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) throw Exception(_errorText(result.exception!));
    return WizardProposalInfo.fromJson((result.data?['configWizardProposal'] as Map? ?? const {}).cast<String, dynamic>());
  }

  /// A new wizard form [code] from form [formId] with [steps] (label, the
  /// proposal's piece ids); one step.
  Future<AppConfigNode?> newWizardFromForm(int formId,
      {required String code, String? label, required List<({String? label, List<int> ids})> steps}) {
    return _mutateWithVars(
      r'''
        mutation NewWizardFromForm($formId: Int!, $code: String!, $label: String, $steps: [WizardStepInput!]!, $edit: ConfigEditInput) {
          newWizardFromForm(formId: $formId, code: $code, label: $label, steps: $steps, edit: $edit) { ...AppConfigFields }
        }
      ''',
      {
        'formId': formId,
        'code': code,
        if (label != null) 'label': label,
        'steps': [
          for (final s in steps) {if (s.label != null) 'label': s.label, 'ids': s.ids},
        ],
      },
    );
  }

  Future<AppConfigNode?> undo() => _mutateWithVars(
        r'''
          mutation UndoEdit($edit: ConfigEditInput!) {
            undoConfigEdit(edit: $edit) { ...AppConfigFields }
          }
        ''',
        const {},
      );

  /// Redoes the session's next undone step.
  Future<AppConfigNode?> redo() => _mutateWithVars(
        r'''
          mutation RedoEdit($edit: ConfigEditInput!) {
            redoConfigEdit(edit: $edit) { ...AppConfigFields }
          }
        ''',
        const {},
      );

  /// Puts the configuration back to the session's copy, all or nothing (FD23 A).
  Future<AppConfigNode?> restoreSession() => _mutateWithVars(
        r'''
          mutation RestoreSession($edit: ConfigEditInput!) {
            restoreConfigEditSession(edit: $edit) { ...AppConfigFields }
          }
        ''',
        const {},
      );

  /// The editor is closed: the session's undo log ends (a failure is ignored).
  Future<void> endSession() async {
    final session = this.session;
    if (session == null) return;
    try {
      await _client.mutate(MutationOptions(
        document: gql(r'''
          mutation EndSession($session: String!) { endConfigEditSession(session: $session) }
        '''),
        variables: {'session': session.id},
        fetchPolicy: FetchPolicy.noCache,
      ));
    } catch (_) {
      // the server drops idle sessions by itself
    }
  }

  /// The session's copy time and the names of its undo and redo steps.
  Future<ConfigSessionInfo> fetchSession() async {
    final session = this.session;
    if (session == null) return const ConfigSessionInfo();
    final result = await _client.query(QueryOptions(
      document: gql(r'''
        query EditSession($session: String!) {
          configEditSession(session: $session) {
            copyTakenAt undoSteps redoSteps
            undo { name targetKind targetId targetCode nodeIds }
            redo { name targetKind targetId targetCode nodeIds }
          }
        }
      '''),
      variables: {'session': session.id},
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) throw Exception(_errorText(result.exception!));
    final m = result.data?['configEditSession'] as Map<String, dynamic>? ?? const {};
    return ConfigSessionInfo(
      copyTakenAt: m['copyTakenAt'] as String?,
      undoSteps: [for (final s in (m['undoSteps'] as List?) ?? const []) '$s'],
      redoSteps: [for (final s in (m['redoSteps'] as List?) ?? const []) '$s'],
      undo: [for (final s in (m['undo'] as List?) ?? const []) ConfigEditStepInfo.fromJson((s as Map).cast<String, dynamic>())],
      redo: [for (final s in (m['redo'] as List?) ?? const []) ConfigEditStepInfo.fromJson((s as Map).cast<String, dynamic>())],
    );
  }

  /// The descriptors of the configured kinds (`configKinds`, metamodel.md
  /// MM8): the property panel and the insert list are made from them.
  /// Asked once per app run; a failed request is not kept.
  Future<List<Map<String, dynamic>>> fetchConfigKinds() {
    final pending = _configKinds ??= _loadConfigKinds();
    pending.catchError((Object _) {
      if (identical(_configKinds, pending)) _configKinds = null;
      return const <Map<String, dynamic>>[];
    });
    return pending;
  }

  static Future<List<Map<String, dynamic>>>? _configKinds;

  static Future<List<Map<String, dynamic>>> _loadConfigKinds() async {
    final result = await _client.query(QueryOptions(
      document: gql(r'query ConfigKinds { configKinds }'),
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) throw Exception(_errorText(result.exception!));
    final kinds = result.data?['configKinds'];
    if (kinds is! List) throw Exception('No kind descriptions in the answer');
    return [for (final k in kinds) if (k is Map) Map<String, dynamic>.from(k)];
  }

  /// Sets single-value children of node [id] in one change: each entry
  /// `typeCode → value` updates, creates or (null / empty value) deletes
  /// that child; enum children take `enumValue`. A type path
  /// `VisibilityRule/VisibilityExpressionRef` reaches a child's child.
  /// [code] renames the node. See `AppConfigMutationService.setChildValues`.
  Future<AppConfigNode?> setChildValues(int id,
      {String? code, required List<ChildValueInput> values}) {
    return _mutateWithVars(
      r'''
        mutation SetChildValues($input: SetChildValuesInput!, $edit: ConfigEditInput) {
          setAppConfigChildValues(input: $input, edit: $edit) { ...AppConfigFields }
        }
      ''',
      {
        'input': {
          'id': id,
          if (code != null) 'code': code,
          'values': values.map((v) => v.toJson()).toList(),
        },
      },
    );
  }

  /// Problems and warnings of the live configuration (Admin tab).
  /// The application's entity type names, alphabetical (backend
  /// `EntityTypeRegistry`), for the editor's entity drop-downs. Asked once
  /// per app run and shared by all panels; a failed request is not kept.
  Future<List<String>> fetchEntityTypeNames() {
    final pending = _entityTypeNames ??= _loadEntityTypeNames();
    pending.catchError((Object _) {
      if (identical(_entityTypeNames, pending)) _entityTypeNames = null;
      return const <String>[];
    });
    return pending;
  }

  static Future<List<String>> _loadEntityTypeNames() async {
    final result = await _client.query(QueryOptions(
      document: gql('query EntityTypeNames { entityTypeNames }'),
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) {
      throw Exception(_errorText(result.exception!));
    }
    final names = result.data?['entityTypeNames'] as List<dynamic>?;
    if (names == null) {
      throw Exception('No entity type names in the answer');
    }
    return names.cast<String>();
  }

  /// The import lines every expression is compiled with (backend
  /// `InjectableSourceBuilder`, incl. the application's model package); the
  /// expression editor shows them above the code. Asked once per app run; a
  /// failed request is not kept.
  Future<String> fetchExpressionImports() {
    final pending = _expressionImports ??= _loadExpressionImports();
    pending.catchError((Object _) {
      if (identical(_expressionImports, pending)) _expressionImports = null;
      return '';
    });
    return pending;
  }

  static Future<String> _loadExpressionImports() async {
    final result = await _client.query(QueryOptions(
      document: gql('query ExpressionImports { expressionImports }'),
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) {
      throw Exception(_errorText(result.exception!));
    }
    final imports = result.data?['expressionImports'] as String?;
    if (imports == null) {
      throw Exception('No expression imports in the answer');
    }
    return imports;
  }

  Future<List<ConfigIssueInfo>> fetchConfigIssues() async {
    final result = await _client.query(QueryOptions(
      document: gql(r'''
        query ConfigIssues { configIssues { code severity nodeId message } }
      '''),
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) throw Exception(_errorText(result.exception!));
    return ((result.data!['configIssues'] as List<dynamic>?) ?? [])
        .map((e) => ConfigIssueInfo.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<AppConfigNode?> addNode({
    required int? parentObjectId,
    required String typeCode,
    required String code,
    String? enumValue,
  }) async {
    return _mutateWithVars(
      r'''
        mutation AddNode($input: AddNodeInput!, $edit: ConfigEditInput) {
          addAppConfigNode(input: $input, edit: $edit) { ...AppConfigFields }
        }
      ''',
      {
        'input': {
          'parentObjectId': parentObjectId,
          'typeCode': typeCode,
          'code': code,
          if (enumValue != null) 'enumValue': enumValue,
        },
      },
    );
  }

  Future<AppConfigNode?> deleteNode(int id) async {
    return _mutateWithVars(
      r'''
        mutation DeleteNode($id: Int!, $edit: ConfigEditInput) {
          deleteAppConfigNode(id: $id, edit: $edit) { ...AppConfigFields }
        }
      ''',
      {'id': id},
    );
  }

  /// Copies piece [id] beside itself as [newCode]; without a code the
  /// server takes the smallest free number (`capacity2`; Duplicate, FD75 A).
  Future<AppConfigNode?> copyNode(int id, [String? newCode]) async {
    return _mutateWithVars(
      r'''
        mutation CopyNode($id: Int!, $newCode: String, $edit: ConfigEditInput) {
          copyAppConfigNode(id: $id, newCode: $newCode, edit: $edit) { ...AppConfigFields }
        }
      ''',
      {'id': id, if (newCode != null) 'newCode': newCode},
    );
  }

  Future<AppConfigNode?> updateNode(int id,
      {String? code, String? enumValue}) async {
    return _mutateWithVars(
      r'''
        mutation UpdateNode($id: Int!, $input: UpdateNodeInput!, $edit: ConfigEditInput) {
          updateAppConfigNode(id: $id, input: $input, edit: $edit) { ...AppConfigFields }
        }
      ''',
      {
        'id': id,
        'input': {
          if (code != null) 'code': code,
          if (enumValue != null) 'enumValue': enumValue,
        },
      },
    );
  }

  Future<AppConfigNode?> updateDataForm({
    required int formId,
    required String formCode,
    required int? entityNodeId,
    String? newCode,
    String? newEntityValue,
  }) async {
    return _mutateWithVars(
      r'''
        mutation UpdateForm($input: UpdateDataFormInput!, $edit: ConfigEditInput) {
          updateDataForm(input: $input, edit: $edit) { ...AppConfigFields }
        }
      ''',
      {
        'input': {
          'formId': formId,
          if (newCode != null) 'code': newCode,
          if (newEntityValue != null) 'entity': newEntityValue,
        },
      },
    );
  }

  Future<AppConfigNode?> updateDataFormElement({
    required int elementId,
    required String elementCode,
    required int? typeNodeId,
    String? newCode,
    String? newTypeValue,
  }) async {
    return _mutateWithVars(
      r'''
        mutation UpdateElement($input: UpdateDataFormElementFullInput!, $edit: ConfigEditInput) {
          updateDataFormElementFull(input: $input, edit: $edit) { ...AppConfigFields }
        }
      ''',
      {
        'input': {
          'elementId': elementId,
          if (newCode != null) 'code': newCode,
          if (newTypeValue != null) 'type': newTypeValue,
        },
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Data Binding
  // ---------------------------------------------------------------------------

  Future<BindingProposalResponse> fetchBindingProposals(
      String entityType, {String prefix = ''}) async {
    final result = await _client.query(QueryOptions(
      document: gql(r'''
        query BindingProposals($entityType: String!, $prefix: String) {
          bindingProposals(entityType: $entityType, prefix: $prefix) {
            entityLabel
            completions { segment javaType leaf suggestedElementType referencedEntityType }
          }
        }
      '''),
      variables: {'entityType': entityType, 'prefix': prefix},
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) {
      throw Exception('Failed to fetch binding proposals: ${result.exception}');
    }
    return BindingProposalResponse.fromJson(
        result.data!['bindingProposals'] as Map<String, dynamic>);
  }

  /// The fields of form [formCode]'s entity below [prefix] with `bound`
  /// and `suggestedLabel`, and (at the top, no prefix) the reverse links
  /// (formDesigner.md DS3.6; the designer's Fields tab).
  Future<FormFieldProposals> fetchFormFields(String formCode, {String prefix = ''}) async {
    final result = await _client.query(QueryOptions(
      document: gql(r'''
        query FormBindingProposals($formCode: String, $prefix: String) {
          bindingProposals(formCode: $formCode, prefix: $prefix) {
            entityLabel
            completions { segment javaType leaf suggestedElementType referencedEntityType bound suggestedLabel edited }
            reverseLinks { suggestedCode entityType entityLabel linkField forms suggestedForm suggestedColumns bound suggestedByRule }
          }
        }
      '''),
      variables: {'formCode': formCode, 'prefix': prefix},
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) throw Exception(_errorText(result.exception!));
    final m = result.data?['bindingProposals'] as Map<String, dynamic>? ?? const {};
    return FormFieldProposals(
      entityLabel: m['entityLabel'] as String? ?? '',
      completions: [
        for (final c in (m['completions'] as List?) ?? const []) BindingCompletion.fromJson((c as Map).cast<String, dynamic>()),
      ],
      reverseLinks: [
        for (final r in (m['reverseLinks'] as List?) ?? const []) ReverseLink.fromJson((r as Map).cast<String, dynamic>()),
      ],
    );
  }

  /// Who uses [code] (formDesigner.md DS6.3, DS4.4): with [formId] the
  /// reload entries naming that piece of the form (cleaned up with a
  /// delete); without it the uses of a form's, provider's, renderer's or
  /// expression's code.
  Future<List<ConfigUseInfo>> fetchConfigUses(String code, {int? formId}) async {
    final result = await _client.query(QueryOptions(
      document: gql(r'''
        query ConfigUses($code: String!, $formId: Int) {
          configUses(code: $code, formId: $formId) {
            code kind typeCode nodeId holderId holderCode holderType ownerId ownerCode ownerType cleanedUp
          }
        }
      '''),
      variables: {'code': code, if (formId != null) 'formId': formId},
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) throw Exception(_errorText(result.exception!));
    return [
      for (final u in (result.data?['configUses'] as List?) ?? const []) ConfigUseInfo.fromJson((u as Map).cast<String, dynamic>()),
    ];
  }

  /// The stored records of [entityType] for the designer's record picker
  /// (formDesigner.md DS3.5), each labelled by a renderer of the entity,
  /// else "#id"; narrowed by [search].
  Future<List<RecordOption>> fetchRecords(String entityType, {String? search, int? size}) async {
    final result = await _client.query(QueryOptions(
      document: gql(r'''
        query Records($entityType: String!, $search: String, $size: Int) {
          records(entityType: $entityType, search: $search, size: $size) { totalCount items { id label } }
        }
      '''),
      variables: {
        'entityType': entityType,
        if (search != null && search.isNotEmpty) 'search': search,
        if (size != null) 'size': size,
      },
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) throw Exception(_errorText(result.exception!));
    final items = (result.data?['records'] as Map?)?['items'] as List? ?? const [];
    return [
      for (final i in items)
        if ((i as Map)['id'] != null) RecordOption((i['id'] as num).toInt(), i['label'] as String? ?? '#${i['id']}'),
    ];
  }

  Future<AppConfigNode?> updateDataFormElementFull({
    required int elementId,
    required String elementCode,
    required int? typeNodeId,
    required int? dataBindingNodeId,
    required int? entityProviderRefNodeId,
    required int? entityRendererRefNodeId,
    String? newCode,
    String? newTypeValue,
    String? newDataBinding,
    String? newEntityProviderRef,
    String? newEntityRendererRef,
  }) async {
    return _mutateWithVars(
      r'''
        mutation UpdateElementFull($input: UpdateDataFormElementFullInput!, $edit: ConfigEditInput) {
          updateDataFormElementFull(input: $input, edit: $edit) { ...AppConfigFields }
        }
      ''',
      {
        'input': {
          'elementId': elementId,
          if (newCode != null) 'code': newCode,
          if (newTypeValue != null) 'type': newTypeValue,
          if (newDataBinding != null) 'dataBinding': newDataBinding,
          if (newEntityProviderRef != null) 'entityProviderRef': newEntityProviderRef,
          if (newEntityRendererRef != null) 'entityRendererRef': newEntityRendererRef,
        },
      },
    );
  }

  // ---------------------------------------------------------------------------
  // The generic list query (widgetLibrary.md WG5.2)
  // ---------------------------------------------------------------------------

  /// Page [page] of the list [provider] drawn by renderer code [renderer],
  /// narrowed by [search]; the server caps [size]. A refused list (unknown
  /// name, a renderer that does not fit) throws with the server's message.
  Future<({List<Map<String, dynamic>> items, int totalCount, bool formFiltered})> fetchProviderList({
    required String provider,
    required String renderer,
    String? search,
    int? page,
    int? size,
  }) async {
    final result = await _client.query(QueryOptions(
      document: gql(r'''
        query ProviderList($input: ProviderListInput!) {
          providerList(input: $input) { totalCount formFiltered items { id code label } }
        }
      '''),
      variables: {
        'input': {
          'provider': provider,
          'renderer': renderer,
          if (search != null && search.isNotEmpty) 'search': search,
          if (page != null) 'page': page,
          if (size != null) 'size': size,
        },
      },
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) throw Exception(_errorText(result.exception!));
    final body = result.data?['providerList'] as Map<String, dynamic>?;
    if (body == null) throw Exception('No answer for the list $provider');
    return (
      items: [
        for (final e in body['items'] as List<dynamic>)
          {
            if ((e as Map)['id'] != null) 'id': (e['id'] as num).toInt(),
            if (e['code'] != null) 'code': e['code'] as String,
            'label': e['label'] as String,
          },
      ],
      totalCount: (body['totalCount'] as num).toInt(),
      formFiltered: body['formFiltered'] as bool? ?? false,
    );
  }

  /// The first matches of a searchable select (F9) and how many match in
  /// all. The backend takes provider and renderer from the element; the
  /// form values give a filter with form context its input.
  Future<({List<EntityOption> items, int totalCount})> fetchEntitySelectCandidates({
    required String dataFormCode,
    required String elementCode,
    int? entityId,
    Map<String, String>? formState,
    String? term,
  }) async {
    final result = await _client.query(QueryOptions(
      document: gql(r'''
        query EntitySelectCandidates($input: EntitySelectCandidatesInput!) {
          entitySelectCandidates(input: $input) { totalCount items { id label } }
        }
      '''),
      variables: {
        'input': {
          'dataFormCode': dataFormCode,
          'elementCode': elementCode,
          if (entityId != null) 'entityId': entityId,
          if (formState != null)
            'formState': [for (final e in formState.entries) {'key': e.key, 'value': e.value}],
          if (term != null && term.isNotEmpty) 'term': term,
        },
      },
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) throw Exception(_errorText(result.exception!));
    final body = result.data!['entitySelectCandidates'] as Map<String, dynamic>;
    return (
      items: (body['items'] as List<dynamic>)
          .map((e) => EntityOption.fromJson(e as Map<String, dynamic>))
          .toList(),
      totalCount: (body['totalCount'] as num).toInt(),
    );
  }

  // ---------------------------------------------------------------------------
  // DataForm Evaluation
  // ---------------------------------------------------------------------------

  Future<Map<String, ElementState>> fetchFormEvaluation({
    required String dataFormCode,
    int? entityId,
    String? changedElement,
    Map<String, String> formState = const {},
    List<String> lockedElements = const [],
  }) async {
    final formStateEntries = formState.entries
        .map((e) => {'key': e.key, 'value': e.value})
        .toList();

    final result = await _client.query(QueryOptions(
      document: gql(r'''
        query Evaluate($input: EvaluateInput!) {
          evaluateDataForm(input: $input) {
            elements { key value { visible editable options { id label } value hasValue label missing searchable totalCount filled writtenBy } }
          }
        }
      '''),
      variables: {
        'input': {
          'dataFormCode': dataFormCode,
          'entityId': entityId,
          'changedElement': changedElement,
          'formState': formStateEntries,
          'lockedElements': lockedElements,
        },
      },
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) {
      throw Exception('Failed to evaluate form: ${result.exception}');
    }
    final elements = result.data!['evaluateDataForm']['elements'] as List<dynamic>;
    return {
      for (final entry in elements)
        (entry as Map<String, dynamic>)['key'] as String:
            ElementState.fromJson(entry['value'] as Map<String, dynamic>),
    };
  }

  /// The check of a form's values (FC1, `validity.md` VR3.3): the same
  /// input as the save (values by element code, entityId, parent,
  /// pendingChildren); returns element code → message, empty when the
  /// record would pass. Throws when the call fails (the form then blocks
  /// nothing, VR7.1).
  Future<Map<String, String>> checkDataForm(Map<String, dynamic> input) async {
    final result = await _client.query(QueryOptions(
      document: gql(r'''
        query CheckDataForm($input: DataFormDataInput!) {
          checkDataForm(input: $input) { element message }
        }
      '''),
      variables: {'input': input},
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) {
      throw Exception('Failed to check the form: ${result.exception}');
    }
    final list = result.data?['checkDataForm'] as List<dynamic>?;
    if (list == null) throw Exception('Failed to check the form: no answer');
    final out = <String, String>{};
    for (final r in list) {
      final m = r as Map<String, dynamic>;
      final element = m['element'] as String;
      final message = m['message'] as String;
      out[element] = out.containsKey(element) ? '${out[element]}\n$message' : message;
    }
    return out;
  }

  // ---------------------------------------------------------------------------
  // EntityProvider mutations
  // ---------------------------------------------------------------------------

  Future<AppConfigNode?> updateEntityProvider({
    required int providerId,
    required String providerCode,
    required int? entityTypeNodeId,
    String? newCode,
    String? newEntityTypeValue,
  }) async {
    return _mutateWithVars(
      r'''
        mutation UpdateProvider($input: UpdateEntityProviderInput!, $edit: ConfigEditInput) {
          updateEntityProvider(input: $input, edit: $edit) { ...AppConfigFields }
        }
      ''',
      {
        'input': {
          'providerId': providerId,
          if (newCode != null) 'code': newCode,
          if (newEntityTypeValue != null) 'entityType': newEntityTypeValue,
        },
      },
    );
  }

  // ---------------------------------------------------------------------------
  // EntityRenderer mutations
  // ---------------------------------------------------------------------------

  Future<AppConfigNode?> updateEntityRenderer({
    required int rendererId,
    required String rendererCode,
    required int? entityTypeNodeId,
    String? newCode,
    String? newEntityTypeValue,
  }) async {
    return _mutateWithVars(
      r'''
        mutation UpdateRenderer($input: UpdateEntityRendererInput!, $edit: ConfigEditInput) {
          updateEntityRenderer(input: $input, edit: $edit) { ...AppConfigFields }
        }
      ''',
      {
        'input': {
          'rendererId': rendererId,
          if (newCode != null) 'code': newCode,
          if (newEntityTypeValue != null) 'entityType': newEntityTypeValue,
        },
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Expression Compile Check
  // ---------------------------------------------------------------------------

  Future<CompileCheckResult> compileCheck({
    required String type,
    required String baseClass,
    required String expression,
    String? expectedEntityType,
  }) async {
    final result = await _client.query(QueryOptions(
      document: gql(r'''
        query CompileCheck($input: CompileCheckInput!) {
          compileCheckExpression(input: $input) {
            valid
            errors { line message }
            warnings { message }
            typeContext {
              variables { key value }
              methods { key value { name returnType returnsResolvable } }
            }
          }
        }
      '''),
      variables: {
        'input': {
          'type': type,
          'baseClass': baseClass,
          'expression': expression,
          if (expectedEntityType != null) 'expectedEntityType': expectedEntityType,
        },
      },
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) {
      throw Exception('Compile check failed: ${result.exception}');
    }
    return CompileCheckResult.fromJson(
        result.data!['compileCheckExpression'] as Map<String, dynamic>);
  }
}

class CompileCheckError {
  final int line;
  final String message;
  const CompileCheckError({required this.line, required this.message});

  factory CompileCheckError.fromJson(Map<String, dynamic> json) {
    return CompileCheckError(
      line: (json['line'] as num).toInt(),
      message: json['message'] as String,
    );
  }
}

class CompileCheckWarning {
  final String message;
  const CompileCheckWarning({required this.message});

  factory CompileCheckWarning.fromJson(Map<String, dynamic> json) {
    return CompileCheckWarning(message: json['message'] as String);
  }
}

class MethodInfo {
  final String name;
  final String returnType;
  final bool returnsResolvable;

  const MethodInfo({
    required this.name,
    required this.returnType,
    required this.returnsResolvable,
  });

  factory MethodInfo.fromJson(Map<String, dynamic> json) {
    return MethodInfo(
      name: json['name'] as String,
      returnType: json['returnType'] as String,
      returnsResolvable: json['returnsResolvable'] as bool? ?? false,
    );
  }
}

class TypeContext {
  final Map<String, String> variables;
  final Map<String, List<MethodInfo>> methods;

  const TypeContext({required this.variables, required this.methods});

  factory TypeContext.fromJson(Map<String, dynamic> json) {
    final vars = <String, String>{};
    final rawVars = json['variables'] as List<dynamic>?;
    if (rawVars != null) {
      for (final entry in rawVars) {
        final e = entry as Map<String, dynamic>;
        vars[e['key'] as String] = e['value'] as String;
      }
    }
    final meths = <String, List<MethodInfo>>{};
    final rawMethods = json['methods'] as List<dynamic>?;
    if (rawMethods != null) {
      for (final entry in rawMethods) {
        final e = entry as Map<String, dynamic>;
        meths[e['key'] as String] = (e['value'] as List<dynamic>)
            .map((m) => MethodInfo.fromJson(m as Map<String, dynamic>))
            .toList();
      }
    }
    return TypeContext(variables: vars, methods: meths);
  }
}

class CompileCheckResult {
  final bool valid;
  final List<CompileCheckError> errors;
  final List<CompileCheckWarning> warnings;
  final TypeContext? typeContext;

  const CompileCheckResult({
    required this.valid,
    required this.errors,
    required this.warnings,
    this.typeContext,
  });

  factory CompileCheckResult.fromJson(Map<String, dynamic> json) {
    return CompileCheckResult(
      valid: json['valid'] as bool,
      errors: ((json['errors'] as List<dynamic>?) ?? [])
          .map((e) => CompileCheckError.fromJson(e as Map<String, dynamic>))
          .toList(),
      warnings: ((json['warnings'] as List<dynamic>?) ?? [])
          .map((w) => CompileCheckWarning.fromJson(w as Map<String, dynamic>))
          .toList(),
      typeContext: json['typeContext'] != null
          ? TypeContext.fromJson(json['typeContext'] as Map<String, dynamic>)
          : null,
    );
  }
}
