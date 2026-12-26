// A text the user reads, in T1's shape (widgetLibrary.md WG4.7): a key
// with values, a literal, or a composite. In 0.5.0 existing words become
// Text.literal(…); no keys are invented. Pure Dart (WG3.1).
//
// Note: the binding imports Flutter's Text widget too; it imports this
// file with a prefix or hides one of the two.

/// Turns the key of a [Text] into words (WG4.7). T1 brings the real one;
/// until then [StubTextResolver].
abstract interface class TextResolver {
  /// The words for [key], with [values] filled in.
  String resolveKey(String key, Map<String, Object?> values);
}

/// The stub resolver (WG4.7): a key resolves to itself, `{name}`
/// placeholders in it filled from the values.
class StubTextResolver implements TextResolver {
  /// Creates the stub resolver.
  const StubTextResolver();

  @override
  String resolveKey(String key, Map<String, Object?> values) =>
      key.replaceAllMapped(RegExp(r'\{(\w+)\}'),
          (m) => values.containsKey(m[1]) ? '${values[m[1]]}' : m[0]!);
}

/// A text: [Text.key], [Text.literal] or [Text.composite] (WG4.7).
sealed class Text {
  const Text();

  /// A text looked up by its key, with the values it names.
  const factory Text.key(String key, [Map<String, Object?> values]) = KeyText;

  /// Words as they are, not translated (today's words in 0.5.0).
  const factory Text.literal(String words) = LiteralText;

  /// Several texts in a row, joined by [separator].
  const factory Text.composite(List<Text> parts, {String separator}) =
      CompositeText;

  /// The words of this text.
  String resolve([TextResolver resolver = const StubTextResolver()]);
}

/// A text looked up by its key.
class KeyText extends Text {
  /// The key of the text.
  final String key;
  /// The values the key's placeholders name.
  final Map<String, Object?> values;
  /// Creates a text for [key] with [values].
  const KeyText(this.key, [this.values = const {}]);

  @override
  String resolve([TextResolver resolver = const StubTextResolver()]) =>
      resolver.resolveKey(key, values);

  @override
  bool operator ==(Object other) =>
      other is KeyText &&
      other.key == key &&
      other.values.length == values.length &&
      values.entries
          .every((e) => other.values.containsKey(e.key) && other.values[e.key] == e.value);

  @override
  int get hashCode => Object.hash(key, values.length);

  @override
  String toString() => 'Text.key($key, $values)';
}

/// Words as they are, not translated.
class LiteralText extends Text {
  /// The words.
  final String words;
  /// Creates a literal text of [words].
  const LiteralText(this.words);

  @override
  String resolve([TextResolver resolver = const StubTextResolver()]) => words;

  @override
  bool operator ==(Object other) => other is LiteralText && other.words == words;

  @override
  int get hashCode => words.hashCode;

  @override
  String toString() => 'Text.literal($words)';
}

/// Several texts in a row, joined by a separator.
class CompositeText extends Text {
  /// The texts joined.
  final List<Text> parts;
  /// What goes between two parts.
  final String separator;
  /// Creates a composite of [parts] joined by [separator].
  const CompositeText(this.parts, {this.separator = ''});

  @override
  String resolve([TextResolver resolver = const StubTextResolver()]) =>
      parts.map((p) => p.resolve(resolver)).join(separator);

  @override
  bool operator ==(Object other) {
    if (other is! CompositeText ||
        other.separator != separator ||
        other.parts.length != parts.length) {
      return false;
    }
    for (var i = 0; i < parts.length; i++) {
      if (other.parts[i] != parts[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(separator, Object.hashAll(parts));

  @override
  String toString() => 'Text.composite($parts)';
}
