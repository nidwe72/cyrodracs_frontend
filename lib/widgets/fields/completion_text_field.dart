import 'package:flutter/material.dart';

import '../../theme/field_colors.dart';
import 'field_ids.dart';
import 'field_model.dart';

/// One proposal of a [CompletionTextField]: the text it puts into the
/// field ([segment]), whether it ends a path ([leaf]) and the attribute's
/// type, shown on the right.
class FieldCompletion {
  /// The text the proposal puts into the field.
  final String segment;
  /// Whether the proposal ends a path.
  final bool leaf;
  /// The attribute's type, shown on the right.
  final String javaType;
  /// Creates a proposal of [segment].
  const FieldCompletion(this.segment, {this.leaf = true, this.javaType = ''});

  /// From a list item (`segment`, `leaf`, `javaType`).
  factory FieldCompletion.fromJson(Map<String, Object?> json) => FieldCompletion(
        json['segment'] as String? ?? '',
        leaf: json['leaf'] as bool? ?? true,
        javaType: json['javaType'] as String? ?? '',
      );
}

/// A text with completions (widgetLibrary.md WG8.1, "text with
/// completions"; code-only, never stored as an element type): a text
/// field with an inline list under it of the [completions] whose segment
/// contains the typed text; a click puts the segment into the field. With
/// completions the field shows [prefix] before the text (the entity, as
/// `Contact.`). The config editor's sort field drew this list by hand
/// before (phase WB5b keeps its look); the list is there whenever a
/// completion matches. Parts: `<base>.completion.<segment>`.
class CompletionTextField extends FieldWidget<String?> {
  /// Creates a text with completions on [model].
  const CompletionTextField({
    super.key,
    required super.model,
    required super.label,
    this.completions = const [],
    this.prefix,
    this.testIdBase,
  });

  /// The proposals; those whose segment contains the typed text are listed.
  final List<FieldCompletion> completions;
  /// Shown before the text while there are completions (the entity, as
  /// `Contact.`).
  final String? prefix;
  /// The base test ID the parts are named from.
  final String? testIdBase;

  @override
  State<CompletionTextField> createState() => _CompletionTextFieldState();
}

class _CompletionTextFieldState extends FieldWidgetState<String?, CompletionTextField> {
  late final TextEditingController _text = TextEditingController(text: widget.model.value ?? '');

  /// A value from outside replaces the text, the cursor at its end; text
  /// the form reads as the same value (blanks for empty) stays.
  @override
  void showValue(String? value) {
    final t = value ?? '';
    if (t.trim() == _text.text.trim()) return;
    _text.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _typed(String v) {
    setState(() {}); // the list follows the text
    write(v);
  }

  void _pick(FieldCompletion c) {
    _text.text = c.segment;
    _text.selection = TextSelection.collapsed(offset: c.segment.length);
    setState(() {});
    write(c.segment);
  }

  @override
  Widget build(BuildContext context) {
    final colors = FieldColors.of(context);
    final hasCompletions = widget.completions.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Its own semantics node: else the text field's node is the
        // element's node and spans the list too, so a click into the
        // middle of the field's node lands on a completion
        Semantics(container: true, child: TextFormField(
          controller: _text,
          enabled: enabled,
          decoration: InputDecoration(
            labelText: label,
            errorText: message,
            prefixText: hasCompletions && widget.prefix != null ? widget.prefix : null,
            prefixStyle: TextStyle(color: colors.quietText, fontWeight: FontWeight.w500),
          ),
          onChanged: _typed,
        )),
        if (hasCompletions && !readOnly) _list(colors),
      ],
    );
  }

  Widget _list(FieldColors colors) {
    final filter = _text.text.toLowerCase();
    final filtered = widget.completions
        .where((c) => filter.isEmpty || c.segment.toLowerCase().contains(filter))
        .toList();
    if (filtered.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 2),
      constraints: const BoxConstraints(maxHeight: 140),
      decoration: BoxDecoration(
        color: colors.listBackground,
        border: Border.all(color: colors.listBorder),
        borderRadius: BorderRadius.circular(4),
      ),
      child: ListView.builder(
        shrinkWrap: true,
        itemCount: filtered.length,
        itemExtent: 32,
        itemBuilder: (context, i) {
          final c = filtered[i];
          return partTestId(
            widget.testIdBase,
            'completion.${c.segment}',
            // keyed: the list reuses rows as the text narrows it, and the
            // browser would keep a reused row's old ID (see testId)
            keyed: true,
            InkWell(
              onTap: () => _pick(c),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    Icon(c.leaf ? Icons.text_fields : Icons.link, size: 14, color: colors.quietText),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Text(c.segment,
                            style: const TextStyle(fontFamily: 'monospace', fontSize: 13))),
                    Text(c.javaType, style: TextStyle(fontSize: 12, color: colors.secondaryText)),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
