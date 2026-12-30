// The data source of app forms (widgetLibrary.md WG5.1): today's GraphQL
// calls of the form renderer and the editor stack, operation names,
// documents and variables byte for byte (WG7: the test kit waits on
// them): LoadFormData, LoadFormDefaults, Evaluate, CheckDataForm,
// SaveFormData, EntitySelectCandidates, GridData, and since WB3b the form
// grid's ColumnFilterMetadata and ResolveDotPathValues. A plain select's
// options come with the evaluation; the old by-name EntityOptions call
// went with WB2 (widgetLibrary.md WG5.4: no quiet fallback).
//
// What a call needs besides the values comes from getters, read at call
// time: the form (it changes on "Reload form"), the context bindings, the
// table the record was opened from and the pending rows.
//
// Since WB4b1 it also loads the forms themselves ([loadForms]: the
// configuration query, read as form descriptions by ConfiguredForms in
// the core) and sends a form table's DeleteGridEntity ([deleteGridRow]);
// the app view no longer builds forms or sends form calls.

import 'package:graphql/client.dart';

import '../app_config_editor/app_config_service.dart';
import '../core/configured_forms.dart';
import '../core/description.dart';
import '../core/form_data_source.dart';
import '../graphql_client.dart';
import '../models/data_form.dart';
import '../models/column_filter_meta.dart';
import '../models/data_form_element.dart';
import '../models/editor_stack.dart';

/// Loading a record (or a new record's defaults) failed: the server's
/// answer had an error ([exception]).
class FormLoadFailed implements Exception {
  /// The server's error, null when the answer had none.
  final OperationException? exception;
  /// Creates the failure for the server's [exception].
  FormLoadFailed(this.exception);
  @override
  String toString() => 'Load failed: $exception';
}

/// The server refused the save; [error] is its text (may be null).
class FormSaveRefused implements Exception {
  /// The server's text, may be null.
  final Object? error;
  /// Creates the refusal with the server's [error].
  FormSaveRefused(this.error);
  @override
  String toString() => 'Error: ${error ?? 'Unknown error'}';
}

/// The form values for the backend (Evaluate, EntitySelectCandidates):
/// by data binding path (JPA field names), as text; read-only elements
/// and empty values are left out.
Map<String, String> entityFormState(FormDescription form, Map<String, Object?> values) {
  final result = <String, String>{};
  for (final e in form.elements) {
    if (!e.isWritable) continue;
    final v = values[e.key];
    if (v == null) continue;
    result[e.bindingPath] = v is List ? v.join(',') : v.toString();
  }
  return result;
}

/// The GridData query of a form table (`gridElement.md` G1.6.4: without
/// [size] all rows); sent by [EntityFormDataSource.rows].
Future<QueryResult> fetchGridData({
  required String dataFormCode,
  required String elementCode,
  int? entityId,
  required List<Map<String, String>> formStateEntries,
  List<Map<String, String>>? userSort,
  Map<String, dynamic>? userFilter,
  int page = 0,
  int? size,
}) =>
    graphqlClient.query(QueryOptions(
      document: gql(r'''
          query GridData($input: GridDataInput!) {
            gridData(input: $input) {
              items totalCount baselineTotal
            }
          }
        '''),
      variables: {
        'input': {
          'dataFormCode': dataFormCode,
          'elementCode': elementCode,
          'entityId': entityId,
          'formState': formStateEntries,
          if (userSort != null) 'userSort': userSort,
          if (userFilter != null) 'userFilter': userFilter,
          if (size != null) 'page': page,
          if (size != null) 'size': size,
        },
      },
      fetchPolicy: FetchPolicy.noCache,
    ));

/// The data source of a configured form on the server (widgetLibrary.md WG5.1):
/// it loads, checks, evaluates and saves the form's record over GraphQL.
class EntityFormDataSource implements FormDataSource {
  /// The forms of the live configuration (widgetLibrary.md WG2: loading a
  /// DataForm gives its description): the configuration query
  /// ([AppConfigService.fetchTree], unchanged), read by [ConfiguredForms].
  /// Null when the server sends no configuration; throws when the call
  /// fails.
  static Future<ConfiguredForms?> loadForms() async {
    final root = await AppConfigService().fetchTree();
    return root == null ? null : ConfiguredForms(root);
  }

