// The render query in the binding (renderables.md RN8; phase 1b-7): a
// stored renderer draws a record over GraphQL (`render`, operation Render),
// a page of the records of its entity type (`renderList`, operation
// RenderList), and the stored renderers (operation Renderers). Used by an
// application's renderer playground and, from 1b-6, by the tree editor's
// preview (with `trace`).

import 'package:graphql/client.dart';

import '../core/rendered.dart';
import '../graphql_client.dart';

/// Asks the server's render query. Subclass it to answer without a
/// backend (widget tests).
class RenderQuery {
  /// Creates the query on the app's GraphQL client.
  const RenderQuery();

  /// The stored renderers of the configuration, in its order.
  Future<List<RendererSummary>> renderers() async {
    final data = await _query(r'''
      query Renderers { appConfig { entityRenderers { code entityType hasTree } } }
    ''', const {});
    final list = (data['appConfig'] as Map<String, dynamic>?)?['entityRenderers'] as List? ?? const [];
    return [for (final r in list) if (r is Map) RendererSummary.fromJson(Map<String, dynamic>.from(r))];
  }

  /// The record [recordId] drawn by [renderer] in [context]; null when the
  /// entity type has no record with this id. With [trace] every part of the
  /// tree names the pieces that gave it ([FilledNode.pieces]).
  Future<RenderedRecord?> render(
      {required String renderer, required int recordId, RenderContext context = RenderContext.page, bool trace = false}) async {
    final data = await _query(r'''
      query Render($renderer: String!, $recordId: Int!, $context: RenderContext, $trace: Boolean) {
        render(renderer: $renderer, recordId: $recordId, context: $context, trace: $trace) {
          renderer recordId context plain filled trace
        }
      }
    ''', {'renderer': renderer, 'recordId': recordId, 'context': context.serverName, 'trace': trace});
    final r = data['render'];
    return r is Map ? RenderedRecord.fromJson(Map<String, dynamic>.from(r)) : null;
  }

  /// A page of the records of [renderer]'s entity type by id, each drawn by
  /// it in [context] (the server sends at most 100 per page).
  Future<RenderedRecordPage> list(
      {required String renderer, RenderContext context = RenderContext.plain, int page = 0, int size = 20}) async {
    final data = await _query(r'''
      query RenderList($renderer: String!, $context: RenderContext, $page: Int, $size: Int) {
        renderList(renderer: $renderer, context: $context, page: $page, size: $size) {
          totalCount page pageSize items { renderer recordId context plain filled }
        }
      }
    ''', {'renderer': renderer, 'context': context.serverName, 'page': page, 'size': size});
    final p = data['renderList'];
    return p is Map ? RenderedRecordPage.fromJson(Map<String, dynamic>.from(p)) : const RenderedRecordPage(items: [], totalCount: 0);
  }

  Future<Map<String, dynamic>> _query(String document, Map<String, dynamic> variables) async {
    final result = await graphqlClient.query(
        QueryOptions(document: gql(document), variables: variables, fetchPolicy: FetchPolicy.noCache));
    final e = result.exception;
    if (e != null) {
      throw Exception(e.graphqlErrors.isNotEmpty
          ? e.graphqlErrors.map((g) => g.message).join('\n')
          : 'Request failed: ${e.linkException ?? e}');
    }
    return result.data ?? const {};
  }
}
