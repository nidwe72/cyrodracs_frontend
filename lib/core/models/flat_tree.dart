// Trees from flat node lists (library gap B3, `appConfig.md` AC1).
//
// GraphQL has no recursive queries: a client that asks for a nested tree
// must write out every level, and anything deeper is silently missing. The
// backend therefore also serves the view tree (`AppConfig.viewNodes`) and
// each provider's filter (`EntityProvider.filterNodes`) as flat lists, a
// node before its children, each with the id of its parent (`parentId`,
// null on the top level). This one builder turns such a list back into
// nested maps with `children`, of any depth; the menu, the filter groups of
// a provider and the Admin config tree all read the result.

/// The top-level nodes of [flat], each a copy of its map with `children`:
/// the nodes whose `parentId` is its `id`, in the order of [flat]. A node
/// whose parent is not in the list is a top-level node.
List<Map<String, dynamic>> nestByParent(List<dynamic> flat) {
  final copies = [
    for (final n in flat)
      {...(n as Map).cast<String, dynamic>(), 'children': <Map<String, dynamic>>[]},
  ];
  final byId = <int, Map<String, dynamic>>{
    for (final c in copies)
      if (c['id'] is num) (c['id'] as num).toInt(): c,
  };
  final roots = <Map<String, dynamic>>[];
  for (final c in copies) {
    final parentId = (c['parentId'] as num?)?.toInt();
    final parent = parentId == null ? null : byId[parentId];
    if (parent == null || identical(parent, c)) {
      roots.add(c);
    } else {
      (parent['children'] as List<Map<String, dynamic>>).add(c);
    }
  }
  return roots;
}
