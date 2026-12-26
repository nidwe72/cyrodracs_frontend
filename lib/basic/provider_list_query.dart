// The generic list query in the binding (widgetLibrary.md WG5.2, WG5.3):
// a ProviderList asked over GraphQL (`providerList`, operation
// ProviderList) through AppConfigService. Its first user is a coded config
// form (WB5b); app fields never use it (they ask by element).

import '../app_config_editor/app_config_service.dart';
import '../core/form_data_source.dart';
import '../core/list_source.dart';

/// The binding of the core's [ListQuery]: asks a provider's list over GraphQL
/// (`providerList`).
class GraphQlListQuery implements ListQuery {
  /// Creates the query; it holds no state.
  const GraphQlListQuery();

  @override
  Future<ListPage> list(ProviderList source, {String search = '', int page = 0, int? pageSize}) async {
    final result = await AppConfigService().fetchProviderList(
      provider: source.name,
      renderer: source.renderer,
      search: search,
      page: page,
      size: pageSize,
    );
    return ListPage(result.items, total: result.totalCount, formFiltered: result.formFiltered);
  }
}
