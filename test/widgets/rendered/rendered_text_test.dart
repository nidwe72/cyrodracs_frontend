import 'package:cyrodracs_frontend/core/rendered.dart';
import 'package:cyrodracs_frontend/widgets/rendered/rendered_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// RenderedText (renderables.md RN8, phase 1a-4): the text and the Text's
/// settings per context.
void main() {
  Future<Text> pump(WidgetTester tester, Widget w) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: w)));
    return tester.widget<Text>(find.byType(Text));
  }

  testWidgets('cell: one line, ellipsis, no style of its own (as today\'s cells)', (tester) async {
    final t = await pump(tester, RenderedText.fromJson(const {'plain': 'Jazz Nights · 2026'}));
    expect(t.data, 'Jazz Nights · 2026');
    expect(t.maxLines, 1);
    expect(t.overflow, TextOverflow.ellipsis);
    expect(t.style, isNull);
  });

  testWidgets('plain: the text as it is', (tester) async {
    final t = await pump(
        tester, RenderedText.fromJson(const {'plain': 'line one\nline two'}, context: RenderContext.plain));
    expect(t.data, 'line one\nline two');
    expect(t.maxLines, isNull);
    expect(t.overflow, isNull);
    expect(t.style, isNull);
  });

  testWidgets('unknown kind and missing tree draw the plain string; empty tree nothing', (tester) async {
    var t = await pump(
        tester,
        RenderedText.fromJson(const {
          'plain': 'Jazz Nights · free',
          'filled': {
            'v': 1,
            'kind': 'EntityRenderer',
            'children': ['Jazz Nights', {'kind': 'Gauge', 'children': ['free']}],
          },
        }));
    expect(t.data, 'Jazz Nights · free');
    t = await pump(tester, RenderedText.fromJson(null));
    expect(t.data, '');
    t = await pump(
        tester,
        RenderedText.fromJson(const {
          'plain': '',
          'filled': {'v': 1, 'kind': 'EntityRenderer', 'children': <Object>[]},
        }));
    expect(t.data, '');
  });
}
