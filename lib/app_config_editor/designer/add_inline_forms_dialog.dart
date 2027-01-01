// Adding inline forms from the Pieces tab or a place's ＋ (formDesigner.md
// DS4.21; FD42 A, FD43 A, FD84 A; phase D4b): the form first, from
// `configChoiceList(FormRef, form)` with each form's grey line (its link,
// what it leaves out); a form that would show itself or a wizard form is
// greyed with the reason and cannot be picked (nothing is sent for it);
// then the link of the picked form (one link: picked at once).

import 'package:flutter/material.dart';

import '../../widgets/test_id.dart';
import '../app_config_service.dart';

/// Asks form and link for new inline forms; null: cancelled.
Future<({String form, String link})?> showAddInlineFormsDialog(BuildContext context,
    {required Future<List<ConfigChoice>> choices}) {
  return showDialog<({String form, String link})>(
    context: context,
    builder: (_) => _AddInlineFormsDialog(choices: choices),
  );
}

class _AddInlineFormsDialog extends StatefulWidget {
  const _AddInlineFormsDialog({required this.choices});

  final Future<List<ConfigChoice>> choices;

  @override
  State<_AddInlineFormsDialog> createState() => _AddInlineFormsDialogState();
}

class _AddInlineFormsDialogState extends State<_AddInlineFormsDialog> {
  ConfigChoice? _form;
  String? _link;

  void _pick(ConfigChoice c) => setState(() {
        _form = c;
        final links = c.links;
        _link = links.length == 1 ? links.single : null;
      });

  @override
  Widget build(BuildContext context) {
    final form = _form;
    return AlertDialog(
      title: const Text('Add inline forms'),
      content: SizedBox(
        width: 460,
        child: testId(
          'designer.addInlineForms',
          FutureBuilder<List<ConfigChoice>>(
            future: widget.choices,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) return const LinearProgressIndicator();
              final all = snap.data ?? const <ConfigChoice>[];
              if (all.isEmpty) return const Text('No form of an entity that links to this form.');
              return ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420),
                child: ListView(shrinkWrap: true, children: [
                  const Text('Form (one small form per record):', style: TextStyle(fontWeight: FontWeight.w600)),
                  for (final c in all)
                    testId(
                      'designer.addInlineForms.form.${c.code}',
                      ListTile(
                        dense: true,
                        enabled: c.offered,
                        selected: form?.code == c.code,
                        leading: Icon(form?.code == c.code ? Icons.radio_button_checked : Icons.radio_button_unchecked, size: 18),
                        title: Text(c.code),
                        subtitle: c.note == null ? null : Text(c.note!, style: const TextStyle(fontSize: 11)),
                        onTap: c.offered ? () => _pick(c) : null,
                      ),
                    ),
                  if (form != null) ...[
                    const SizedBox(height: 8),
                    Text('Link of ${form.code} to this record:', style: const TextStyle(fontWeight: FontWeight.w600)),
                    for (final l in form.links)
                      testId(
                        'designer.addInlineForms.link.$l',
                        ListTile(
                          dense: true,
                          selected: _link == l,
                          leading: Icon(_link == l ? Icons.radio_button_checked : Icons.radio_button_unchecked, size: 18),
                          title: Text(l),
                          onTap: () => setState(() => _link = l),
                        ),
                      ),
                  ],
                ]),
              );
            },
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        testId(
          'designer.addInlineForms.ok',
          FilledButton(
            onPressed: form == null || _link == null ? null : () => Navigator.pop(context, (form: form.code, link: _link!)),
            child: const Text('Add'),
          ),
        ),
      ],
    );
  }
}
