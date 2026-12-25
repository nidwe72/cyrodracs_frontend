// The template subset for records already in the browser
// (widgetLibrary.md WG4.6): placeholders `{{a}}`, dotted paths `{{a.b}}`,
// the current item `{{.}}`, sections `{{#a}}…{{/a}}`, inverted sections
// `{{^a}}…{{/a}}` and comments `{{! …}}`; everything else is plain text
// (separators). It follows the server's LabelRenderer (JMustache, no HTML
// escaping, an empty value as empty text); the shared case table
// test/core/template_cases.json runs in both (WG4.6).
//
// Deliberate differences from the server, kept out of the table: a name
// the record does not have renders empty here (the server throws), and
// standalone tag lines are not stripped of their line break.

/// Renders [template] on [data] (a JSON-like map). Throws a
/// [FormatException] on an unclosed or mismatched section.
String renderTemplate(String template, Map<String, Object?> data) {
  final nodes = _parse(template);
  final out = StringBuffer();
  _render(nodes, [data], out);
  return out.toString();
}

sealed class _Node {}

class _TextNode extends _Node {
  final String text;
  _TextNode(this.text);
}

class _VarNode extends _Node {
  final String name;
  _VarNode(this.name);
}

class _SectionNode extends _Node {
  final String name;
  final bool inverted;
  final List<_Node> children = [];
  _SectionNode(this.name, this.inverted);
}

List<_Node> _parse(String template) {
  final root = <_Node>[];
  final stack = <_SectionNode>[];
  List<_Node> current() => stack.isEmpty ? root : stack.last.children;
  var pos = 0;
  while (pos < template.length) {
    final open = template.indexOf('{{', pos);
    if (open < 0) {
      current().add(_TextNode(template.substring(pos)));
      break;
    }
    if (open > pos) current().add(_TextNode(template.substring(pos, open)));
    final close = template.indexOf('}}', open + 2);
    if (close < 0) throw FormatException('unclosed tag', template, open);
    final tag = template.substring(open + 2, close).trim();
    pos = close + 2;
    if (tag.isEmpty) throw FormatException('empty tag', template, open);
    final sigil = tag[0];
    final name = tag.substring(1).trim();
    switch (sigil) {
      case '!':
        break;
      case '#' || '^':
        final section = _SectionNode(name, sigil == '^');
        current().add(section);
        stack.add(section);
      case '/':
        if (stack.isEmpty || stack.last.name != name) {
          throw FormatException('unexpected {{/$name}}', template, open);
        }
        stack.removeLast();
      case '&':
        current().add(_VarNode(name));
      default:
        current().add(_VarNode(tag));
    }
  }
  if (stack.isNotEmpty) {
    throw FormatException('section {{#${stack.last.name}}} not closed', template);
  }
  return root;
}

/// Marks "not found in this context" (different from a null value).
const Object _missing = Object();

Object? _lookup(String name, List<Object?> contexts) {
  if (name == '.' || name == 'this') return contexts.last;
  final parts = name.split('.');
  // The first part is looked up from the innermost context outwards, the
  // rest on what it found (as in Mustache).
  Object? value = _missing;
  for (var i = contexts.length - 1; i >= 0; i--) {
    final c = contexts[i];
    if (c is Map && c.containsKey(parts.first)) {
      value = c[parts.first];
      break;
    }
  }
  if (identical(value, _missing)) return null;
  for (final part in parts.skip(1)) {
    if (value is Map) {
      value = value[part];
    } else {
      return null;
    }
  }
  return value;
}

bool _falsy(Object? v) => v == null || v == false || (v is List && v.isEmpty);

void _render(List<_Node> nodes, List<Object?> contexts, StringBuffer out) {
  for (final node in nodes) {
    switch (node) {
      case _TextNode(:final text):
        out.write(text);
      case _VarNode(:final name):
        final v = _lookup(name, contexts);
        if (v != null) out.write(v);
      case _SectionNode(:final name, :final inverted, :final children):
        final v = _lookup(name, contexts);
        if (inverted) {
          if (_falsy(v)) _render(children, contexts, out);
        } else if (_falsy(v)) {
          // hidden
        } else if (v is List) {
          for (final item in v) {
            _render(children, [...contexts, item], out);
          }
        } else if (v == true) {
          _render(children, contexts, out);
        } else {
          _render(children, [...contexts, v], out);
        }
    }
  }
}
