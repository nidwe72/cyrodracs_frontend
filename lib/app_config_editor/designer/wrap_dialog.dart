// Wrap and unwrap (formDesigner.md DS4.3; FD51 A, FD56 A; phase D3b): the
// small dialog of a wrap (a Group's title, optional; a Grid's columns,
// required, 2; the first Tab's label, optional, the "asked when added" path)
// and the confirmation of an unwrap naming what goes, read from the tree
// JSON (title, labels, layout, a wizard's after Finish and summary), with the
// tick "keep the rule … on the n pieces" (on by default) and the pieces that
// keep a rule of their own.

import 'package:flutter/material.dart';

import '../../widgets/test_id.dart';
import '../app_config_service.dart';
import 'designer_model.dart';

/// Asks what a wrap in [kind] needs; the values by name (`title`, `columns`,
/// `label`), or null when cancelled. A Box needs nothing (no dialog).
Future<List<ChildValueInput>?> showWrapDialog(BuildContext context, String kind) async {
  if (kind == 'Box') return const [];
  return showDialog<List<ChildValueInput>>(context: context, builder: (_) => _WrapDialog(kind: kind));
}

class _WrapDialog extends StatefulWidget {
  const _WrapDialog({required this.kind});

  final String kind;

  @override
  State<_WrapDialog> createState() => _WrapDialogState();
}

class _WrapDialogState extends State<_WrapDialog> {
  late final TextEditingController _text = TextEditingController(text: widget.kind == 'Grid' ? '2' : '');

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final kind = widget.kind;
    final columns = int.tryParse(_text.text.trim());
    final problem = kind == 'Grid' && (columns == null || columns < 1) ? 'at least 1 column' : null;
    final label = switch (kind) { 'Group' => 'Title (optional)', 'Grid' => 'Columns', _ => 'Label of the first tab (optional)' };
    return AlertDialog(
      title: Text('Wrap in ${kind == 'Grid' ? 'a Grid' : 'a $kind'}'),
      content: SizedBox(
        width: 340,
        child: testId(
          'designer.wrap.value',
          TextField(
            controller: _text,
            autofocus: true,
            keyboardType: kind == 'Grid' ? TextInputType.number : TextInputType.text,
            decoration: InputDecoration(labelText: label, errorText: problem),
            onChanged: (_) => setState(() {}),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        testId(
          'designer.wrap.ok',
          FilledButton(
            onPressed: problem != null
                ? null
                : () {
                    final v = _text.text.trim();
                    Navigator.pop(context, [
                      if (v.isNotEmpty)
                        ChildValueInput.text(switch (kind) { 'Group' => 'title', 'Grid' => 'columns', _ => 'label' }, v),
                    ]);
                  },
            child: const Text('Wrap'),
          ),
        ),
      ],
    );
  }
}

/// Confirms the unwrap of [info]; true: unwrap with the rule kept, false:
/// without it, null: cancelled. Without anything that goes and without a
/// rule no dialog is shown (true).
Future<bool?> showUnwrapDialog(BuildContext context, UnwrapInfo info) async {
  if (info.goes.isEmpty && info.rule == null) return true;
  var keep = true;
  return showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text('Unwrap ${info.code}?'),
        content: SizedBox(
          width: 440,
          child: testId(
            'designer.unwrap',
            Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Its ${info.pieces.length} pieces take its place, in order.', style: const TextStyle(fontSize: 12)),
              if (info.goes.isNotEmpty) ...[
                const SizedBox(height: 8),
                const Text('These go with it:'),
                for (final g in info.goes) Text('• $g', style: const TextStyle(fontSize: 12)),
              ],
              if (info.rule != null) ...[
                const SizedBox(height: 8),
                testId(
                  'designer.unwrap.keepRule',
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: keep,
                    title: Text('keep the rule ${info.rule} on the ${info.ruleTargets} pieces'),
                    onChanged: (v) => setState(() => keep = v ?? true),
                  ),
                ),
                for (final own in info.ownRules) Text('$own keeps its own rule', style: const TextStyle(fontSize: 12)),
              ],
              const SizedBox(height: 8),
              const Text('Undo brings it back.', style: TextStyle(fontSize: 12)),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          testId('designer.unwrap.ok', FilledButton(onPressed: () => Navigator.pop(context, keep), child: const Text('Unwrap'))),
        ],
      ),
    ),
  );
}
