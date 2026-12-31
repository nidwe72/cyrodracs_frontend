// The layout and the hints of a piece in its panel (formDesigner.md DS4.6;
// D3-6; phase D3b): the layout of a Box's children or of a slot owner's
// content (side by side ⇄ one below the other ⇄ grid ⇄ form, columns,
// columns when compact, column widths "1 : 1", keep in one line, spacing),
// saved with `setConfigLayout`, a replacement confirming what goes; the
// hints the parent's layout reads (an HBox: the share; a Grid: the span),
// the others greyed "ignored here", saved with `setConfigNodeHints`; and a
// Group's title (insert / change / delete of its title Literal, K6).

import 'package:flutter/material.dart';

import '../../core/models/app_config_node.dart';
import '../../widgets/test_id.dart';
import '../app_config_service.dart';
import 'designer_model.dart';

/// Runs one named step (the editor's `_step`); true when done.
typedef LayoutStep = Future<bool> Function(String name, Future<AppConfigNode?> Function() run);

/// The layout kinds in the admin's words.
const layoutWords = {
  'HBoxLayout': 'side by side',
  'VBoxLayout': 'one below the other',
  'GridLayout': 'grid',
  'FormLayout': 'form',
};

/// What a replacement of [json] (a layout row) by another kind loses: its
/// set values in words ("columns 2", "column widths 2 : 1").
List<String> layoutLosses(Map<String, dynamic> json) => [
      if (json['columns'] != null) 'columns ${json['columns']}',
      if (json['columnsWhenCompact'] != null) 'columns when compact ${json['columnsWhenCompact']}',
      if (json['columnWeights'] is List && (json['columnWeights'] as List).isNotEmpty)
        'column widths ${(json['columnWeights'] as List).join(' : ')}',
      if (json['keepInOneLine'] == true) 'keep in one line',
      if (json['spacing'] != null) 'spacing ${json['spacing']}',
    ];

class LayoutSection extends StatefulWidget {
  const LayoutSection({
    super.key,
    required this.service,
    required this.step,
    this.slot,
    this.layoutOwnerId,
    this.slotName,
    this.piece,
    this.readOnly = false,
  });

  final AppConfigService service;
  final LayoutStep step;

  /// The slot whose layout is edited (a Box's children, a content); null: none.
  final DesignerSlot? slot;

  /// The owner the layout is written on (the Box, the Group, the form).
  final int? layoutOwnerId;

  /// null for a Box, `content` for a Group / Tab / Step / form.
  final String? slotName;

  /// The piece whose hints and Group title are edited; null: none.
  final DesignerBox? piece;
  final bool readOnly;

  @override
  State<LayoutSection> createState() => _LayoutSectionState();
}

class _LayoutSectionState extends State<LayoutSection> {
  late String _kind = widget.slot?.layout ?? 'FormLayout';
  late final _columns = TextEditingController(text: '${widget.slot?.layoutJson['columns'] ?? ''}');
  late final _compact = TextEditingController(text: '${widget.slot?.layoutJson['columnsWhenCompact'] ?? ''}');
  late final _weights = TextEditingController(
      text: ((widget.slot?.layoutJson['columnWeights'] as List?) ?? const []).join(' : '));
  late final _spacing = TextEditingController(text: '${widget.slot?.layoutJson['spacing'] ?? ''}');
  late bool _keep = widget.slot?.keepInOneLine ?? false;
  late final _stretch = TextEditingController(text: _hint('stretch'));
  late final _span = TextEditingController(text: _hint('columnSpan'));
  late final _title = TextEditingController(text: _titleText ?? '');

  String _hint(String name) => '${widget.piece?.hints[name] ?? ''}';

  Map<String, dynamic> get _titleJson {
    final t = widget.piece?.json['title'];
    return t is Map ? t.cast<String, dynamic>() : const {};
  }

  Map<String, dynamic>? get _titleLiteral => ((_titleJson['children'] as List?) ?? const [])
      .whereType<Map>()
      .map((m) => m.cast<String, dynamic>())
      .where((m) => m['kind'] == 'Literal')
      .firstOrNull;

  String? get _titleText => _titleLiteral?['value'] as String?;

  @override
  void dispose() {
    for (final c in [_columns, _compact, _weights, _spacing, _stretch, _span, _title]) {
      c.dispose();
    }
    super.dispose();
  }

  String get _ownerCode => widget.slot?.ownerCode ?? '';

