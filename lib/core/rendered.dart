// What the server's render service sends for one rendered value
// (renderables.md RN8, the JSON built in phase 1a-3, drawn from 1a-4): the
// plain string always, the Filled tree only when it is more than text
// (R16 B). Pure Dart (widgetLibrary.md WG3.1); the widgets that draw it are
// `lib/widgets/rendered/rendered_text.dart` (text) and
// `lib/widgets/rendered/rendered_view.dart` (a tree with blocks, from 1b-1).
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
  /// the text as the pieces give it. A plain place never draws a tree.
  plain,

  /// A place with room (renderables.md RN4, RN14.4): a card, a detail
  /// view, the renderer playground, the editor preview. Layouts are drawn
  /// as configured and texts may wrap.
  page;

  /// The server's name of the context (`CELL`, `PLAIN`, `PAGE`), as the
  /// render query takes and sends it.
  String get serverName => name.toUpperCase();

  /// The context of a server name ([serverName]); null for any other text.
  static RenderContext? fromServerName(Object? name) {
    for (final c in values) {
      if (c.serverName == name) return c;
    }
    return null;
  }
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

  /// The kinds this library draws itself: the root, the display leaves of
  /// phase 1b-1, the Box with its spacers of phase 1b-2 and the Each with its
  /// empty slot EachEmpty of phase 1b-4 (containers with a layout, like a
  /// Box). Any other kind
  /// comes from a newer server, and the whole tree is drawn as the plain
  /// string (RN8, stable format).
  ///
  /// Phase R2A (renderables.md RN14) adds the composites Group and Alert
  /// with their slot kinds GroupTitle, GroupContent, AlertTitle and
  /// AlertContent, the Separator and the transport node `cell` of a
  /// GridLayout (lower case: not a configured kind, RN8).
  ///
  /// Phase R2B adds the leaves Icon and Image and the transport nodes `run`
  /// (a text run with roles, its value `spans`, RN8, P84 A) and `row` (a
  /// child of a FormLayout, its `label`, `empty`, `spanBothColumns`).
  ///
  /// Phase 3-8 adds the transport nodes of an Each shown as a table
  /// (`showAs: table`, its `columns` and `more`): `tableRow` (one item) and
  /// `tableCell` (one column of it).
  static const Set<String> knownKinds = {
    'EntityRenderer', 'Badge', 'Chip', 'StatusDot', 'Box', 'Stretch', 'Spacing', 'Each', 'EachEmpty', //
    'Group', 'GroupTitle', 'GroupContent', 'Alert', 'AlertTitle', 'AlertContent', 'Separator', 'cell', //
    'Icon', 'Image', 'run', 'row', //
    'tableRow', 'tableCell', //
  };

  /// The layouts this library draws (the `kind` of a container's value
  /// `layout`, phase 1b-2; GridLayout since phase R2A); another one is
  /// treated like an unknown kind.
  static const Set<String> knownLayouts = {'HBoxLayout', 'VBoxLayout', 'GridLayout', 'FormLayout'};

  /// The spacer kinds (RN2.3): they hold no words.
  static const Set<String> spacerKinds = {'Stretch', 'Spacing'};

  /// True when this node and everything below it is of a kind in
  /// [knownKinds], with a layout (if it has one) in [knownLayouts].
  bool get onlyKnownKinds =>
      knownKinds.contains(kind) &&
      (layout == null || knownLayouts.contains(layout!['kind'])) &&
      children.every((c) => c is FilledRun || (c as FilledNode).onlyKnownKinds);

  /// A container's value `layout` (its layout's kind and settings, RN4,
  /// RN8), or null when it has none.
  Map<String, Object?>? get layout => _map(values['layout']);

  /// A block's value `hints` for its parent's layout (stretch, alignment,
  /// RN4), or null when it has none.
  Map<String, Object?>? get hints => _map(values['hints']);

  static Map<String, Object?>? _map(Object? v) => v is Map ? {for (final e in v.entries) '${e.key}': e.value} : null;

  /// The text runs of this node joined, blocks left out.
  String get runText => [for (final c in children) if (c is FilledRun) c.text].join();

  /// A `run` node's spans (RN8, P84 A; phase R2B): each span's text and its
  /// role (`title`, `caption`; null: body); empty for any other node.
  List<({String text, String? role})> get spans {
    final raw = values['spans'];
    if (raw is! List) return const [];
    return [
      for (final s in raw)
        if (s is Map && s['text'] is String) (text: s['text'] as String, role: s['role'] is String ? s['role'] as String : null),
    ];
  }

  /// True when a child is a block other than a spacer (RN8: one run with
  /// spacers at most is only text).
  bool get hasBlocks => children.any((c) => c is FilledNode && !spacerKinds.contains(c.kind));

  /// The value [key] as a string, or null when it is missing or not a string.
  String? stringValue(String key) => switch (values[key]) { final String s => s, _ => null };

  /// The trace (the render query with `trace`, phase 1b-7): the codes of
  /// the rendered renderer's pieces that gave this node, from the root down
  /// (`["organisation", "organisation_content", "partOf"]`); null without
  /// the trace. A `run` node names none itself: see [spanPieces].
  List<String>? get pieces => _pieces(values['pieces']);

  /// The trace of a `run` node's spans, in the order of [spans]: the pieces
  /// that gave each span (null for a span without them).
  List<List<String>?> get spanPieces {
    final raw = values['spans'];
    if (raw is! List) return const [];
    return [
      for (final s in raw)
        if (s is Map && s['text'] is String) _pieces(s['pieces']),
    ];
  }

  static List<String>? _pieces(Object? v) => v is List ? [for (final p in v) '$p'] : null;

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

  /// The text the browser draws as text: the filled tree's runs when
  /// there is a tree of text runs only, else [plain] (no tree, a tree with
  /// blocks, or a kind from a newer server, RN8). An empty tree gives an
  /// empty text.
  String get text {
    final tree = filled;
    if (tree == null || !tree.onlyKnownKinds || tree.hasBlocks) return plain;
    return tree.runText;
  }

  /// The tree to draw: [filled] when it holds a block and only kinds this
  /// library knows, else null (draw [text]; the fallback is for the whole
  /// tree, RN8).
  FilledNode? get drawableTree {
    final tree = filled;
    if (tree == null || !tree.onlyKnownKinds || !tree.hasBlocks) return null;
    return tree;
  }
}

