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
    expect(find.text('Jazz · '), findsOneWidget);
    expect(find.text('2026'), findsOneWidget);
    expect(find.descendant(of: find.byType(ToneBadgeBox), matching: find.text('free')), findsOneWidget);
    final run = tester.widget<Text>(find.text('Jazz · '));
    expect(run.maxLines, 1, reason: 'cell: one line');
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
}
