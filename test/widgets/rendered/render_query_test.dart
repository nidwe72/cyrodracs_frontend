// The render query in the binding (renderables.md RN8; phase 1b-7):
// RenderQuery sends Render, RenderList and Renderers and reads their
// answers into RenderedRecord, RenderedRecordPage and RendererSummary; the
// trace's pieces are read from nodes and spans.
import 'package:cyrodracs_frontend/core.dart';
import 'package:cyrodracs_frontend/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_graphql.dart';

void main() {
  final card = {
    'renderer': 'contactCard',
    'recordId': 3,
    'context': 'PAGE',
    'plain': 'Chess Club Graz · Part of: Austrian Chess Federation',
    'trace': true,
    'filled': {
      'v': 1,
      'kind': 'EntityRenderer',
      'code': 'contactCard',
      'children': [
        {
          'kind': 'run',
          'spans': [
            {'text': 'Chess Club Graz', 'role': 'title', 'pieces': ['header', 'name']},
          ],
        },
        {
          'kind': 'Badge',
          'code': 'club',
          'tone': 'SUCCESS',
          'pieces': ['club'],
          'children': ['club'],
        },
      ],
    },
  };

  test('render sends the renderer, record, context and trace and reads the drawn record', () async {
    final link = installFakeGraphQl((op, vars) => op == 'Render' ? {'render': card} : null);
    final r = await const RenderQuery().render(renderer: 'contactCard', recordId: 3, trace: true);
    expect(link.calls.single.variables, {'renderer': 'contactCard', 'recordId': 3, 'context': 'PAGE', 'trace': true});
    expect(link.calls.single.document, contains('render(renderer: \$renderer, recordId: \$recordId'));
    expect(r!.renderer, 'contactCard');
    expect(r.recordId, 3);
    expect(r.context, RenderContext.page);
    expect(r.trace, isTrue);
    expect(r.value.plain, 'Chess Club Graz · Part of: Austrian Chess Federation');
    final tree = r.value.drawableTree!;
    expect(tree.pieces, isNull, reason: 'the root names no piece');
    final run = tree.children[0] as FilledNode;
    expect(run.pieces, isNull);
    expect(run.spanPieces, [
      ['header', 'name']
    ]);
    expect((tree.children[1] as FilledNode).pieces, ['club']);
  });

  test('render of an unknown record is null', () async {
    installFakeGraphQl((op, vars) => {'render': null});
    expect(await const RenderQuery().render(renderer: 'contactCard', recordId: 999, context: RenderContext.cell), isNull);
  });

  test('list pages the records; renderers lists the stored renderers', () async {
    final link = installFakeGraphQl((op, vars) => switch (op) {
          'RenderList' => {
              'renderList': {
                'totalCount': 41,
                'page': 0,
                'pageSize': 2,
                'items': [
                  {'renderer': 'contactName', 'recordId': 1, 'context': 'PLAIN', 'plain': 'Austrian Chess Federation'},
                  {'renderer': 'contactName', 'recordId': 2, 'context': 'PLAIN', 'plain': 'Berger & Söhne'},
                ],
              }
            },
          'Renderers' => {
              'appConfig': {
                'entityRenderers': [
                  {'code': 'contactName', 'entityType': 'CONTACT', 'hasTree': true},
                  {'code': 'old', 'entityType': 'CONTACT', 'hasTree': false},
                ]
              }
            },
          _ => null,
        });
    final page = await const RenderQuery().list(renderer: 'contactName', size: 2);
    expect(link.calls.single.variables, {'renderer': 'contactName', 'context': 'PLAIN', 'page': 0, 'size': 2});
    expect(page.totalCount, 41);
    expect(page.pageSize, 2);
    expect([for (final i in page.items) '${i.recordId} ${i.value.plain} ${i.context.name}'],
        ['1 Austrian Chess Federation plain', '2 Berger & Söhne plain']);

    final renderers = await const RenderQuery().renderers();
    expect([for (final r in renderers) '${r.code}/${r.entityType}/${r.hasTree}'], ['contactName/CONTACT/true', 'old/CONTACT/false']);
  });

  test('the server names of the contexts', () {
    expect([for (final c in RenderContext.values) c.serverName], ['CELL', 'PLAIN', 'PAGE']);
    expect(RenderContext.fromServerName('CELL'), RenderContext.cell);
    expect(RenderContext.fromServerName('cell'), isNull);
  });
}
