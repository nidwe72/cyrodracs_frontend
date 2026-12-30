@Tags(['golden'])
library;

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cyrodracs_frontend/core/rendered.dart';
import 'package:cyrodracs_frontend/core/tokens.dart';
import 'package:cyrodracs_frontend/theme/token_theme.dart';
import 'package:cyrodracs_frontend/widgets/grid/rendered_cell.dart';
import 'package:cyrodracs_frontend/widgets/grid/trina_grid_adapter.dart';
import 'package:cyrodracs_frontend/widgets/grid/trina_grid_theme.dart';
import 'package:cyrodracs_frontend/widgets/rendered/icon_names.dart';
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
/// Step 2a (phase R2A, RN14): `rendered/grid.png` (a GridLayout with
/// weights, a span that starts a row, a separator across a row),
/// `rendered/groups.png` (Group frames card with and without a tone strip,
/// line, none, collapsible open and closed), `rendered/alerts.png` (the five
/// Alert tones), `rendered/cell_2a.png` (44 px cells with a melted Group and
/// Alert, from the server's goldens) and `rendered/gallery_2a.png` (the
/// looks review: the reduced contact cards and the event exactly as the
/// demo's server goldens send them, `test/fixtures/rendered_r2a_cards.json`,
/// copied from `cyrodracs_demo/src/test/resources/renderer/r2a-goldens.json`).
/// Step 2b (phase R2B): `rendered/forms.png` (FormLayout with "–", a Ref
/// row, spanBothColumns), `rendered/images.png` (sizes, shapes, keepSpace,
/// broken and refused links), `rendered/roles.png` (title and caption in
/// one run, icons with tone and alt text, a title on a tone),
/// `rendered/cell_2b.png` (44 px cells after fix 4a: the full cards as one
/// flowing line, a title in a cell, chips cut at the edge; replaces
/// `cell_2a.png`) and `rendered/gallery_2b.png` (the looks review, with the
/// full cards of the server goldens and the icon list; replaces
/// `gallery_2a.png`).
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
    // the VBox in a cell: one line, one flowing text (fix 4a of R2B)
    expect(find.textContaining(RegExp('Autumn hike.*Alpine Hiking Association')), findsOneWidget);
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
    expect(find.text('no tags'), findsOneWidget, reason: 'the page; in the cell it is part of the line');
    expect(find.textContaining('no tags'), findsNWidgets(3), reason: 'the page, the caption and the cell line');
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

  // ---- step 2a (phase R2A): grid, groups, alerts, separators ----

  Map<String, Object?> cell(int row, int column, int span, List<Object> children, {String? alignment}) => {
        'kind': 'cell',
        'row': row,
        'column': column,
        'span': span,
        if (alignment != null) 'alignment': alignment,
        'children': children,
      };
  Map<String, Object?> separator({String direction = 'horizontal', String spacing = 'none'}) =>
      {'kind': 'Separator', 'code': 's', 'spacing': spacing, 'direction': direction, 'children': <Object>[]};
  Map<String, Object?> gridLayout(int columns, {List<int>? weights, String spacing = 'small'}) => {
        'kind': 'GridLayout',
        'columns': columns,
        if (weights != null) 'columnWeights': weights,
        'spacing': spacing,
        'margins': 'none',
      };
  Map<String, Object?> slot(String kind, String code, List<Object> children, {Map<String, Object?>? layout}) =>
      {'kind': kind, 'code': code, 'layout': layout ?? (kind.endsWith('Title') ? hbox() : vbox()), 'children': children};
  Map<String, Object?> group(String code, List<Object> content,
          {String frame = 'card', String? tone, String collapsible = 'no', String? title = 'Organisation'}) =>
      {
        'kind': 'Group',
        'code': code,
        'frame': frame,
        if (tone != null) 'tone': tone,
        'collapsible': collapsible,
        'children': [
          if (title != null) slot('GroupTitle', '${code}_title', [title]),
          slot('GroupContent', '${code}_content', content),
        ],
      };
  Map<String, Object?> alert(String tone, List<Object> content, {String? title}) => {
        'kind': 'Alert',
        'code': 'a',
        'tone': tone,
        'children': [
          if (title != null) slot('AlertTitle', 'a_title', [title]),
          slot('AlertContent', 'a_content', content),
        ],
      };
  final orgFacts = ['Founded: 1920', 'Website: https://chess.example.at', 'Email: office@chess-federation.example.at'];

  final gridCases = <String, Map<String, Object?>>{
    'GridLayout, 2 columns 1 : 2: the email spans both, a separator spans a row': tree('grid', [
      {
        'kind': 'Box',
        'code': 'facts',
        'layout': gridLayout(2, weights: [1, 2]),
        'children': [
          cell(0, 0, 1, ['Founded']),
          cell(0, 1, 1, ['1920']),
          cell(1, 0, 2, ['office@chess-federation.example.at']),
          cell(2, 0, 2, [separator()]),
          cell(3, 0, 1, ['Part of']),
          cell(3, 1, 1, ['Austrian Chess Federation', leaf('Badge', 'PRIMARY', 'umbrella')]),
        ],
      },
    ]),
    'GridLayout, 3 columns: a span of 2 that does not fit starts row 1; a hidden child left no hole': tree('reflow', [
      {
        'kind': 'Box',
        'code': 'facts',
        'layout': gridLayout(3),
        'children': [
          cell(0, 0, 1, ['Chess Club Graz']),
          cell(0, 1, 2, ['Sporgasse 3, 8010 Graz']),
          cell(1, 0, 2, ['Part of: Austrian Chess Federation']),
          cell(1, 2, 1, [leaf('Chip', 'NEUTRAL', 'Member')], alignment: 'end'),
        ],
      },
    ]),
    'VBox with separators (horizontal) and an HBox with one (vertical)': tree('lines', [
      'Austrian Chess Federation (since 1920)',
      separator(),
      {
        'kind': 'Box',
        'code': 'row',
        'layout': hbox(),
        'children': ['Wien', separator(direction: 'vertical'), 'Graz', separator(direction: 'vertical'), 'Linz'],
      },
      separator(spacing: 'small'),
      'no tags',
    ], layout: vbox()),
  };

  final groupCases = <String, Map<String, Object?>>{
    'frame card, tone PRIMARY: the 4 px strip on top': tree('card', [group('org', orgFacts, tone: 'PRIMARY')], layout: vbox()),
    'frame card, no tone (or NEUTRAL): no strip': tree('plainCard', [group('org', orgFacts)], layout: vbox()),
    'frame line: a rule under the title': tree('line', [group('org', orgFacts, frame: 'line')], layout: vbox()),
    'frame none: title and content only': tree('none', [group('org', orgFacts, frame: 'none')], layout: vbox()),
    'collapsible open: the fold arrow down': tree('open',
        [group('org', ['Berger & Söhne'], collapsible: 'open', title: 'Organiser')], layout: vbox()),
    'collapsible closed: the arrow right, the content folded': tree('closed',
        [group('org', ['Berger & Söhne'], collapsible: 'closed', title: 'Organiser')], layout: vbox()),
  };

  Widget casesSection(Map<String, Map<String, Object?>> cases, {double width = 420}) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        for (final e in cases.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              caption(e.key),
              frame(RenderedView.fromJson(e.value, context: RenderContext.page), width: width),
            ]),
          ),
      ]);

  final alertCases = <String, Map<String, Object?>>{
    for (final tone in tones)
      tone: tree('alert$tone', [
        alert(tone, [tone == 'WARNING' ? 'No address yet' : 'A message in tone $tone'],
            title: tone == 'NEUTRAL' ? null : 'Title'),
      ], layout: vbox()),
  };

  final cards = (jsonDecode(File('${Directory.current.path}/test/fixtures/rendered_r2a_cards.json').readAsStringSync())
          as Map<String, Object?>)
      .map((k, v) => MapEntry(k, v as Map<String, Object?>));


  testWidgets('GridLayout: weights, spans, re-flow, separators (page)', (tester) async {
    const key = ValueKey('grid2a');
    await pumpPage(tester, Container(key: key, color: Colors.white, padding: const EdgeInsets.all(12),
        child: casesSection(gridCases)));
    expect(tester.takeException(), isNull);
    // 1 : 2 weights: "1920" starts a third of the way into the 404 px wide content
    final left = tester.getTopLeft(find.text('Founded')).dx;
    expect(tester.getTopLeft(find.text('1920')).dx - left, closeTo((404 - 8) / 3 + 8, 2));
    // the span starts row 1 below "Chess Club Graz"
    expect(tester.getTopLeft(find.text('Part of: Austrian Chess Federation')).dy,
        greaterThan(tester.getTopLeft(find.text('Chess Club Graz')).dy));
    await expectLater(picture(tester, key), matchesGoldenFile('rendered/grid.png'));
  });

  testWidgets('Group frames card / line / none, the tone strip, folding (page)', (tester) async {
    const key = ValueKey('groups');
    await pumpPage(tester, Container(key: key, color: Colors.white, padding: const EdgeInsets.all(12),
        child: casesSection(groupCases)), size: const Size(900, 1000));
    expect(tester.takeException(), isNull);
    expect(find.text('Berger & Söhne'), findsOneWidget, reason: 'the closed group folds its content');
    expect(find.byIcon(Icons.chevron_right), findsOneWidget);
    await expectLater(picture(tester, key), matchesGoldenFile('rendered/groups.png'));
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    expect(find.text('Berger & Söhne'), findsNWidgets(2), reason: 'a tap opens it');
  });

  testWidgets('the five Alert tones with their icons (page)', (tester) async {
    const key = ValueKey('alerts');
    await pumpPage(tester, Container(key: key, color: Colors.white, padding: const EdgeInsets.all(12),
        child: casesSection(alertCases)));
    expect(tester.takeException(), isNull);
    for (final icon in [Icons.info_outline, Icons.info, Icons.check_circle_outline, Icons.warning_amber, Icons.error_outline]) {
      expect(find.byIcon(icon), findsOneWidget);
    }
    await expectLater(picture(tester, key), matchesGoldenFile('rendered/alerts.png'));
  });

  // ---- step 2b (phase R2B): roles, icons, images, forms; cells after fix 4a ----

  Map<String, Object?> run(List<List<String?>> spans) => {
        'kind': 'run',
        'spans': [
          for (final sp in spans) {'text': sp[0], if (sp[1] != null) 'role': sp[1]},
        ],
      };
  Map<String, Object?> icon(String name, {String size = 'icon', String? tone, String? alt}) => {
        'kind': 'Icon',
        'code': name,
        'icon': name,
        'size': size,
        if (tone != null) 'tone': tone,
        if (alt != null) 'alt': alt,
        'children': <Object>[],
      };
  Map<String, Object?> image(String code,
          {String? url, String size = 'small', String shape = 'square', bool empty = false, String alt = ''}) =>
      {
        'kind': 'Image',
        'code': code,
        if (url != null) 'url': url,
        'size': size,
        'shape': shape,
        'fit': 'contain',
        if (empty) 'empty': true,
        'alt': alt,
        'children': <Object>[],
      };
  Map<String, Object?> row(String? label, List<Object> children, {bool empty = false, bool both = false}) => {
        'kind': 'row',
        if (label != null) 'label': label,
        if (both) 'spanBothColumns': true,
        if (empty) 'empty': true,
        'children': children,
      };
  Map<String, Object?> formBox(List<Object> rows) =>
      {'kind': 'Box', 'code': 'facts', 'layout': {'kind': 'FormLayout', 'spacing': 'small'}, 'children': rows};

  final formCases = <String, Map<String, Object?>>{
    'FormLayout (Chess Club Graz): a label column, "–" for Website and Email (they draw nothing)': tree('graz', [
      formBox([
        row('Founded', ['1898']),
        row('Website', [], empty: true),
        row('Email', [], empty: true),
        row('Part of', ['Austrian Chess Federation']),
      ]),
    ], layout: vbox(), plain: 'Founded: 1898 · Part of: Austrian Chess Federation'),
    'FormLayout: a Ref row with a chip, a separator and a row with spanBothColumns (no label)': tree('both', [
      formBox([
        row('Part of', ['Austrian Chess Federation', leaf('Badge', 'PRIMARY', 'umbrella')]),
        row('Tags', [leaf('Chip', 'NEUTRAL', 'Member'), leaf('Chip', 'NEUTRAL', 'Partner')]),
        row(null, [separator()], both: true),
        row(null, ['A long note across both columns: the club meets every Tuesday at the Sporgasse.'], both: true),
      ]),
    ], layout: vbox()),
  };

  final imageCases = <String, Map<String, Object?>>{
    'Image sizes icon 24, small 40, medium 96 (a load error shows the placeholder)': tree('sizes', [
      image('a', url: 'https://img.example.invalid/a.png', size: 'icon'),
      image('b', url: 'https://img.example.invalid/b.png'),
      image('c', url: 'https://img.example.invalid/c.png', size: 'medium'),
    ]),
    'Shapes square, rounded, circle; keepSpace (empty source): a grey box': tree('shapes', [
      image('a', empty: true, size: 'medium'),
      image('b', empty: true, size: 'medium', shape: 'rounded'),
      image('c', empty: true, size: 'medium', shape: 'circle'),
    ]),
    'In a list line: keepSpace keeps names aligned; a refused URL (http:) is the placeholder': tree('line', [
      box('l1', hbox(), [image('a', empty: true), 'Leitner, Lukas']),
      box('l2', hbox(), [image('b'), 'Berger & Söhne (refused http: link)']),
    ], layout: vbox()),
  };

  final roleCases = <String, Map<String, Object?>>{
    'One run: the name as title, "(since 1920)" as caption, on one baseline': tree('since', [
      icon('business'),
      run([['Austrian Chess Federation', 'title'], [' (since 1920)', 'caption']]),
    ], plain: 'Austrian Chess Federation (since 1920)'),
    'Body between title and caption; an icon with a tone and one with alt text': tree('mixed', [
      run([['Summer party', 'title'], [' · ', null], ['2026', 'caption']]),
      icon('event', tone: 'PRIMARY'),
      icon('warning', tone: 'WARNING', alt: 'no date'),
    ]),
    'A title role in an Alert keeps the tone\'s "on" colour': tree('alertTitle', [
      {
        'kind': 'Alert',
        'code': 'a',
        'tone': 'PRIMARY',
        'children': [
          slot('AlertTitle', 'a_title', [run([['Organisation', 'title']])]),
          slot('AlertContent', 'a_content', ['Founded 1920']),
        ],
      },
    ], layout: vbox()),
  };

  final cellCasesOf2b = <Map<String, Object?>>[
    cards['eventWithOrganiserGroup#2@CELL']!,
    cards['eventWithOrganiserGroup#7@CELL']!,
    cards['contactCard#1@CELL']!,
    cards['contactCard#3@CELL']!,
    cards['contactCard#20@CELL']!,
    tree('titleInCell', [icon('business'), run([['Austrian Chess Federation', 'title'], [' (since 1920)', 'caption']])],
        plain: 'Austrian Chess Federation (since 1920)'),
    tree('shortWithChips', ['Berger, Karl', each('tags', [chip('VIP'), chip('Board'), chip('Partner'), chip('Press'),
      chip('Supplier'), chip('Member')])], plain: 'Berger, Karl · VIP, Board, Partner, Press, Supplier, Member'),
    tree('imageInCell', [image('p', empty: true), 'Leitner, Lukas'], plain: 'Leitner, Lukas'),
    tree('gridInCell', [
      {
        'kind': 'Box',
        'code': 'facts',
        'layout': gridLayout(2, spacing: 'none'),
        'children': [cell(0, 0, 1, ['Founded: 1898']), cell(0, 1, 1, ['Part of: Austrian Chess Federation'])],
      },
    ], plain: 'Founded: 1898 · Part of: Austrian Chess Federation'),
  ];

  testWidgets('FormLayout: label column, "–", a Ref row, spanBothColumns (page)', (tester) async {
    const key = ValueKey('forms');
    await pumpPage(tester, Container(key: key, color: Colors.white, padding: const EdgeInsets.all(12),
        child: casesSection(formCases)));
    expect(tester.takeException(), isNull);
    expect(find.text('–'), findsNWidgets(2));
    expect(find.bySemanticsLabel('empty'), findsNWidgets(2), reason: 'screen readers hear "empty"');
    // the labels line up: the values start in one column
    expect(tester.getTopLeft(find.text('1898')).dx, tester.getTopLeft(find.text('Austrian Chess Federation').first).dx);
    expect(tester.getTopLeft(find.textContaining('A long note')).dx,
        lessThan(tester.getTopLeft(find.text('Member')).dx), reason: 'spanBothColumns starts at the label column');
    await expectLater(picture(tester, key), matchesGoldenFile('rendered/forms.png'));
  });

  testWidgets('Image: sizes, shapes, keepSpace, broken and refused links (page)', (tester) async {
    const key = ValueKey('images');
    await pumpPage(tester, Container(key: key, color: Colors.white, padding: const EdgeInsets.all(12),
        child: casesSection(imageCases)));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.broken_image_outlined), findsNWidgets(4), reason: 'three load errors, one refused URL');
    expect(tester.getSize(find.byType(RenderedImage).at(2)), const Size(96, 96));
    expect(tester.getTopLeft(find.text('Leitner, Lukas')).dx,
        tester.getTopLeft(find.text('Berger & Söhne (refused http: link)')).dx, reason: 'keepSpace keeps names aligned');
    await expectLater(picture(tester, key), matchesGoldenFile('rendered/images.png'));
  });

  testWidgets('text roles in one run, icons, a title on a tone (page)', (tester) async {
    const key = ValueKey('roles');
    await pumpPage(tester, Container(key: key, color: Colors.white, padding: const EdgeInsets.all(12),
        child: casesSection(roleCases)));
    expect(tester.takeException(), isNull);
    final since = tester.widget<Text>(find.textContaining('Federation (since 1920)'));
    final spans = (since.textSpan! as TextSpan).children!.cast<TextSpan>();
    expect(spans.map((s) => s.style?.fontSize), [16, 12], reason: 'title token 16, caption small 12');
    expect(find.byIcon(Icons.business), findsOneWidget);
    expect(find.bySemanticsLabel('no date'), findsOneWidget, reason: 'an icon with alt text is read');
    await expectLater(picture(tester, key), matchesGoldenFile('rendered/roles.png'));
  });

  testWidgets('44 px cells after fix 4a: one flowing line per card, "…" only at the end (server goldens)',
      (tester) async {
    tester.view.physicalSize = const Size(720, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    const key = ValueKey('cell2b');
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme(),
      home: Scaffold(body: Align(alignment: Alignment.topLeft, child: cellSection(key, cellCasesOf2b))),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'no overflow');
    expect(find.text('Organiser'), findsNothing, reason: 'melted: no title');
    expect(find.textContaining(RegExp('Autumn hike · 2024.*Alpine Hiking Association.*No date yet')), findsOneWidget,
        reason: 'event 7: one text with the melted Group and Alert');
    final federation = tester.widget<Text>(find.textContaining(RegExp(r'Austrian Chess Federation \(since 1920\).*Founded 1920')));
    expect(federation.overflow, TextOverflow.ellipsis, reason: 'one text, cut only at its end (fix 4a)');
    expect(find.byIcon(Icons.warning_amber), findsNWidgets(2), reason: 'the melted Alerts keep their tone icon');
    // a title fits the 44 px row on one line
    final title = find.textContaining('Federation (since 1920)').last;
    expect(tester.getSize(title).height, lessThanOrEqualTo(44));
    // short text: the chips follow it and are cut at the cell's edge (1b-4)
    expect(tester.getTopLeft(find.text('Member').last).dx, greaterThan(420), reason: 'beyond the edge, clipped');
    await expectLater(picture(tester, key), matchesGoldenFile('rendered/cell_2b.png'));
  });

  testWidgets('the gallery of step 2b (looks review): full cards, cells, forms, images, roles, icons', (tester) async {
    const key = ValueKey('gallery2b');
    Widget heading(String text) => Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 8),
          child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        );
    Widget card(String k) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            caption(k.replaceAll('@PAGE', ' (context page)')),
            frame(RenderedView.fromJson(cards[k], context: RenderContext.page)),
          ]),
        );
    Widget iconTable() => SizedBox(
          width: 420,
          child: Wrap(spacing: 4, runSpacing: 4, children: [
            for (final name in rendererIcons.keys)
              SizedBox(
                width: 80,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  RenderedView.fromJson(tree(name, [icon(name)]), context: RenderContext.page),
                  Text(name, style: const TextStyle(fontSize: 9, color: Color(0xFF6C757D)), overflow: TextOverflow.ellipsis),
                ]),
              ),
          ]),
        );
    await pumpPage(
      tester,
      Container(
        key: key,
        color: Colors.white,
        padding: const EdgeInsets.all(16),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            heading('The full contact cards and the event, as the server sends them'),
            for (final k in ['contactCard#1@PAGE', 'contactCard#3@PAGE', 'contactCard#20@PAGE',
              'eventWithOrganiserGroup#7@PAGE']) card(k),
            heading('44 px list cells (context cell), after fix 4a'),
            cellSection(const ValueKey('gallery2bGrid'), cellCasesOf2b),
          ]),
          const SizedBox(width: 32),
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            heading('FormLayout (read-only)'),
            casesSection(formCases),
            heading('Text roles and icons'),
            casesSection(roleCases),
          ]),
          const SizedBox(width: 32),
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            heading('Image'),
            casesSection(imageCases),
            heading('The icon list (59 names)'),
            iconTable(),
          ]),
        ]),
      ),
      size: const Size(1700, 1700),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await expectLater(picture(tester, key), matchesGoldenFile('rendered/gallery_2b.png'));
  });

  // ---- phase 3-8: Each shown as a table (renderables.md RN2.8, P28 A, P41 A) ----

  Map<String, Object?> table(List<(String, String)> rows, {String? more, bool columns = true}) => {
        'kind': 'Each',
        'code': 'addresses',
        'showAs': 'table',
        'columns': columns
            ? [
                {'code': 'col_street', 'header': 'Street'},
                {'code': 'col_city', 'header': 'City'},
              ]
            : <Object>[],
        'children': [
          for (final (street, city) in rows)
            {
              'kind': 'tableRow',
              'children': [
                {'kind': 'tableCell', 'column': 'col_street', 'children': [street]},
                {'kind': 'tableCell', 'column': 'col_city', 'children': [city]},
              ],
            },
        ],
        if (more != null) 'more': more,
      };

  testWidgets('Each shown as a table: page, and list rows that grow with it (P41 A)', (tester) async {
    const key = ValueKey('eachTable');
    final federation = table([('Schachgasse 1', 'Wien'), ('Postfach 12', 'Wien')], more: '+1 more');
    final rows = <Map<String, dynamic>>[
      {'id': 1, 'name': 'Austrian Chess Federation', 'addresses': 'x', '@filled': {'addresses': tree('t1', [federation])['filled']}},
      {'id': 2, 'name': 'Leitner, Lukas', 'addresses': ''},
      {'id': 3, 'name': 'Chess Club Graz', 'addresses': 'x', '@filled': {'addresses': tree('t3', [table([('Sporgasse 3', 'Graz')])])['filled']}},
    ];
    TrinaColumn column(String field, double width) => TrinaColumn(
          title: field,
          field: field,
          type: TrinaColumnType.text(),
          width: width,
          minWidth: width,
          enableSorting: false,
          enableContextMenu: false,
          enableColumnDrag: false,
          enableDropToResize: false,
          suppressedAutoSize: true,
          renderer: (ctx) {
            final entity = ctx.row.data as Map<String, dynamic>;
            final rendered = renderedCellValue(entity, field);
            return rendered != null
                ? RenderedCell(rendered)
                : Align(alignment: AlignmentDirectional.centerStart, child: Text('${entity[field] ?? ''}'));
          },
        );
    final trinaRows = [for (final r in rows) buildTrinaRow(entity: r, fieldKeys: const ['name', 'addresses'])];
    await pumpPage(
      tester,
      Container(
        key: key,
        color: Colors.white,
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          caption('Page: a header, a row per item, "+n more"; without columns the item renderer per row'),
          frame(RenderedView.fromJson(tree('page', [federation]), context: RenderContext.page)),
          const SizedBox(height: 8),
          frame(RenderedView.fromJson(tree('noColumns', [table([('Schachgasse 1', 'Wien')], columns: false)]),
              context: RenderContext.page)),
          const SizedBox(height: 12),
          caption('List cells: the rows with a nested table grow, the other keeps 44 px'),
          SizedBox(
            width: 520,
            height: computeGridBodyHeight(
                rowCount: trinaRows.length,
                headerHeight: kTrinaColumnHeightNoFilter,
                rowHeights: trinaRows.map((r) => r.height)),
            child: TrinaGrid(
              columns: [column('name', 220), column('addresses', 280)],
              rows: trinaRows,
              rowWrapper: variableRowHeights(trinaRows),
              configuration: trinaGridConfigForApp(columnHeight: kTrinaColumnHeightNoFilter),
            ),
          ),
        ]),
      ),
      size: const Size(700, 700),
    );
    expect(tester.takeException(), isNull, reason: 'no overflow');
    expect(trinaRows.map((r) => r.height).toList(),
        [4 * kNestedTableLine + kNestedTableRowPadding, null, 2 * kNestedTableLine + kNestedTableRowPadding],
        reason: 'a header, two rows, more: 4 lines; a header and one row: 2 lines');
    final lukas = tester.getTopLeft(find.text('Leitner, Lukas')).dy;
    final graz = tester.getTopLeft(find.text('Chess Club Graz')).dy;
    expect(graz - lukas, closeTo(kTrinaRowHeight + 1 + (2 * kNestedTableLine + kNestedTableRowPadding - kTrinaRowHeight) / 2, 1.5),
        reason: 'Lukas\'s row keeps 44 px (+ border); the next row is taller, its name centred in it');
    await expectLater(picture(tester, key), matchesGoldenFile('rendered/each_table.png'));
  });
}
