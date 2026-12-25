// The data source of app forms (widgetLibrary.md WG5.1): today's GraphQL
// calls of the form renderer and the editor stack, operation names,
// documents and variables byte for byte (WG7: the test kit waits on
// them): LoadFormData, LoadFormDefaults, Evaluate, CheckDataForm,
// SaveFormData, EntityOptions, EntitySelectCandidates, GridData.
//
// What a call needs besides the values comes from getters, read at call
// time: the form (it changes on "Reload form"), the context bindings, the
// table the record was opened from and the pending rows.

import 'package:graphql/client.dart';

import '../app_config_editor/app_config_service.dart';
import '../core/form_data_source.dart';
import '../graphql_client.dart';
import '../models/data_form.dart';
import '../models/data_form_element.dart';
import '../models/editor_stack.dart';

/// Loading a record (or a new record's defaults) failed: the server's
/// answer had an error ([exception]).
class FormLoadFailed implements Exception {
  final OperationException? exception;
  FormLoadFailed(this.exception);
  @override
  String toString() => 'Load failed: $exception';
}

/// The server refused the save; [error] is its text (may be null).
class FormSaveRefused implements Exception {
  final Object? error;
  FormSaveRefused(this.error);
  @override
  String toString() => 'Error: ${error ?? 'Unknown error'}';
}

/// The form values for the backend (Evaluate, EntitySelectCandidates):
/// by data binding path (JPA field names), as text; read-only elements
/// and empty values are left out.
Map<String, String> entityFormState(DataForm form, Map<String, Object?> values) {
  final result = <String, String>{};
  for (final e in form.elements) {
    if (!e.isWritable) continue;
    final v = values[e.key];
    if (v == null) continue;
    result[e.bindingPath] = v is List ? v.join(',') : v.toString();
  }
  return result;
}

/// The GridData query of a form table (`gridElement.md` G1.6.4: no
/// `size`, all rows); shared by the table widget and [EntityFormDataSource.rows].
Future<QueryResult> fetchGridData({
  required String dataFormCode,
  required String elementCode,
  int? entityId,
  required List<Map<String, String>> formStateEntries,
  List<Map<String, String>>? userSort,
  Map<String, dynamic>? userFilter,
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
        },
      },
      fetchPolicy: FetchPolicy.noCache,
    ));

class EntityFormDataSource implements FormDataSource {
  EntityFormDataSource({
    required DataForm Function() form,
    Map<String, dynamic> Function()? contextBindings,
    Map<String, dynamic>? Function()? parentLink,
    Iterable<PendingChild> Function()? pendingRows,
  })  : _form = form,
        _contextBindings = contextBindings ?? (() => const {}),
        _parentLink = parentLink ?? (() => null),
        _pendingRows = pendingRows ?? (() => const []);

  final DataForm Function() _form;
  final Map<String, dynamic> Function() _contextBindings;
  final Map<String, dynamic>? Function() _parentLink;
  final Iterable<PendingChild> Function() _pendingRows;

  DataForm get form => _form();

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

  /// The plain list of a select (EntityOptions: its provider and renderer,
  /// no form context).
  Future<List<EntityOption>> options(String elementKey) {
    final e = form.elements.firstWhere((e) => e.key == elementKey);
    return AppConfigService().fetchEntityOptions(e.entityProviderRef ?? '', e.entityRendererRef ?? '');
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

  /// The rows of table [elementKey] (GridData) without form values, sort
  /// or filter; the table widget sends those through [fetchGridData].
  @override
  Future<ListPage> rows(String elementKey, {Object? entityId}) async {
    final result = await fetchGridData(
      dataFormCode: form.code ?? '',
      elementCode: elementKey,
      entityId: entityId as int?,
      formStateEntries: const [],
    );
    if (result.hasException) throw result.exception!;
    final data = result.data!['gridData'] as Map<String, dynamic>;
    final items = (data['items'] as List<dynamic>).cast<Map<String, dynamic>>();
    return ListPage(items, total: (data['totalCount'] as num?)?.toInt());
  }
}
