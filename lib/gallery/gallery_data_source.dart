import '../core/form_data_source.dart';
import '../core/models/column_filter_meta.dart';

/// The gallery's data source (widgetLibrary.md WG10.3): sample records in
/// memory, no backend. The candidates are searched by their label; a check
/// says "Too low." for a rating below 2.
class GalleryDataSource implements FormDataSource {
  GalleryDataSource();

  /// The sample candidates of the searchable select.
  static final cameras = [
    for (var i = 1; i <= 60; i++) {'id': i, 'label': i <= 3 ? 'Nikon F$i' : 'Camera $i'}
  ];

  /// How many candidates one page holds.
  static const pageSize = 20;

  final Map<String, Object?> _saved = {};

  @override
  Future<Map<String, Object?>?> load(Object? entityId) async => Map.of(_saved);

  @override
  Future<Map<String, Object?>> save(Map<String, Object?> values, {Object? entityId}) async {
    _saved
      ..clear()
      ..addAll(values);
    return Map.of(values);
  }

  @override
  Future<Map<String, String>> check(Map<String, Object?> values, {Object? entityId}) async {
    final rating = values['rating'];
    return {if (rating is num && rating < 2) 'rating': 'Too low.'};
  }

  @override
  Future<Map<String, ElementEvaluation>> evaluate(Map<String, Object?> values,
          {String? changedElement, Object? entityId}) async =>
      const {};

  @override
  Future<ListPage> candidates(String elementKey, Map<String, Object?> values,
      {String search = '', int page = 0}) async {
    final term = search.toLowerCase();
    final matches = cameras.where((c) => (c['label'] as String).toLowerCase().contains(term)).toList();
    return ListPage(matches.skip(page * pageSize).take(pageSize).toList(), total: matches.length);
  }

  @override
  Future<ListPage> rows(String elementKey,
          {Object? entityId,
          Map<String, Object?> values = const {},
          ListSort? sort,
          Map<String, Object?>? filter,
          int page = 0,
          int? pageSize}) async =>
      ListPage(const []);

  @override
  Future<List<ColumnFilterMeta>> columnFilters(String elementKey) async => const [];

  @override
  Future<List<Map<String, Object?>>> resolvePendingPaths(String elementKey,
          {required List<Map<String, Object?>> directValues,
          required List<Map<String, Object?>> pathColumns}) async =>
      const [];
}
