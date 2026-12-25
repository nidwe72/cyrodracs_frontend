// The generic list query in the binding (widgetLibrary.md WG5.2, phase
// WB2): GraphQlListQuery sends the operation ProviderList with provider,
// renderer, search, page and size, and reads its page.
import 'package:cyrodracs_frontend/basic/provider_list_query.dart';
import 'package:cyrodracs_frontend/core/list_source.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_graphql.dart';

void main() {
  test('a built-in list and a provider list over GraphQL', () async {
    final link = installFakeGraphQl((op, vars) => op != 'ProviderList'
        ? null
        : {
            'providerList': (vars['input'] as Map)['provider'] == 'cy:elementTypes'
                ? {
                    'totalCount': 1,
                    'formFiltered': false,
                    'items': [
                      {'id': null, 'code': 'GRID', 'label': 'Grid'}
                    ]
                  }
                : {
                    'totalCount': 45,
                    'formFiltered': true,
                    'items': [
                      {'id': 7, 'code': null, 'label': 'Annenstraße 10, 8020 Graz (AT)'}
                    ]
                  }
          });
    const query = GraphQlListQuery();

    final types = await query.list(const ProviderList('cy:elementTypes', 'elementType'), search: 'gr');
    expect(types.items, [
      {'code': 'GRID', 'label': 'Grid'}
    ]);
    expect(types.total, 1);
    expect(types.formFiltered, isFalse);

    final addresses =
        await query.list(const ProviderList('addressesOfEmployer', 'addressCaption'), page: 2, pageSize: 10);
    expect(addresses.items, [
      {'id': 7, 'label': 'Annenstraße 10, 8020 Graz (AT)'}
    ]);
    expect(addresses.total, 45);
    expect(addresses.formFiltered, isTrue, reason: 'its filter needs a form and was left out');

    expect(link.calls.map((c) => c.operationName), ['ProviderList', 'ProviderList']);
    expect(link.calls[0].variables, {
      'input': {'provider': 'cy:elementTypes', 'renderer': 'elementType', 'search': 'gr', 'page': 0}
    });
    expect(link.calls[1].variables, {
      'input': {'provider': 'addressesOfEmployer', 'renderer': 'addressCaption', 'page': 2, 'size': 10}
    });
    expect(link.calls[0].document, contains('providerList(input: \$input)'));
  });

  test('no answer: the query throws', () async {
    installFakeGraphQl((op, vars) => null);
    await expectLater(
        const GraphQlListQuery().list(const ProviderList('persons', 'countryCaption')), throwsException);
  });
}
