import 'package:cyrodracs_frontend/core/tokens.dart';
import 'package:cyrodracs_frontend/theme/token_theme.dart';
import 'package:cyrodracs_frontend/widgets/display/tone_marks.dart';
import 'package:cyrodracs_frontend/widgets/grid/rendered_cell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bootstrap5/flutter_bootstrap5.dart';
import 'package:flutter_test/flutter_test.dart';

/// A list or table cell of a renderer column (renderables.md RN7.1, RN8;
/// phase 1b-8): the row keeps the plain string under the column key, the
/// tree travels beside it under `@filled`; a cell with a tree draws it in
/// context cell with the plain string as tooltip and screen-reader label,
/// a cell without one keeps today's text.
void main() {
  final row = <String, dynamic>{
    'id': 7,
    'kind': 'ORGANISATION',
    'name': 'Berger & Söhne',
    '@filled': {
      'kind': {
        'v': 1,
        'kind': 'EntityRenderer',
        'code': 'contactKindBadge',
        'children': [
          {
            'kind': 'Badge',
            'code': 'kind',
            'tone': 'PRIMARY',
            'children': ['ORGANISATION']
          }
        ],
      },
    },
  };

  test('a column with a tree gives its rendered value, the others none', () {
    final kind = renderedCellValue(row, 'kind');
    expect(kind, isNotNull);
    expect(kind!.plain, 'ORGANISATION');
    expect(kind.drawableTree?.code, 'contactKindBadge');
    expect(renderedCellValue(row, 'name'), isNull, reason: 'a text-only cell travels as before');
    expect(renderedCellValue({'id': 1, 'kind': 'PERSON'}, 'kind'), isNull, reason: 'no @filled: no tree');
    expect(renderedCellValue(null, 'kind'), isNull);
  });

  testWidgets('the cell draws the tree; tooltip and label are the plain string', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(
        theme: tokenThemeData(DesignTokens.standard, ScreenData.fallBack()),
        home: Scaffold(body: SizedBox(width: 200, height: 40, child: RenderedCell(renderedCellValue(row, 'kind')!)))));
    expect(find.descendant(of: find.byType(ToneBadgeBox), matching: find.text('ORGANISATION')), findsOneWidget);
    expect(tester.widget<Tooltip>(find.byType(Tooltip)).message, 'ORGANISATION');
    expect(find.bySemanticsLabel('ORGANISATION'), findsOneWidget);
    handle.dispose();
  });
}
