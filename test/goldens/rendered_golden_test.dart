@Tags(['golden'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:cyrodracs_frontend/core/rendered.dart';
import 'package:cyrodracs_frontend/core/tokens.dart';
import 'package:cyrodracs_frontend/theme/token_theme.dart';
import 'package:cyrodracs_frontend/widgets/grid/trina_grid_adapter.dart';
import 'package:cyrodracs_frontend/widgets/grid/trina_grid_theme.dart';
import 'package:cyrodracs_frontend/widgets/rendered/rendered_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bootstrap5/flutter_bootstrap5.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trina_grid/trina_grid.dart';

/// Goldens of RenderedText (renderables.md RN8, phase 1a-4), light only
/// (no dark theme yet): the transport JSON drawn in a real grid cell
/// (context cell) and in a plain place, each next to today's template text
/// with the same words, which must be pixel-equal. Fonts and theme as in
/// `gallery_golden_test.dart`. Update: `flutter test --update-goldens
/// test/goldens/rendered_golden_test.dart`.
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

  // Hand-written transport JSON (the shape of phase 1a-3); today's cell
  // shows the same words as its template text.
  const cases = <String, Map<String, Object?>>{
    'long': {'plain': 'Schachgasse 1, 1010 Wien, Austria · Konzerthaus am Ring, second entrance'},
    'short': {'plain': 'Jazz Nights · 2026'},
    'optionalGroup': {'plain': 'Schachgasse 1, 1010 Wien (no country)'},
    'empty': {'plain': ''},
    // A tree only of text (a server may send one; tolerated) and a tree
    // with a kind this library does not know (a newer server): the words
    'textTree': {
      'plain': 'Jazz Nights · 2026',
      'filled': {'v': 1, 'kind': 'EntityRenderer', 'code': 'eventCaption', 'children': ['Jazz Nights · 2026']},
    },
    'unknownKind': {
      'plain': 'Jazz Nights · 2026 · free',
      'filled': {
        'v': 1, 'kind': 'EntityRenderer', 'code': 'eventCaption',
        'children': ['Jazz Nights · 2026', {'kind': 'Gauge', 'code': 'free', 'tone': 'SUCCESS', 'children': ['free']}],
      },
    },
  };
  final names = cases.keys.toList();

  Future<Uint8List> pixels(WidgetTester tester, Rect rect) async {
    final layer = RendererBinding.instance.renderViews.first.debugLayer! as OffsetLayer;
    return (await tester.runAsync(() async {
      final image = await layer.toImage(rect);
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      return data!.buffer.asUint8List();
    }))!;
  }

  Future<ui.Image> picture(Rect rect) =>
      (RendererBinding.instance.renderViews.first.debugLayer! as OffsetLayer).toImage(rect);

  testWidgets('context cell: a grid cell of RenderedText equals today\'s cell with the same text', (tester) async {
    tester.view.physicalSize = const Size(720, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    TrinaColumn column(String field, TrinaColumnRenderer renderer) => TrinaColumn(
          title: field,
          field: field,
          type: TrinaColumnType.text(),
          width: 350,
          minWidth: 350,
          enableSorting: false,
          enableContextMenu: false,
          enableColumnDrag: false,
          enableDropToResize: false,
          suppressedAutoSize: true,
          renderer: renderer,
        );
    // Today: the grid's default cell renderer on the template text
    Widget today(TrinaColumnRendererContext ctx) =>
        KeyedSubtree(key: ValueKey('today.${names[ctx.rowIdx]}'), child: defaultCellRenderer(ctx));
    // New: the same cell with RenderedText in place of the Text
    Widget filled(TrinaColumnRendererContext ctx) {
      final value = RenderedValue.fromJson(cases[names[ctx.rowIdx]]);
      return KeyedSubtree(
        key: ValueKey('filled.${names[ctx.rowIdx]}'),
        child: Tooltip(
          message: value.plain,
          waitDuration: const Duration(milliseconds: 600),
          child: Align(alignment: AlignmentDirectional.centerStart, child: RenderedText(value)),
        ),
      );
    }

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme(),
      home: Scaffold(
        body: SizedBox(
          key: const ValueKey('grid'),
          width: 700,
          height: 44 + 45 * cases.length + 8,
          child: TrinaGrid(
            columns: [column('today', today), column('filled', filled)],
            rows: [
              for (final n in names)
                TrinaRow(cells: {
                  'today': TrinaCell(value: cases[n]!['plain']),
                  'filled': TrinaCell(value: n),
                }),
            ],
            configuration: trinaGridConfigForApp(columnHeight: kTrinaColumnHeightNoFilter),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    for (final n in names) {
      final a = tester.getRect(find.byKey(ValueKey('today.$n')));
      final b = tester.getRect(find.byKey(ValueKey('filled.$n')));
      expect(b.size, a.size, reason: n);
      expect(await pixels(tester, b), await pixels(tester, a), reason: '$n: RenderedText and today\'s cell differ');
    }
    expect(find.descendant(of: find.byKey(const ValueKey('filled.unknownKind')), matching: find.text('Jazz Nights · 2026 · free')),
        findsOneWidget, reason: 'unknown kind: the plain string');
    await expectLater(picture(tester.getRect(find.byKey(const ValueKey('grid')))),
        matchesGoldenFile('rendered/cell.png'));
  });

  testWidgets('context plain: RenderedText equals a Text with the same words', (tester) async {
    tester.view.physicalSize = const Size(640, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    const plainCases = <String, Map<String, Object?>>{
      'long': {'plain': 'Schachgasse 1, 1010 Wien, Austria · Konzerthaus am Ring, second entrance'},
      'optionalGroup': {'plain': 'Schachgasse 1, 1010 Wien (no country)'},
      'lines': {'plain': 'Jazz: first line\nsecond'},
      'empty': {'plain': ''},
    };
    Widget pair(String n, Map<String, Object?> json) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 220, child: KeyedSubtree(key: ValueKey('today.$n'), child: Text(json['plain']! as String))),
            const SizedBox(width: 16),
            SizedBox(
                width: 220,
                child: KeyedSubtree(
                    key: ValueKey('filled.$n'), child: RenderedText.fromJson(json, context: RenderContext.plain))),
          ]),
        );
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme(),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: Padding(
            key: const ValueKey('plain'),
            padding: const EdgeInsets.all(8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final e in plainCases.entries) pair(e.key, e.value),
            ]),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    for (final n in plainCases.keys) {
      final a = tester.getRect(find.byKey(ValueKey('today.$n')));
      final b = tester.getRect(find.byKey(ValueKey('filled.$n')));
      expect(b.size, a.size, reason: n);
      if (a.isEmpty) continue;
      expect(await pixels(tester, b), await pixels(tester, a), reason: '$n: RenderedText and Text differ');
    }
    await expectLater(picture(tester.getRect(find.byKey(const ValueKey('plain')))),
        matchesGoldenFile('rendered/plain.png'));
  });
}
