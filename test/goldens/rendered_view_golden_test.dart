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

/// Goldens of RenderedView (renderables.md RN2.2, RN2.3, RN2.9, RN4, RN8;
/// phases 1b-1 and 1b-2), light only (the library has no dark theme yet,
/// duck 13): every display leaf in every tone, leaves beside text in a real
/// 44 px grid cell, boxes horizontal and vertical with stretch, spacing and
/// hints (page), boxes in a cell on one line, the unknown-kind fallback, and
/// the gallery of all of them (`rendered/gallery_1b.png`, the picture of the
/// looks review); Each (phase 1b-4, `rendered/each.png`): chips that wrap,
/// lines in a VBox, show as text, "+n more", the empty slot, and the same in
/// 44 px cells.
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

  Map<String, Object?> tree(String code, List<Object> children, {Map<String, Object?>? layout, String? plain}) => {
        'plain': plain ?? code,
        'filled': {
          'v': 1,
          'kind': 'EntityRenderer',
          'code': code,
          if (layout != null) 'layout': layout,
          'children': children,
        },
      };
  Map<String, Object?> leaf(String kind, String tone, String word, {Map<String, Object?>? hints}) =>
      {'kind': kind, 'code': word, 'tone': tone, if (hints != null) 'hints': hints, 'children': [word]};
  Map<String, Object?> hbox({String spacing = 'small', String margins = 'none', String alignment = 'center'}) =>
      {'kind': 'HBoxLayout', 'spacing': spacing, 'margins': margins, 'alignment': alignment, 'wrap': false};
  Map<String, Object?> vbox({String spacing = 'small', String margins = 'none', String alignment = 'start'}) =>
      {'kind': 'VBoxLayout', 'spacing': spacing, 'margins': margins, 'alignment': alignment};
  Map<String, Object?> box(String code, Map<String, Object?> layout, List<Object> children,
          {Map<String, Object?>? hints}) =>
      {'kind': 'Box', 'code': code, 'layout': layout, if (hints != null) 'hints': hints, 'children': children};
  const stretch = {'kind': 'Stretch', 'code': 'push', 'children': <Object>[]};
  Map<String, Object?> spacing(String size) => {'kind': 'Spacing', 'code': 'gap', 'size': size, 'children': <Object>[]};

  // ---- sections (each a test of its own, all together the gallery) ----

  Widget caption(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(text, style: const TextStyle(fontSize: 12, color: Color(0xFF6C757D))),
      );
  Widget frame(Widget child, {double width = 420}) => Container(
        width: width,
        decoration: BoxDecoration(border: Border.all(color: const Color(0xFFCED4DA))),
        padding: const EdgeInsets.all(8),
        child: child,
      );

  Widget leavesSection() => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        for (final kind in kinds)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(width: 80, child: Text(kind)),
              for (final tone in tones)
                Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: RenderedView.fromJson(tree('leaf', [leaf(kind, tone, tone.toLowerCase())]),
                      context: RenderContext.page),
                ),
            ]),
          ),
      ]);

  final boxCases = <String, Map<String, Object?>>{
    'HBox: text, Stretch, Badge (the badge pushed to the end)': tree('push', [
      'Jazz Nights · 2026',
      stretch,
      leaf('Badge', 'SUCCESS', 'free'),
    ]),
    'VBox (spacing small): title, Spacing large, HBox of Chip and StatusDot, text': tree('card', [
      'Berger & Söhne',
      spacing('large'),
      box('marks', hbox(spacing: 'medium'), [leaf('Chip', 'PRIMARY', 'organisation'), leaf('StatusDot', 'SUCCESS', 'active')]),
      'Hauptstraße 12, 1010 Wien',
    ], layout: vbox()),
    'HBox (spacing medium, margins small): Box with hint stretch 1, Badge': tree('stretchHint', [
      box('left', vbox(spacing: 'extraSmall'), ['Summer party', '2026-07-03'], hints: {'stretch': 1}),
      leaf('Badge', 'WARNING', 'few seats'),
    ], layout: hbox(spacing: 'medium', margins: 'small')),
    'HBox (alignment center): VBox of two lines, Badge with hint alignment start (top)': tree('alignHint', [
      box('lines', vbox(spacing: 'none'), ['Autumn hike', 'Alpine Hiking Association']),
      leaf('Badge', 'NEUTRAL', 'top', hints: {'stretch': 0, 'alignment': 'start'}),
      leaf('Badge', 'PRIMARY', 'centre'),
    ]),
    'VBox (alignment center): text, Chip': tree('centred', ['Jazz Nights', leaf('Chip', 'SUCCESS', 'free')],
        layout: vbox(alignment: 'center')),
  };

  Widget boxesSection() => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        for (final e in boxCases.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              caption(e.key),
              frame(RenderedView.fromJson(e.value, context: RenderContext.page)),
            ]),
          ),
      ]);

  final cellCasesOf1b = <Map<String, Object?>>[
    tree('eventCaption', ['Jazz Nights · 2026', leaf('Badge', 'SUCCESS', 'free')], plain: 'Jazz Nights · 2026 · free'),
    tree('contactCell', ['Berger & Söhne', leaf('Chip', 'PRIMARY', 'organisation'), leaf('StatusDot', 'SUCCESS', 'active')],
        plain: 'Berger & Söhne · organisation · active'),
    tree('long', [
      'Schachgasse 1, 1010 Wien, Austria · Konzerthaus am Ring, second entrance',
      leaf('Badge', 'PRIMARY', 'new'),
    ], plain: 'Schachgasse 1, 1010 Wien, Austria · Konzerthaus am Ring, second entrance · new'),
    tree('between', ['Jazz Nights · ', leaf('Badge', 'NEUTRAL', 'free'), '2026'], plain: 'Jazz Nights · free · 2026'),
    // phase 1b-2: a VBox in a cell is one line; a Stretch pushes to the end
    tree('vboxInCell', [
      box('lines', vbox(), ['Autumn hike', 'Alpine Hiking Association', leaf('Badge', 'WARNING', 'no date')]),
    ], plain: 'Autumn hike · Alpine Hiking Association · no date'),
    tree('stretchInCell', ['Summer party · 2026', stretch, leaf('Chip', 'SUCCESS', 'free')], plain: 'Summer party · 2026 · free'),
    // a kind this library does not know: the whole tree as the plain string
    tree('unknown', ['Jazz Nights · 2026', {'kind': 'Gauge', 'code': 'g', 'children': ['80 %']}],
        plain: 'Jazz Nights · 2026 · 80 %'),
  ];

  Map<String, Object?> each(String code, List<Object> children, {Map<String, Object?>? layout}) => {
        'kind': 'Each',
        'code': code,
        'layout': layout ?? {...hbox(), 'wrap': true},
        'children': children,
      };
  Map<String, Object?> chip(String word) => leaf('Chip', 'NEUTRAL', word);
  final noTags = {'kind': 'EachEmpty', 'code': 'tags_empty', 'layout': hbox(), 'children': ['no tags']};
  final manyTags = [for (final t in ['VIP', 'Board', 'Partner', 'Press', 'Supplier', 'Member', 'Volunteer']) chip(t)];

  final eachCases = <String, Map<String, Object?>>{
    'Each of chips (contact 12): name, then the tags in a row': tree('contactTags', [
      'Berger, Karl',
      each('tags', [chip('VIP'), chip('Board')]),
    ], plain: 'Berger, Karl · VIP, Board'),
    'Each of seven chips in a narrow card: the row wraps': tree('wrap', [
      each('tags', manyTags),
    ], plain: 'VIP, Board, Partner, Press, Supplier, Member, Volunteer'),
    'Each of address lines in a VBox (contact 1)': tree('contactAddresses', [
      'Austrian Chess Federation',
      each('addresses', ['Schachgasse 1, Wien', 'Postfach 12, Wien'], layout: vbox(spacing: 'extraSmall')),
    ], layout: vbox(), plain: 'Austrian Chess Federation · Schachgasse 1, Wien, Postfach 12, Wien'),
    'Each shown as text, max 2: one run with "+n more"': tree('asText', [
      'Berger, Karl · ',
      each('tags', ['VIP, Board +5 more']),
    ], plain: 'Berger, Karl · VIP, Board +5 more'),
    'Each of chips, max 2: the rest as words': tree('more', [
      each('tags', [chip('VIP'), chip('Board'), '+5 more']),
    ], plain: 'VIP, Board +5 more'),
    'Empty list (contact 20): the empty slot "no tags"': tree('empty', [
      'Leitner, Lukas',
      each('tags', [noTags]),
    ], plain: 'Leitner, Lukas · no tags'),
  };

  Widget eachSection() => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        for (final e in eachCases.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              caption(e.key),
              frame(RenderedView.fromJson(e.value, context: RenderContext.page),
                  width: e.key.contains('narrow') ? 240 : 420),
            ]),
          ),
      ]);

  Widget cellSection(Key key, [List<Map<String, Object?>>? cases]) {
    final cellCases = cases ?? cellCasesOf1b;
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
            child: RenderedView.fromJson(cellCases[ctx.rowIdx]),
          ),
        );
    return SizedBox(
      key: key,
      width: 440,
      height: 44 + 45 * cellCases.length + 8,
      child: TrinaGrid(
        columns: [column('cell')],
        rows: [for (var i = 0; i < cellCases.length; i++) TrinaRow(cells: {'cell': TrinaCell(value: i)})],
        configuration: trinaGridConfigForApp(columnHeight: kTrinaColumnHeightNoFilter),
      ),
    );
  }

  testWidgets('every display leaf in every tone (page)', (tester) async {
    const key = ValueKey('leaves');
    await pumpPage(tester, Padding(key: key, padding: const EdgeInsets.all(12), child: leavesSection()));
    for (final tone in tones) {
      expect(find.text(tone.toLowerCase()), findsNWidgets(3));
    }
    await expectLater(picture(tester, key), matchesGoldenFile('rendered/leaves.png'));
  });

  testWidgets('boxes horizontal and vertical with stretch, spacing and hints (page)', (tester) async {
    const key = ValueKey('boxes');
    await pumpPage(tester, Padding(key: key, padding: const EdgeInsets.all(12), child: boxesSection()));
    expect(tester.takeException(), isNull);
    // the Stretch pushes the badge to the end of the 420 px frame (8 px padding)
    final frameRight = tester.getTopLeft(find.byKey(key)).dx + 12 + 420 - 1 - 8;
    expect(tester.getRect(find.text('free').first).right, closeTo(frameRight - 8, 1), reason: 'badge padding 8');
    // the hint alignment start puts "top" above "centre"
    expect(tester.getTopLeft(find.text('top')).dy, lessThan(tester.getTopLeft(find.text('centre')).dy));
    await expectLater(picture(tester, key), matchesGoldenFile('rendered/boxes.png'));
  });

  testWidgets('a 44 px grid cell: leaves and boxes on one line, "…", the unknown-kind fallback', (tester) async {
    tester.view.physicalSize = const Size(720, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    const key = ValueKey('grid');
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme(),
      home: Scaffold(body: Align(alignment: Alignment.topLeft, child: cellSection(key))),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'no overflow');
    final long = tester.widget<Text>(find.textContaining('Konzerthaus'));
    expect(long.maxLines, 1);
    expect(long.overflow, TextOverflow.ellipsis);
    // the VBox in a cell: one line
    expect(tester.getTopLeft(find.text('Autumn hike')).dy, tester.getTopLeft(find.text('Alpine Hiking Association')).dy);
    expect(find.text('Jazz Nights · 2026 · 80 %'), findsOneWidget, reason: 'unknown kind: the plain string');
    await expectLater(picture(tester, key), matchesGoldenFile('rendered/cell_1b.png'));
  });

  testWidgets('Each: chips that wrap, lines, text, +n more, the empty slot (page and cell)', (tester) async {
    const key = ValueKey('each');
    await pumpPage(
      tester,
      Container(
        key: key,
        color: Colors.white,
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          eachSection(),
          caption('The same in 44 px list cells (context cell): one line'),
          cellSection(const ValueKey('eachGrid'), eachCases.values.toList()),
        ]),
      ),
      size: const Size(900, 1100),
    );
    expect(tester.takeException(), isNull, reason: 'no overflow');
    // page: the seven chips wrap onto a second line in the narrow card; in a cell they stay on one line
    final vip = find.text('Volunteer');
    expect(tester.getTopLeft(vip.first).dy, greaterThan(tester.getTopLeft(find.text('Supplier').first).dy));
    expect(tester.getTopLeft(vip.last).dy, closeTo(tester.getTopLeft(find.text('Supplier').last).dy, 1));
    expect(find.text('no tags'), findsNWidgets(2));
    await expectLater(picture(tester, key), matchesGoldenFile('rendered/each.png'));
  });

  testWidgets('the gallery of all new pieces (looks review of 1b)', (tester) async {
    const key = ValueKey('gallery');
    Widget heading(String text) => Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 8),
          child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        );
    await pumpPage(
      tester,
      Container(
        key: key,
        color: Colors.white,
        padding: const EdgeInsets.all(16),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            heading('Display leaves, every tone (context page)'),
            leavesSection(),
            heading('In a 44 px list cell (context cell)'),
            cellSection(const ValueKey('galleryGrid')),
          ]),
          const SizedBox(width: 32),
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            heading('Boxes (context page)'),
            boxesSection(),
          ]),
        ]),
      ),
      size: const Size(1100, 900),
    );
    expect(tester.takeException(), isNull);
    await expectLater(picture(tester, key), matchesGoldenFile('rendered/gallery_1b.png'));
  });
}