  /// Deletes row [entityId] of table [elementCode] of form [dataFormCode]
  /// at once (DeleteGridEntity, `gridElement.md` G9.8); null on success,
  /// else the error text.
  static Future<String?> deleteGridRow({
    required String dataFormCode,
    required String elementCode,
    required int entityId,
  }) async {
    try {
      final result = await graphqlClient.mutate(MutationOptions(
        document: gql(r'''
              mutation DeleteGridEntity($dataFormCode: String!, $elementCode: String!, $entityId: Int!) {
                deleteGridEntity(dataFormCode: $dataFormCode, elementCode: $elementCode, entityId: $entityId)
              }
            '''),
        variables: {'dataFormCode': dataFormCode, 'elementCode': elementCode, 'entityId': entityId},
      ));
      if (!result.hasException) return null;
      final errors = result.exception!.graphqlErrors;
      return errors.isNotEmpty
          ? errors.map((e) => e.message).join('\n')
          : result.exception.toString();
    } catch (e) {
      return e.toString();
    }
  }

  /// The form comes as its description ([description], the renderer's
  /// and the editor stack's way) or as today's model ([form], read as a
  /// description); exactly one of them.
  EntityFormDataSource({
    FormDescription Function()? description,
    DataForm Function()? form,
    Map<String, dynamic> Function()? contextBindings,
    Map<String, dynamic>? Function()? parentLink,
    Iterable<PendingChild> Function()? pendingRows,
  })  : assert((description == null) != (form == null), 'a description or a form'),
        _description = description,
        _dataForm = form,
        _contextBindings = contextBindings ?? (() => const {}),
        _parentLink = parentLink ?? (() => null),
        _pendingRows = pendingRows ?? (() => const []);

  final FormDescription Function()? _description;
  final DataForm Function()? _dataForm;
  final Map<String, dynamic> Function() _contextBindings;
  final Map<String, dynamic>? Function() _parentLink;
  final Iterable<PendingChild> Function() _pendingRows;

  /// The pending entries of the form's FormRefs (renderables.md RN15.16
  /// "3-10 built"; phase 3-10): set by the form view, sent after the
  /// pending rows with the check and the save (new, changed and removed
  /// children, saved with the record in one transaction).
  List<Map<String, dynamic>> Function()? embeddedRows;

  DataForm? _lastDataForm;
  FormDescription? _lastDescribed;

  /// The form the calls are made for, read at call time.
  FormDescription get form {
    final described = _description;
    if (described != null) return described();
    final dataForm = _dataForm!();
    if (!identical(dataForm, _lastDataForm)) {
      _lastDataForm = dataForm;
      _lastDescribed = FormDescription.fromDataForm(dataForm);
    }
    return _lastDescribed!;
  }

  /// Selects shown locked for a reason only the form knows: bound to the
  /// parent row. The backend adds selects that are not editable by
  /// configuration or rule itself (F8).
  List<String> lockedSelects() {
    final bindings = _contextBindings();
    return [
      for (final e in form.elements)
        if (e.type == DataFormElementType.entitySelect &&
            (bindings.containsKey(e.key) || !e.isWritable))
          e.key,
    ];
  }

  /// The input of the check call and of the save: [values] by element
  /// code, the record's id, the table it was opened from (only when that
  /// record has an id: a row of an unsaved parent is checked without it,
  /// VR2.3) and the pending rows, grouped by their table in the order the
  /// tables first appear.
  Map<String, dynamic> formInput(Map<String, Object?> values,
      {required int? entityId, required bool forCheck}) {
    final byElement = <String, List<PendingChild>>{};
    for (final p in _pendingRows()) {
      byElement.putIfAbsent(p.sourceElementCode, () => []).add(p);
    }
    final allPending = <Map<String, dynamic>>[
      for (final entry in byElement.entries)
        for (final pending in entry.value) pending.toJson(),
      ...?embeddedRows?.call(),
    ];
    final parent = _parentLink();
    final sendParent = parent != null && (!forCheck || parent['entityId'] != null);
    return {
      'dataFormCode': form.code,
      'values': values,
      if (entityId != null) 'entityId': entityId,
      if (allPending.isNotEmpty) 'pendingChildren': allPending,
      if (sendParent) 'parent': parent,
    };
  }