  Future<void> _saveLayout() async {
    final slot = widget.slot;
    final owner = widget.layoutOwnerId;
    if (slot == null || owner == null) return;
    final stored = slot.layout ?? 'FormLayout';
    if (_kind != stored && slot.layoutId != null) {
      final losses = layoutLosses(slot.layoutJson);
      if (losses.isNotEmpty) {
        final ok = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text('Replace the layout of $_ownerCode?'),
            content: testId('designer.layout.replace',
                Text('${layoutWords[stored]} becomes ${layoutWords[_kind]}. These go: ${losses.join(', ')}.')),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
              testId('designer.layout.replace.ok',
                  FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Replace'))),
            ],
          ),
        );
        if (ok != true) return;
      }
    }
    String? v(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final values = <ChildValueInput>[
      if (_kind == 'GridLayout') ...[
        if (v(_columns) != null || slot.layout == 'GridLayout') ChildValueInput.text('columns', v(_columns)),
        if (v(_compact) != null || slot.layoutJson['columnsWhenCompact'] != null)
          ChildValueInput.text('columnsWhenCompact', v(_compact)),
        if (v(_weights) != null || slot.columnWeights.isNotEmpty) ChildValueInput.text('columnWeights', v(_weights)),
      ],
      if (_kind == 'HBoxLayout' && (_keep || slot.keepInOneLine)) ChildValueInput.text('keepInOneLine', _keep ? 'true' : null),
      if (_kind != 'FormLayout' && (v(_spacing) != null || slot.layoutJson['spacing'] != null))
        ChildValueInput.text('spacing', v(_spacing)),
    ];
    await widget.step('layout of $_ownerCode → ${layoutWords[_kind]}',
        () => widget.service.setLayout(owner, slot: widget.slotName, kind: _kind, values: values));
  }

  Future<void> _saveHints() async {
    final p = widget.piece;
    final id = p?.id;
    if (p == null || id == null) return;
    final span = _span.text.trim();
    final stretch = _stretch.text.trim();
    final values = <ChildValueInput>[
      if (span != _hint('columnSpan')) ChildValueInput.text('columnSpan', span.isEmpty ? null : span),
      if (stretch != _hint('stretch')) ChildValueInput.text('stretch', stretch.isEmpty ? null : stretch),
    ];
    if (values.isEmpty) return;
    await widget.step(span != _hint('columnSpan') ? 'span of ${p.code}' : 'width of ${p.code}',
        () => widget.service.setNodeHints(id, values));
  }

  Future<void> _saveTitle() async {
    final p = widget.piece;
    final id = p?.id;
    if (p == null || id == null) return;
    final text = _title.text.trim();
    final literal = _titleLiteral;
    final literalId = (literal?['id'] as num?)?.toInt();
    if (text == (_titleText ?? '')) return;
    await widget.step('title of ${p.code}', () {
      if (literalId == null) {
        return widget.service.insertNode(
            parentId: id,
            slot: 'title',
            typeCode: 'Literal',
            code: '${p.code}_label',
            values: [ChildValueInput.text('LiteralValue', text)]);
      }
      if (text.isEmpty) return widget.service.deleteNode(literalId);
      return widget.service.setChildValues(literalId, values: [ChildValueInput.text('LiteralValue', text)]);
    });
  }

  Widget _number(String id, String label, TextEditingController c, {String? hint, String? greyed}) => testId(
        id,
        TextField(
          controller: c,
          readOnly: widget.readOnly || greyed != null,
          enabled: greyed == null,
          decoration: InputDecoration(labelText: label, isDense: true, hintText: hint, helperText: greyed),
          onChanged: (_) => setState(() {}),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final slot = widget.slot;
    final piece = widget.piece;
    final parent = piece?.slot;
    final parentLayout = parent?.layout ?? 'FormLayout';
    final small = TextStyle(fontSize: 11, color: Colors.grey.shade700);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (piece?.kind == 'Group') ...[
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: _number('designer.group.title', 'Title (optional)', _title)),
          testId(
              'designer.group.title.save',
              TextButton(
                  onPressed: widget.readOnly || _title.text.trim() == (_titleText ?? '') ? null : _saveTitle,
                  child: const Text('Save title'))),
        ]),
      ],
      if (slot != null && widget.layoutOwnerId != null) ...[
        const SizedBox(height: 12),
        testId('designer.layout', Text('Layout', style: Theme.of(context).textTheme.titleSmall)),
        Text('How the pieces inside are arranged.', style: small),
        testId(
          'designer.layout.kind',
          DropdownButtonFormField<String>(
            initialValue: _kind,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'arranged', isDense: true),
            items: [for (final e in layoutWords.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: widget.readOnly ? null : (k) => setState(() => _kind = k ?? _kind),
          ),
        ),
        if (_kind == 'GridLayout') ...[
          _number('designer.layout.columns', 'columns', _columns, hint: '2'),
          _number('designer.layout.columnsWhenCompact', 'columns when compact', _compact, hint: '1'),
          _number('designer.layout.columnWeights', 'column widths', _weights, hint: '1 : 1'),
        ],
        if (_kind == 'HBoxLayout')
          testId(
            'designer.layout.keepInOneLine',
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('keep in one line on a phone'),
              value: _keep,
              onChanged: widget.readOnly ? null : (b) => setState(() => _keep = b ?? false),
            ),
          ),
        if (_kind != 'FormLayout') _number('designer.layout.spacing', 'spacing', _spacing),
        Align(
          alignment: Alignment.centerLeft,
          child: testId('designer.layout.save',
              TextButton(onPressed: widget.readOnly ? null : _saveLayout, child: const Text('Save layout'))),
        ),
      ],
      if (piece != null && parent != null && piece.id != null && !piece.isPage) ...[
        const SizedBox(height: 12),
        testId('designer.hints', Text('In ${parent.ownerCode}', style: Theme.of(context).textTheme.titleSmall)),
        Text('What the place around it reads (${layoutWords[parentLayout] ?? parentLayout}).', style: small),
        _number('designer.hints.columnSpan', 'column span', _span,
            hint: '1', greyed: parentLayout == 'GridLayout' ? null : 'ignored here: only a grid reads it'),
        _number('designer.hints.stretch', 'share of the width', _stretch,
            hint: '1',
            greyed: parentLayout == 'HBoxLayout' || (parent.formContent && piece.isTable)
                ? null
                : 'ignored here: only side by side reads it'),
        Align(
          alignment: Alignment.centerLeft,
          child: testId('designer.hints.save',
              TextButton(onPressed: widget.readOnly ? null : _saveHints, child: const Text('Save hints'))),
        ),
      ],
    ]);
  }
}
