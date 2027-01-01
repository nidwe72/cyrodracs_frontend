// "New wizard from this form" (formDesigner.md DS4.22; FD54 A; phase D4b):
// the server's proposal (`configWizardProposal`) as a dialog: one step per
// part of the form, each with a tick box and an editable label; the pieces
// of a step listed, the ones left out greyed with their reason; the reload
// entries the copy drops; the new form's code and label. Create sends the
// ticked steps with their ticked pieces (`newWizardFromForm`).

import 'package:flutter/material.dart';

import '../../widgets/test_id.dart';
import '../app_config_service.dart';

/// What the admin chose: the new form's [code] and [label] and the steps.
typedef NewWizardChoice = ({String code, String? label, List<({String? label, List<int> ids})> steps});

/// Shows the proposal [proposal] of form [formCode]; null: cancelled.
/// [taken] are the codes of the forms (a new code must be new).
Future<NewWizardChoice?> showNewWizardDialog(BuildContext context,
    {required String formCode, required WizardProposalInfo proposal, required Set<String> taken}) {
  return showDialog<NewWizardChoice>(
    context: context,
    builder: (_) => _NewWizardDialog(formCode: formCode, proposal: proposal, taken: taken),
  );
}

class _NewWizardDialog extends StatefulWidget {
  const _NewWizardDialog({required this.formCode, required this.proposal, required this.taken});

  final String formCode;
  final WizardProposalInfo proposal;
  final Set<String> taken;

  @override
  State<_NewWizardDialog> createState() => _NewWizardDialogState();
}

class _NewWizardDialogState extends State<_NewWizardDialog> {
  late final TextEditingController _code = TextEditingController(text: widget.proposal.code);
  late final TextEditingController _label = TextEditingController(text: widget.proposal.label ?? '');
  late final List<TextEditingController> _stepLabels = [
    for (final s in widget.proposal.steps) TextEditingController(text: s.label ?? ''),
  ];
  late final List<bool> _ticked = [for (final s in widget.proposal.steps) s.ticked];

  @override
  void dispose() {
    _code.dispose();
    _label.dispose();
    for (final c in _stepLabels) {
      c.dispose();
    }
    super.dispose();
  }

  String? get _problem {
    final c = _code.text.trim();
    if (c.isEmpty) return 'A code is needed';
    if (widget.taken.contains(c)) return "'$c' is a form already";
    if (!_ticked.contains(true)) return 'Tick at least one step';
    return null;
  }

  NewWizardChoice _choice() => (
        code: _code.text.trim(),
        label: _label.text.trim().isEmpty ? null : _label.text.trim(),
        steps: [
          for (var i = 0; i < widget.proposal.steps.length; i++)
            if (_ticked[i])
              (
                label: _stepLabels[i].text.trim().isEmpty ? null : _stepLabels[i].text.trim(),
                ids: [for (final p in widget.proposal.steps[i].pieces) if (p.ticked) p.id],
              ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final problem = _problem;
    final steps = widget.proposal.steps;
    final grey = TextStyle(fontSize: 11, color: Colors.grey.shade600);
    return AlertDialog(
      title: Text('New wizard from ${widget.formCode}'),
      content: SizedBox(
        width: 560,
        child: testId(
          'designer.newWizard',
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 520),
            child: ListView(shrinkWrap: true, children: [
              Row(children: [
                Expanded(
                  child: testId(
                    'designer.newWizard.code',
                    TextField(
                      controller: _code,
                      decoration: InputDecoration(labelText: 'Code', isDense: true, errorText: _code.text.trim().isEmpty ? null : (widget.taken.contains(_code.text.trim()) ? problem : null)),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: testId(
                    'designer.newWizard.formLabel',
                    TextField(controller: _label, decoration: const InputDecoration(labelText: 'Label', isDense: true)),
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              Text('One step per part of ${widget.formCode}; the pieces are copied with their rules, '
                  '${widget.formCode} stays as it is. After Finish opens ${widget.formCode}.',
                  style: const TextStyle(fontSize: 12)),
              const SizedBox(height: 8),
              for (var i = 0; i < steps.length; i++)
                testId(
                  'designer.newWizard.step.$i',
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        testId(
                          'designer.newWizard.step.$i.tick',
                          Checkbox(value: _ticked[i], onChanged: (v) => setState(() => _ticked[i] = v ?? false)),
                        ),
                        Text('${i + 1} ', style: const TextStyle(fontWeight: FontWeight.w600)),
                        Expanded(
                          child: testId(
                            'designer.newWizard.step.$i.label',
                            TextField(
                              controller: _stepLabels[i],
                              enabled: _ticked[i],
                              decoration: const InputDecoration(isDense: true, hintText: 'no label: step1, step2 …'),
                            ),
                          ),
                        ),
                      ]),
                      if (steps[i].reason != null)
                        Padding(
                          padding: const EdgeInsets.only(left: 48),
                          child: testId('designer.newWizard.step.$i.reason', Text(steps[i].reason!, style: grey)),
                        ),
                      Padding(
                        padding: const EdgeInsets.only(left: 48),
                        child: Wrap(spacing: 8, runSpacing: 2, children: [
                          for (final p in steps[i].pieces)
                            testId(
                              'designer.newWizard.piece.${p.code}',
                              Text(p.ticked ? p.code : '${p.code} (${p.reason ?? 'left out'})',
                                  style: p.ticked && _ticked[i]
                                      ? const TextStyle(fontSize: 12)
                                      : TextStyle(fontSize: 12, color: Colors.grey.shade500)),
                            ),
                        ]),
                      ),
                    ]),
                  ),
                ),
              if (widget.proposal.leftOut.isNotEmpty) ...[
                const SizedBox(height: 4),
                const Text('Removed from the copies:', style: TextStyle(fontSize: 12)),
                for (final r in widget.proposal.leftOut)
                  testId('designer.newWizard.leftOut.${r.piece}',
                      Text('${r.piece}: ${r.what}${r.reason == null ? '' : ' (${r.reason})'}', style: grey)),
              ],
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        testId(
          'designer.newWizard.ok',
          FilledButton(onPressed: problem == null ? () => Navigator.pop(context, _choice()) : null, child: const Text('Create')),
        ),
      ],
    );
  }
}