  /// A stored record's values (LoadFormData), a new record's defaults
  /// (LoadFormDefaults, `dataForms.md` DF1.1), or null for a form without
  /// an entity. Throws [FormLoadFailed] when the server answers an error.
  @override
  Future<Map<String, Object?>?> load(Object? entityId) async {
    final form = this.form;
    if (entityId != null) {
      final result = await graphqlClient.query(QueryOptions(
        document: gql(r'''
            query LoadFormData($dataFormCode: String!, $entityId: Int!) {
              dataFormData(dataFormCode: $dataFormCode, entityId: $entityId) {
                values
              }
            }
          '''),
        variables: {'dataFormCode': form.code, 'entityId': entityId},
        fetchPolicy: FetchPolicy.noCache,
      ));
      if (result.hasException) throw FormLoadFailed(result.exception);
      final data = result.data!['dataFormData'] as Map<String, dynamic>;
      return (data['values'] as Map<String, dynamic>?) ?? {};
    } else if (form.hasEntity) {
      final result = await graphqlClient.query(QueryOptions(
        document: gql(r'''
            query LoadFormDefaults($dataFormCode: String!) {
              dataFormDefaults(dataFormCode: $dataFormCode) {
                values
              }
            }
          '''),
        variables: {'dataFormCode': form.code},
        fetchPolicy: FetchPolicy.noCache,
      ));
      if (result.hasException) throw FormLoadFailed(result.exception);
      final data = result.data!['dataFormDefaults'] as Map<String, dynamic>;
      return (data['values'] as Map<String, dynamic>?) ?? {};
    }
    return null;
  }

