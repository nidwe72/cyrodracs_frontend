// The tidy-up after a container got a rule (formDesigner.md DS4.3, FD52 A;
// phase D3b): the server proposes the rows that go (the same rule on a
// piece inside, a reload now covered by the container's), the rows that
// come, and the rows it keeps, with their reasons. Apply runs it as its own
// step; Not now keeps everything.

import 'package:flutter/material.dart';

import '../../widgets/test_id.dart';
import '../app_config_service.dart';

/// Shows [info] for container [what] ("Group group"); true: Apply.
Future<bool> showTidyUpDialog(BuildContext context, String what, RuleTidyUpInfo info) async {
  Widget rows(String id, String title, List<TidyRowInfo> list) => list.isEmpty
      ? const SizedBox.shrink()
      : testId(
          id,
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w500)),
              for (final r in list)
                Text('• ${r.piece}: ${r.what}${r.reason == null ? '' : ' (${r.reason})'}', style: const TextStyle(fontSize: 12)),
            ]),
          ),
        );
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Tidy the rules under $what?'),
      content: SizedBox(
        width: 480,
        child: testId(
          'designer.tidyUp',
          SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('The rule ${info.rule ?? ''} now hides everything inside. Some rows of the pieces inside say the same.',
                  style: const TextStyle(fontSize: 12)),
              rows('designer.tidyUp.out', 'These go:', info.outRows),
              rows('designer.tidyUp.in', 'These come:', info.inRows),
              rows('designer.tidyUp.kept', 'These stay:', info.kept),
              if (info.note != null)
                Padding(padding: const EdgeInsets.only(top: 8), child: Text(info.note!, style: const TextStyle(fontSize: 12))),
            ]),
          ),
        ),
      ),
      actions: [
        testId('designer.tidyUp.notNow', TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Not now'))),
        testId('designer.tidyUp.apply', FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Apply'))),
      ],
    ),
  );
  return ok == true;
}