/// One record drawn by a stored renderer, as the render query sends it
/// (GraphQL `render` and `renderList`, phase 1b-7): the renderer, the
/// record's id, the context and the drawn [value].
final class RenderedRecord {
  /// A record [recordId] drawn by [renderer] in [context].
  const RenderedRecord(
      {required this.renderer, required this.recordId, required this.context, required this.value, this.trace = false});

  /// Reads the query's answer (`renderer`, `recordId`, `context`, `plain`,
  /// `filled`, `trace`); an unknown context reads as [RenderContext.page].
  factory RenderedRecord.fromJson(Map<String, dynamic> json) => RenderedRecord(
        renderer: json['renderer'] as String? ?? '',
        recordId: (json['recordId'] as num?)?.toInt() ?? 0,
        context: RenderContext.fromServerName(json['context']) ?? RenderContext.page,
        value: RenderedValue.fromJson(json),
        trace: json['trace'] == true,
      );

  /// The renderer's code.
  final String renderer;

  /// The record's id.
  final int recordId;

  /// Where it was drawn.
  final RenderContext context;

  /// The plain string and the filled tree.
  final RenderedValue value;

  /// Whether every part of the tree names its pieces ([FilledNode.pieces]).
  final bool trace;
}

/// A page of records drawn by a renderer (GraphQL `renderList`): the
/// records of the renderer's entity type by id.
final class RenderedRecordPage {
  /// A page of [items] out of [totalCount].
  const RenderedRecordPage({required this.items, required this.totalCount, this.page = 0, this.pageSize = 20});

  /// Reads the query's answer.
  factory RenderedRecordPage.fromJson(Map<String, dynamic> json) => RenderedRecordPage(
        items: [
          for (final i in json['items'] as List? ?? const [])
            if (i is Map) RenderedRecord.fromJson(Map<String, dynamic>.from(i)),
        ],
        totalCount: (json['totalCount'] as num?)?.toInt() ?? 0,
        page: (json['page'] as num?)?.toInt() ?? 0,
        pageSize: (json['pageSize'] as num?)?.toInt() ?? 20,
      );

  /// The records of the page.
  final List<RenderedRecord> items;

  /// All records of the entity type.
  final int totalCount;

  /// The page, from 0.
  final int page;

  /// The page size.
  final int pageSize;
}

/// A stored renderer as the configuration names it: its code, its entity
/// type and whether it is stored as a tree (the render query draws trees).
final class RendererSummary {
  /// A renderer [code] for [entityType].
  const RendererSummary({required this.code, this.entityType, this.hasTree = false});

  /// Reads an `entityRenderers` entry (`code`, `entityType`, `hasTree`).
  factory RendererSummary.fromJson(Map<String, dynamic> json) => RendererSummary(
        code: json['code'] as String? ?? '',
        entityType: json['entityType'] as String?,
        hasTree: json['hasTree'] == true,
      );

  /// The renderer's code.
  final String code;

  /// The entity type it draws.
  final String? entityType;

  /// Whether it is stored as a tree.
  final bool hasTree;
}

/// The width below which a container is compact (renderables.md RN4, parley
/// P11 A, P22 A; phase 3-9; Material 3's compact class): measured on the
/// nearest container, not the window. Compact: an HBoxLayout stacks its
/// children (unless it keeps them in one line), a GridLayout uses its columns
/// when compact, a FormLayout puts its labels above the values, Tabs become
/// a dropdown. Medium (600 to 839 px) is drawn as expanded.
const double kCompactWidth = 600;

/// The height of one line of an Each shown as a table (phase 3-8,
/// renderables.md RN2.8, parley P41 A): its header, every row and the more words. A list
/// row that holds such a table grows to its lines ([nestedTableLines]).
const double kNestedTableLine = 20;

/// The lines an Each shown as a table needs in the transport tree [json]
/// (phase 3-8, P41 A): the deepest such table below it counts its header
/// (when it has columns), its rows and its more words; an empty table its
/// empty slot as one line; 0 when the tree holds none.
int nestedTableLines(Object? json) {
  if (json is List) {
    var most = 0;
    for (final c in json) {
      final n = nestedTableLines(c);
      if (n > most) most = n;
    }
    return most;
  }
  if (json is! Map) return 0;
  if (json['kind'] == 'Each' && json['showAs'] == 'table') {
    final children = (json['children'] as List?) ?? const [];
    final rows = children.where((c) => c is Map && c['kind'] == 'tableRow').length;
    if (rows == 0) return children.isEmpty ? 0 : 1;
    final header = ((json['columns'] as List?) ?? const []).isEmpty ? 0 : 1;
    return header + rows + (json['more'] is String ? 1 : 0);
  }
  return nestedTableLines(json['children']);
}