  /// SaveFormData with [values] (the ones the form sends). Returns
  /// `{'entityId': …}`; throws [FormSaveRefused] when the server says no,
  /// the [OperationException] when the call fails.
  @override
  Future<Map<String, Object?>> save(Map<String, Object?> values, {Object? entityId}) async {
    final body = formInput(values, entityId: entityId as int?, forCheck: false);
    final result = await graphqlClient.mutate(MutationOptions(
      document: gql(r'''
          mutation SaveFormData($input: DataFormDataInput!) {
            saveDataFormData(input: $input) {
              success error data { entityId }
            }
          }
        '''),
      variables: {'input': body},
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) throw result.exception!;
    final saveResult = result.data!['saveDataFormData'] as Map<String, dynamic>;
    if (saveResult['success'] != true) throw FormSaveRefused(saveResult['error']);
    return {'entityId': (saveResult['data'] as Map<String, dynamic>?)?['entityId']};
  }

  /// CheckDataForm (`validity.md` VR3.3) with [values] (the ones the form
  /// sends).
  @override
  Future<Map<String, String>> check(Map<String, Object?> values, {Object? entityId}) =>
      AppConfigService().checkDataForm(formInput(values, entityId: entityId as int?, forCheck: true));

  /// Evaluate (`expressions.md` E3.5) on all of the form's [values].
  @override
  Future<Map<String, ElementEvaluation>> evaluate(Map<String, Object?> values,
      {String? changedElement, Object? entityId}) async {
    final states = await AppConfigService().fetchFormEvaluation(
      dataFormCode: form.code!,
      entityId: entityId as int?,
      changedElement: changedElement,
      formState: entityFormState(form, values),
      lockedElements: lockedSelects(),
    );
    return {
      for (final e in states.entries)
        e.key: ElementEvaluation(
          visible: e.value.visible,
          editable: e.value.editable,
          hasValue: e.value.hasValue,
          value: e.value.value,
          detail: e.value,
        ),
    };
  }

  /// The matches of a searchable select (EntitySelectCandidates, F9) for
  /// [search]; the backend takes provider and renderer from the element.
  @override
  Future<ListPage> candidates(String elementKey, Map<String, Object?> values,
      {String search = '', int page = 0, Object? entityId}) async {
    final result = await AppConfigService().fetchEntitySelectCandidates(
      dataFormCode: form.code ?? '',
      elementCode: elementKey,
      entityId: entityId as int?,
      formState: entityFormState(form, values),
      term: search,
    );
    return ListPage([for (final o in result.items) {'id': o.id, 'label': o.label}],
        total: result.totalCount);
  }

  /// The rows of table [elementKey] (GridData; widgetLibrary.md WG4.1,
  /// WG5.1). The form state is [values] by element key as text, empty
  /// values left out (not by binding path as for [evaluate]); the sort and
  /// the filter tree go as `userSort` and `userFilter`; without
  /// [pageSize] all rows (`gridElement.md` G1.6.4). The answer's
  /// `baselineTotal` is [ListPage.unfilteredTotal] (G1.6.9).
  @override
  Future<ListPage> rows(String elementKey,
      {Object? entityId,
      Map<String, Object?> values = const {},
      ListSort? sort,
      Map<String, Object?>? filter,
      int page = 0,
      int? pageSize}) async {
    final formStateEntries = <Map<String, String>>[
      for (final e in values.entries)
        if (e.value != null) {'key': e.key, 'value': e.value.toString()},
    ];
    final result = await fetchGridData(
      dataFormCode: form.code ?? '',
      elementCode: elementKey,
      entityId: entityId as int?,
      formStateEntries: formStateEntries,
      userSort: sort == null
          ? null
          : [
              {'field': sort.field, 'direction': sort.ascending ? 'ASC' : 'DESC'}
            ],
      userFilter: filter == null ? null : Map<String, dynamic>.of(filter),
      page: page,
      size: pageSize,
    );
    if (result.hasException) throw result.exception!;
    final data = result.data!['gridData'] as Map<String, dynamic>;
    final items = (data['items'] as List<dynamic>).cast<Map<String, dynamic>>();
    return ListPage(items,
        total: (data['totalCount'] as num?)?.toInt(),
        unfilteredTotal: (data['baselineTotal'] as num?)?.toInt());
  }

  /// The column filters of table [elementKey] (ColumnFilterMetadata,
  /// `columnFilters.md` CF1). Throws when the call fails.
  @override
  Future<List<ColumnFilterMeta>> columnFilters(String elementKey) async {
    final result = await graphqlClient.query(QueryOptions(
      document: gql(r'''
          query ColumnFilterMetadata($scope: ColumnFilterScopeInput!) {
            columnFilterMetadata(scope: $scope) {
              columnKey filterType entityRendererRef enumValues restrictByVisibleRows
            }
          }
        '''),
      variables: {
        'scope': {
          'dataFormCode': form.code ?? '',
          'elementCode': elementKey,
        },
      },
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) throw result.exception!;
    final list = (result.data!['columnFilterMetadata'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    return [for (final m in list) ColumnFilterMeta.fromJson(m)];
  }

  /// The dotted columns of pending rows of table [elementKey]
  /// (ResolveDotPathValues, `gridElement.md` G7.8). Throws when the call
  /// fails.
  @override
  Future<List<Map<String, Object?>>> resolvePendingPaths(String elementKey,
      {required List<Map<String, Object?>> directValues,
      required List<Map<String, Object?>> pathColumns}) async {
    final result = await graphqlClient.query(QueryOptions(
      document: gql(r'''
          query ResolveDotPathValues($input: ResolveDotPathValuesInput!) {
            resolveDotPathValues(input: $input) {
              pendingRowIndex columnKey leafId displayValue
            }
          }
        '''),
      variables: {
        'input': {
          'dataFormCode': form.code ?? '',
          'elementCode': elementKey,
          'directValues': directValues,
          'dotPathColumns': pathColumns,
        },
      },
      fetchPolicy: FetchPolicy.noCache,
    ));
    if (result.hasException) throw result.exception!;
    return (result.data!['resolveDotPathValues'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
  }
}
