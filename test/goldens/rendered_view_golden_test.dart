@Tags(['golden'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:cyrodracs_frontend/core/rendered.dart';
import 'package:cyrodracs_frontend/core/tokens.dart';
import 'package:cyrodracs_frontend/theme/token_theme.dart';
import 'package:cyrodracs_frontend/widgets/grid/trina_grid_theme.dart';
import 'package:cyrodracs_frontend/widgets/rendered/rendered_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bootstrap5/flutter_bootstrap5.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trina_grid/trina_grid.dart';

/// Goldens of RenderedView (renderables.md RN2.2, RN2.9, RN8; phase 1b-1),
/// light only (the library has no dark theme yet, duck 13): every display
/// leaf in every tone, and leaves beside text in a real 44 px grid cell.
/// Hand-written transport JSON in the shape of the server's Filled JSON.
/// Fonts and theme as in `gallery_golden_test.dart`. Update: `flutter test
/// --update-goldens test/goldens/rendered_view_golden_test.dart`.
void main() {
  setUpAll(() async {
    final dir = '${Directory.current.path}/test/goldens/fonts';
    Future<ByteData> bytes(String file) async =>
        ByteData.sublistView(await File('$dir/$file').readAsBytes());
    final roboto = FontLoader('Roboto');
    for (final f in ['Roboto-Light.ttf', 'Roboto-Regular.ttf', 'Roboto-Italic.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']) {
      roboto.addFont(bytes(f));
    }
    await roboto.load();
    await (FontLoader('MaterialIcons')..addFont(bytes('MaterialIcons-Regular.otf'))).load();
  });

  ThemeData theme() {
    final t = tokenThemeData(DesignTokens.standard, ScreenData.fallBack());
    const r = TextStyle(fontFamily: 'Roboto');
    const families = TextTheme(
      displayLarge: r, displayMedium: r, displaySmall: r,
      headlineLarge: r, headlineMedium: r, headlineSmall: r,
      titleLarge: r, titleMedium: r, titleSmall: r,
      bodyLarge: r, bodyMedium: r, bodySmall: r,
      labelLarge: r, labelMedium: r, labelSmall: r,
    );
    return t.copyWith(textTheme: families.merge(t.textTheme));
  }

  Future<ui.Image> picture(WidgetTester tester, Key key) =>
      (RendererBinding.instance.renderViews.first.debugLayer! as OffsetLayer).toImage(tester.getRect(find.byKey(key)));

  Future<void> pumpPage(WidgetTester tester, Widget child, {Size size = const Size(900, 700)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme(),
      home: Scaffold(body: Align(alignment: Alignment.topLeft, child: child)),
    ));
    await tester.pumpAndSettle();
  }

  const tones = ['NEUTRAL', 'PRIMARY', 'SUCCESS', 'WARNING', 'ERROR'];
  const kinds = ['Badge', 'Chip', 'StatusDot'];

  Map<String, Object?> leafTree(String kind, String tone, String word) => {
        'plain': word,
        'filled': {
          'v': 1,
          'kind': 'EntityRenderer',
          'code': 'leaf',
          'children': [
            {'kind': kind, 'code': 'leaf', 'tone': tone, 'children': [word]},
          ],
        },
      };

  testWidgets('every display leaf in every tone (page)', (tester) async {
    const key = ValueKey('leaves');
    await pumpPage(
      tester,
      Padding(
        key: key,
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          for (final kind in kinds)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(width: 80, child: Text(kind)),
                for (final tone in tones)
                  Padding(
                    padding: const EdgeInsets.only(right: 16),
                    child: RenderedView.fromJson(leafTree(kind, tone, tone.toLowerCase()), context: RenderContext.page),
                  ),
              ]),
            ),
        ]),
      ),
    );
    for (final tone in tones) {
      expect(find.text(tone.toLowerCase()), findsNWidgets(3));
    }
    await expectLater(picture(tester, key), matchesGoldenFile('rendered/leaves.png'));
  });

  testWidgets('leaves beside text in a 44 px grid cell: one line, the run ends in "…"', (tester) async {
    tester.view.physicalSize = const Size(720, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final cases = <Map<String, Object?>>[
      {
        'plain': 'Jazz Nights · 2026 · free',
        'filled': {
          'v': 1, 'kind': 'EntityRenderer', 'code': 'eventCaption',
          'children': ['Jazz Nights · 2026', {'kind': 'Badge', 'code': 'free', 'tone': 'SUCCESS', 'children': ['free']}],
        },
      },
      {
        'plain': 'Berger & Söhne · organisation · active',
        'filled': {
          'v': 1, 'kind': 'EntityRenderer', 'code': 'contactCell',
          'children': [
            'Berger & Söhne',
            {'kind': 'Chip', 'code': 'kind', 'tone': 'PRIMARY', 'children': ['organisation']},
            {'kind': 'StatusDot', 'code': 'active', 'tone': 'SUCCESS', 'children': ['active']},
          ],
        },
      },
      {
        'plain': 'Schachgasse 1, 1010 Wien, Austria · Konzerthaus am Ring, second entrance · new',
        'filled': {
          'v': 1, 'kind': 'EntityRenderer', 'code': 'long',
          'children': [
            'Schachgasse 1, 1010 Wien, Austria · Konzerthaus am Ring, second entrance',
            {'kind': 'Badge', 'code': 'new', 'tone': 'PRIMARY', 'children': ['new']},
          ],
        },
      },
      {
        'plain': 'Jazz Nights · free · 2026',
        'filled': {
          'v': 1, 'kind': 'EntityRenderer', 'code': 'between',
          'children': ['Jazz Nights · ', {'kind': 'Badge', 'code': 'free', 'tone': 'NEUTRAL', 'children': ['free']}, '2026'],
        },
      },
    ];
    TrinaColumn column(String field) => TrinaColumn(
          title: field,
          field: field,
          type: TrinaColumnType.text(),
          width: 420,
          minWidth: 420,
          enableSorting: false,
          enableContextMenu: false,
          enableColumnDrag: false,
          enableDropToResize: false,
          suppressedAutoSize: true,
          renderer: (ctx) => Align(
            alignment: AlignmentDirectional.centerStart,
            child: RenderedView.fromJson(cases[ctx.rowIdx]),
          ),
        );
    const key = ValueKey('grid');
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme(),
      home: Scaffold(
        body: SizedBox(
          key: key,
          width: 440,
          height: 44 + 45 * cases.length + 8,
          child: TrinaGrid(
            columns: [column('cell')],
            rows: [for (var i = 0; i < cases.length; i++) TrinaRow(cells: {'cell': TrinaCell(value: i)})],
            configuration: trinaGridConfigForApp(columnHeight: kTrinaColumnHeightNoFilter),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'no overflow');
    final long = tester.widget<Text>(find.textContaining('Konzerthaus'));
    expect(long.maxLines, 1);
    expect(long.overflow, TextOverflow.ellipsis);
    await expectLater(picture(tester, key), matchesGoldenFile('rendered/leaves_cell.png'));
  });
}
