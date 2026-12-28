// What the server's render service sends for one rendered value
// (renderables.md RN8, the JSON built in phase 1a-3, drawn from 1a-4): the
// plain string always, the Filled tree only when it is more than text
// (R16 B). Pure Dart (widgetLibrary.md WG3.1); the widget that draws it is
// `lib/widgets/rendered/rendered_text.dart`.
//
// ```json
// {"plain": "Jazz Nights · 2026"}
// {"plain": "Jazz Nights · 2026 · free",
//  "filled": {"v": 1, "kind": "EntityRenderer", "code": "eventCaption",
//             "children": ["Jazz Nights · 2026",
//                          {"kind": "Badge", "code": "free", "tone": "SUCCESS",
//                           "children": ["free"]}]}}
// ```

/// Where a rendered value is drawn (renderables.md RN4, the server's
/// `RenderContext`): it decides the server's words and how the browser
/// lays them out.
enum RenderContext {
  /// A list or table cell: one line, nothing wraps, a long text ends in
  /// "…". The server already turned line breaks into blanks.
  cell,

  /// A plain-text place (RN7.2): a select entry, a title, a breadcrumb;
  /// the text as the pieces give it.
  plain,
}

/// A child of a [FilledNode]: a [FilledRun] (text) or a [FilledNode]
/// (a block, from step 1b).
sealed class FilledChild {
  const FilledChild();
}

/// A text run: neighbouring inline pieces joined into one text (RN2.9),
/// sent as a JSON string.
final class FilledRun extends FilledChild {
  /// A run of [text].
  const FilledRun(this.text);

  /// The run's text, never empty (empty runs are dropped).
  final String text;

  @override
  bool operator ==(Object other) => other is FilledRun && other.text == text;

  @override
  int get hashCode => text.hashCode;

  @override
  String toString() => 'FilledRun($text)';
}

/// A filled node (RN8): its kind, its code, its own values (layout
/// values, a display piece's tone; none in step 1a) and its children in
/// order. The root is an `EntityRenderer`.
final class FilledNode extends FilledChild {
  /// A node of [kind] with [code], [values] and [children].
  const FilledNode({required this.kind, this.code, this.values = const {}, this.children = const []});

  /// The piece kind (`EntityRenderer`, `Badge` …).
  final String kind;

  /// The piece's code, unique in its renderer; null when the server sent none.
  final String? code;

  /// The node's own values, every key beside `v`, `kind`, `code` and
  /// `children`.
  final Map<String, Object?> values;

  /// The children in order: text runs and blocks.
  final List<FilledChild> children;

  /// The kinds this library draws itself. Step 1a has no blocks, so only
  /// the root; any other kind comes from a newer server and is drawn as
  /// the plain string (RN8, stable format).
  static const Set<String> knownKinds = {'EntityRenderer'};

  /// True when this node and everything below it is of a kind in
  /// [knownKinds].
  bool get onlyKnownKinds =>
      knownKinds.contains(kind) && children.every((c) => c is FilledRun || (c as FilledNode).onlyKnownKinds);

  /// The text runs of this node joined, blocks left out.
  String get runText => [for (final c in children) if (c is FilledRun) c.text].join();

  /// Reads a node from its JSON; null when it is not a node of the shape
  /// (no `kind`, children that are neither strings nor nodes).
  static FilledNode? fromJson(Object? json) {
    if (json is! Map) return null;
    final kind = json['kind'];
    final code = json['code'];
    if (kind is! String || (code != null && code is! String)) return null;
    final rawChildren = json['children'] ?? const [];
    if (rawChildren is! List) return null;
    final children = <FilledChild>[];
    for (final c in rawChildren) {
      if (c is String) {
        if (c.isNotEmpty) children.add(FilledRun(c));
      } else {
        final node = fromJson(c);
        if (node == null) return null;
        children.add(node);
      }
    }
    return FilledNode(
      kind: kind,
      code: code as String?,
      values: {
        for (final e in json.entries)
          if (!const {'v', 'kind', 'code', 'children'}.contains(e.key)) '${e.key}': e.value,
      },
      children: List.unmodifiable(children),
    );
  }
}

/// One rendered value as it travels (RN8): [plain] always, [filled] only
/// when the tree is more than text.
final class RenderedValue {
  /// A value of [plain] text and an optional [filled] tree.
  const RenderedValue(this.plain, {this.filled});

  /// The JSON shape's version this library reads (P6 A).
  static const int version = 1;

  /// The plain string (RN7.2); empty when the server sent none.
  final String plain;

  /// The filled tree's root, or null: no tree, an unreadable tree or one of
  /// another version.
  final FilledNode? filled;

  /// Reads the transport JSON tolerantly: a missing or unreadable
  /// `filled`, or one whose `v` is not [version], leaves [filled] null
  /// (draw the plain string); a missing `plain` is empty. A bare string is
  /// taken as the plain string.
  factory RenderedValue.fromJson(Object? json) {
    if (json is String) return RenderedValue(json);
    if (json is! Map) return const RenderedValue('');
    final plain = json['plain'];
    final rawFilled = json['filled'];
    final filled = rawFilled is Map && rawFilled['v'] == version ? FilledNode.fromJson(rawFilled) : null;
    return RenderedValue(plain is String ? plain : '', filled: filled);
  }

  /// The text the browser draws in step 1a: the filled tree's runs when
  /// there is a tree of known kinds only, else [plain] (no tree, or a kind
  /// from a newer server, RN8). An empty tree gives an empty text.
  String get text {
    final tree = filled;
    if (tree == null || !tree.onlyKnownKinds) return plain;
    return tree.runText;
  }
}
