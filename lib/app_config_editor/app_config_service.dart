import 'package:graphql/client.dart';
import '../models/app_config_node.dart';
import '../backend_url.dart';

class BindingCompletion {
  final String segment;
  final String javaType;
  final bool leaf;
  final String? suggestedElementType;
  final String? referencedEntityType;

  const BindingCompletion({
    required this.segment,
    required this.javaType,
    required this.leaf,
    this.suggestedElementType,
    this.referencedEntityType,
  });

  factory BindingCompletion.fromJson(Map<String, dynamic> json) {
    return BindingCompletion(
      segment: json['segment'] as String,
      javaType: json['javaType'] as String,
      leaf: json['leaf'] as bool,
      suggestedElementType: json['suggestedElementType'] as String?,
      referencedEntityType: json['referencedEntityType'] as String?,
    );
  }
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

  const ElementState({required this.visible, this.options, this.value, this.hasValue = false, this.editable,
      this.label, this.missing = false, this.searchable = false, this.totalCount});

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
      elements {
        id code type dataBinding
        entityProviderRef entityRendererRef
        mandatory
        editable
        tone
        bindingProblem
        options
        parentReference
        dataFormRef
        allowAdd
        reloadOnChangeOf
        visibilityRule { expressionRef }
        editabilityRule { expressionRef }
        validityRule { expressionRef }
        tableColumns { id code key header entityRendererRef restrictByVisibleRows }
        contextBindings { id code target source }
      }
    }
    entityProviders {
      id code entityType
      filterInjectableRef
      filterNodes { id parentId code type field operator value values expressionRef }
      sortFields { id code field direction }
    }
    entityRenderers { id code entityType template hasTree }
    viewNodes { id parentId code type label entityProviderRef dataFormRef allowAdd content tableColumns { id code key header entityRendererRef restrictByVisibleRows } }
    expressions { id code type baseClass expression description }
  }

  # Views and filter nodes come as flat lists with their parent's id
  # (library gap B3, appConfig.md AC1): GraphQL has no recursive queries,
  # so a nested query would stop at the levels written out. AppConfigNode
  # builds the trees of any depth (models/flat_tree.dart).
''';

class AppConfigService {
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
    return AppConfigNode.fromJson(
        result.data!['appConfig'] as Map<String, dynamic>);
  }

  // ---------------------------------------------------------------------------
  // Mutations – all return the updated tree on success
  // ---------------------------------------------------------------------------

  Future<AppConfigNode?> _mutate(String mutation) async {
    final result = await _client.mutate(MutationOptions(
      document: gql('''
        $mutation
        $_appConfigFields
      '''),
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) {
      throw Exception(_errorText(result.exception!));
    }
    // Find the first non-null operation result that returns AppConfigView
    final data = result.data!;
    for (final value in data.values) {
      if (value is Map<String, dynamic> && value.containsKey('code')) {
        return AppConfigNode.fromJson(value);
      }
    }
    return null;
  }

  Future<AppConfigNode?> _mutateWithVars(String mutation, Map<String, dynamic> variables) async {
    final result = await _client.mutate(MutationOptions(
      document: gql('''
        $mutation
        $_appConfigFields
      '''),
      variables: variables,
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) {
      throw Exception(_errorText(result.exception!));
    }
    final data = result.data!;
    for (final value in data.values) {
      if (value is Map<String, dynamic> && value.containsKey('code')) {
        return AppConfigNode.fromJson(value);
      }
    }
    return null;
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
        mutation SetChildValues($input: SetChildValuesInput!) {
          setAppConfigChildValues(input: $input) { ...AppConfigFields }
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
        mutation AddNode($input: AddNodeInput!) {
          addAppConfigNode(input: $input) { ...AppConfigFields }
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

  Future<AppConfigNode?> addDataFormElement({
    required int parentFormId,
    required String code,
    String? typeValue,
    bool editable = false,
  }) async {
    return _mutateWithVars(
      r'''
        mutation AddElement($input: AddDataFormElementInput!) {
          addDataFormElement(input: $input) { ...AppConfigFields }
        }
      ''',
      {
        'input': {
          'parentFormId': parentFormId,
          'code': code,
          if (typeValue != null) 'type': typeValue,
          'editable': editable,
        },
      },
    );
  }

  Future<AppConfigNode?> deleteNode(int id) async {
    return _mutateWithVars(
      r'''
        mutation DeleteNode($id: Int!) {
          deleteAppConfigNode(id: $id) { ...AppConfigFields }
        }
      ''',
      {'id': id},
    );
  }

  Future<AppConfigNode?> copyNode(int id, String newCode) async {
    return _mutateWithVars(
      r'''
        mutation CopyNode($id: Int!, $newCode: String!) {
          copyAppConfigNode(id: $id, newCode: $newCode) { ...AppConfigFields }
        }
      ''',
      {'id': id, 'newCode': newCode},
    );
  }

  Future<AppConfigNode?> updateNode(int id,
      {String? code, String? enumValue}) async {
    return _mutateWithVars(
      r'''
        mutation UpdateNode($id: Int!, $input: UpdateNodeInput!) {
          updateAppConfigNode(id: $id, input: $input) { ...AppConfigFields }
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
        mutation UpdateForm($input: UpdateDataFormInput!) {
          updateDataForm(input: $input) { ...AppConfigFields }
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
        mutation UpdateElement($input: UpdateDataFormElementFullInput!) {
          updateDataFormElementFull(input: $input) { ...AppConfigFields }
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
        mutation UpdateElementFull($input: UpdateDataFormElementFullInput!) {
          updateDataFormElementFull(input: $input) { ...AppConfigFields }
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
            elements { key value { visible editable options { id label } value hasValue label missing searchable totalCount } }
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
        mutation UpdateProvider($input: UpdateEntityProviderInput!) {
          updateEntityProvider(input: $input) { ...AppConfigFields }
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
    required int? templateNodeId,
    String? newCode,
    String? newEntityTypeValue,
    String? newTemplate,
  }) async {
    return _mutateWithVars(
      r'''
        mutation UpdateRenderer($input: UpdateEntityRendererInput!) {
          updateEntityRenderer(input: $input) { ...AppConfigFields }
        }
      ''',
      {
        'input': {
          'rendererId': rendererId,
          if (newCode != null) 'code': newCode,
          if (newEntityTypeValue != null) 'entityType': newEntityTypeValue,
          if (newTemplate != null) 'template': newTemplate,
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
