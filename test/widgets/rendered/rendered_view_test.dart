import 'package:cyrodracs_frontend/core/rendered.dart';
import 'package:cyrodracs_frontend/widgets/display/tone_marks.dart';
import 'package:cyrodracs_frontend/widgets/rendered/rendered_text.dart';
import 'package:cyrodracs_frontend/widgets/rendered/rendered_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cyrodracs_frontend/core/tokens.dart';
import 'package:cyrodracs_frontend/theme/token_theme.dart';
import 'package:flutter_bootstrap5/flutter_bootstrap5.dart';

/// RenderedView (renderables.md RN2.2, RN2.9, RN8; phase 1b-1): known
/// kinds drawn as a tree, the whole-tree fallback, context plain.
void main() {
  const jazz = {
    'plain': 'Jazz · free · 2026',
    'filled': {
      'v': 1,
      'kind': 'EntityRenderer',
      'code': 'eventCaption',
      'children': [
        'Jazz · ',
        {
          'kind': 'Badge',
          'code': 'free',
          'tone': 'SUCCESS',
          'children': ['free']
        },
        '2026',
      ],
    },
  };

  Future<void> pump(WidgetTester tester, Widget w) => tester.pumpWidget(MaterialApp(
      theme: tokenThemeData(DesignTokens.standard, ScreenData.fallBack()),
      home: Scaffold(body: Align(alignment: Alignment.topLeft, child: SizedBox(width: 400, child: w)))));

  testWidgets('a tree with a Badge: runs and the badge side by side', (tester) async {
    await pump(tester, RenderedView.fromJson(jazz));
    // a cell: the whole line is one text (fix 4a of R2B), the badge inside it keeps its look
    final line = find.textContaining('Jazz · ');
    expect(line, findsOneWidget);
    expect(find.textContaining('2026'), findsOneWidget);
    expect(find.descendant(of: find.byType(ToneBadgeBox), matching: find.text('free')), findsOneWidget);
    final run = tester.widget<Text>(line);
    expect(run.maxLines, 1, reason: 'cell: one line');
    expect(run.overflow, TextOverflow.ellipsis, reason: 'only the end is cut');
    expect(run.style, isNull, reason: 'runs keep the ambient style');
  });

  testWidgets('chip and status dot; page lets runs wrap', (tester) async {
    await pump(
        tester,
        RenderedView.fromJson(const {
          'plain': 'Berger · organisation · active',
          'filled': {
            'v': 1,
            'kind': 'EntityRenderer',
            'children': [
              'Berger',
              {
                'kind': 'Chip',
                'tone': 'PRIMARY',
                'children': ['organisation']
              },
              {
                'kind': 'StatusDot',
                'children': ['active']
              },
            ],
          },
        }, context: RenderContext.page));
    expect(find.descendant(of: find.byType(ToneChipBox), matching: find.text('organisation')), findsOneWidget);
    expect(find.descendant(of: find.byType(ToneDotRow), matching: find.text('active')), findsOneWidget);
    expect(tester.widget<Text>(find.text('Berger')).maxLines, isNull);
  });

  testWidgets('an unknown kind anywhere: the whole tree as the plain string', (tester) async {
    await pump(
        tester,
        RenderedView.fromJson(const {
          'plain': 'Jazz · free · note',
          'filled': {
            'v': 1,
            'kind': 'EntityRenderer',
            'children': [
              'Jazz',
              {
                'kind': 'Badge',
                'tone': 'SUCCESS',
                'children': ['free']
              },
              {
                'kind': 'Sparkle',
                'children': ['note']
              },
            ],
          },
        }));
    expect(find.byType(ToneBadgeBox), findsNothing);
    expect(find.byType(RenderedText), findsOneWidget);
    expect(find.text('Jazz · free · note'), findsOneWidget);
  });

  testWidgets('context plain and text-only values: RenderedText', (tester) async {
    await pump(tester, RenderedView.fromJson(jazz, context: RenderContext.plain));
    expect(find.text('Jazz · free · 2026'), findsOneWidget);
    expect(find.byType(ToneBadgeBox), findsNothing);
    await pump(tester, RenderedView.fromJson(const {'plain': 'Jazz Nights · 2026'}));
    expect(find.byType(RenderedText), findsOneWidget);
    expect(find.text('Jazz Nights · 2026'), findsOneWidget);
  });

  testWidgets('boxes (1b-2): VBox as a column on a page, one line in a cell; spacers', (tester) async {
    const card = {
      'plain': 'Jazz · 2026 · free',
      'filled': {
        'v': 1,
        'kind': 'EntityRenderer',
        'layout': {'kind': 'VBoxLayout', 'spacing': 'small', 'margins': 'none', 'alignment': 'start'},
        'children': [
          'Jazz',
          {'kind': 'Spacing', 'size': 'large', 'children': <Object>[]},
          {
            'kind': 'Box',
            'layout': {
              'kind': 'HBoxLayout',
              'spacing': 'small',
              'margins': 'none',
              'alignment': 'center',
              'wrap': false
            },
            'children': [
              '2026',
              {'kind': 'Stretch', 'children': <Object>[]},
              {
                'kind': 'Badge',
                'tone': 'SUCCESS',
                'children': ['free']
              },
            ],
          },
        ],
      },
    };
    await pump(tester, RenderedView.fromJson(card, context: RenderContext.page));
    expect(tester.getTopLeft(find.text('Jazz')).dy, lessThan(tester.getTopLeft(find.text('2026')).dy));
    expect(tester.widgetList<Flex>(find.byType(Flex)).any((f) => f.direction == Axis.vertical), isTrue);
    await pump(tester, RenderedView.fromJson(card));
    expect(tester.getCenter(find.text('Jazz')).dy, closeTo(tester.getCenter(find.text('2026')).dy, 2),
        reason: 'a cell is one line');
    expect(tester.takeException(), isNull);
  });

  test('an unknown layout falls back; a run with spacers is only text', () {
    final unknownLayout = RenderedValue.fromJson(const {
      'plain': 'a · b',
      'filled': {
        'v': 1,
        'kind': 'EntityRenderer',
        'layout': {'kind': 'FlowLayout'},
        'children': [
          'a',
          {
            'kind': 'Badge',
            'children': ['b']
          }
        ],
      },
    });
    expect(unknownLayout.drawableTree, isNull);
    final spacers = RenderedValue.fromJson(const {
      'plain': 'a',
      'filled': {
        'v': 1,
        'kind': 'EntityRenderer',
        'children': [
          'a',
          {'kind': 'Stretch', 'children': <Object>[]}
        ],
      },
    });
    expect(spacers.drawableTree, isNull);
    expect(spacers.text, 'a');
  });

  test('step 2a kinds are known; an unknown kind inside a Group still falls back for the whole tree', () {
    Map<String, Object?> value(Object inner) => {
          'plain': 'Organiser · Berger & Söhne',
          'filled': {
            'v': 1,
            'kind': 'EntityRenderer',
            'children': [
              {
                'kind': 'Group',
                'code': 'g',
                'frame': 'card',
                'collapsible': 'no',
                'children': [
                  {
                    'kind': 'GroupContent',
                    'code': 'g_content',
                    'layout': {'kind': 'GridLayout', 'columns': 2, 'spacing': 'none', 'margins': 'none'},
                    'children': [
                      {'kind': 'cell', 'row': 0, 'column': 0, 'span': 2, 'children': [inner]},
                    ],
                  },
                ],
              },
            ],
          },
        };
    expect(RenderedValue.fromJson(value('Berger & Söhne')).drawableTree, isNotNull);
    expect(RenderedValue.fromJson(value({'kind': 'Separator', 'code': 's', 'children': <Object>[]})).drawableTree,
        isNotNull);
    final unknown = RenderedValue.fromJson(value({'kind': 'Gauge', 'children': ['80 %']}));
    expect(unknown.drawableTree, isNull);
    expect(unknown.text, 'Organiser · Berger & Söhne');
  });
}
