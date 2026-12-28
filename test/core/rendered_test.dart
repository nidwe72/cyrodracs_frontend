import 'dart:convert';

import 'package:cyrodracs_frontend/core/rendered.dart';
import 'package:flutter_test/flutter_test.dart';

/// The transport JSON of a rendered value (renderables.md RN8, the shape
/// of phase 1a-3) read by the core (phase 1a-4).
void main() {
  RenderedValue read(String json) => RenderedValue.fromJson(jsonDecode(json));

  test('only plain: no tree, the plain string is drawn', () {
    final v = read('{"plain": "Jazz Nights · 2026"}');
    expect(v.plain, 'Jazz Nights · 2026');
    expect(v.filled, isNull);
    expect(v.text, 'Jazz Nights · 2026');
  });

  test('the shape: root with v, kind, code, values beside them, runs and blocks in order', () {
    final v = read('''
      {"plain": "Jazz Nights · 2026 · free",
       "filled": {"v": 1, "kind": "EntityRenderer", "code": "eventCaption",
                  "children": ["Jazz Nights · 2026", "",
                               {"kind": "Badge", "code": "free", "tone": "SUCCESS",
                                "children": ["free"]}]}}''');
    final root = v.filled!;
    expect(root.kind, 'EntityRenderer');
    expect(root.code, 'eventCaption');
    expect(root.values, isEmpty, reason: 'v is the version, not a value');
    expect(root.children, hasLength(2), reason: 'the empty run is dropped');
    expect(root.children.first, const FilledRun('Jazz Nights · 2026'));
    final badge = root.children.last as FilledNode;
    expect(badge.kind, 'Badge');
    expect(badge.code, 'free');
    expect(badge.values, {'tone': 'SUCCESS'});
    expect(badge.children, [const FilledRun('free')]);
  });

  test('an unknown kind (a newer server) falls back to the plain string', () {
    final v = read('''
      {"plain": "Jazz Nights · 2026 · free",
       "filled": {"v": 1, "kind": "EntityRenderer", "code": "eventCaption",
                  "children": ["Jazz Nights · 2026", {"kind": "Badge", "children": ["free"]}]}}''');
    expect(v.filled!.onlyKnownKinds, isFalse);
    expect(v.text, 'Jazz Nights · 2026 · free');
    expect(read('{"plain": "p", "filled": {"v": 1, "kind": "Sparkle", "children": ["x"]}}').text, 'p');
  });

  test('a tree of known kinds draws its runs', () {
    final v = read('{"plain": "a b", "filled": {"v": 1, "kind": "EntityRenderer", "children": ["a ", "b"]}}');
    expect(v.filled!.onlyKnownKinds, isTrue);
    expect(v.text, 'a b');
  });

  test('empty tree: empty text', () {
    final v = read('{"plain": "", "filled": {"v": 1, "kind": "EntityRenderer", "code": "c", "children": []}}');
    expect(v.filled!.children, isEmpty);
    expect(v.text, '');
    expect(read('{"plain": ""}').text, '');
  });

  test('tolerant: missing or unreadable parts', () {
    expect(RenderedValue.fromJson(null).text, '');
    expect(RenderedValue.fromJson('bare').text, 'bare');
    expect(read('{}').text, '');
    expect(read('{"plain": 3}').text, '');
    for (final bad in [
      '"tree"',
      '{"v": 1}',
      '{"v": 1, "kind": 7, "children": []}',
      '{"v": 1, "kind": "EntityRenderer", "children": "x"}',
      '{"v": 1, "kind": "EntityRenderer", "children": [5]}',
      '{"v": 1, "kind": "EntityRenderer", "code": 1, "children": []}',
      '{"kind": "EntityRenderer", "children": ["no version"]}',
      '{"v": 2, "kind": "EntityRenderer", "children": ["another version"]}',
    ]) {
      final v = read('{"plain": "p", "filled": $bad}');
      expect(v.filled, isNull, reason: bad);
      expect(v.text, 'p', reason: bad);
    }
  });

  test('a node without children reads as empty', () {
    final n = FilledNode.fromJson({'kind': 'EntityRenderer'})!;
    expect(n.children, isEmpty);
    expect(n.code, isNull);
  });
}
