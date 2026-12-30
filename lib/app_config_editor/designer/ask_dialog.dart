// The question before a step that would hide stored values
// (formDesigner.md DS4.19; FD48 A, FD49 A, D2-confirm 3, FD60 A, FD66 A;
// phase D2b): the new visibility rules, the fields they hide, how many
// stored records would lose a value at their next save "in this database"
// (advice, not proof; capped) and one example record. The shape of D4's
// limit question (`designer.ask.limit`), so D4 reuses it.

import 'package:flutter/material.dart';

import '../../widgets/test_id.dart';
import '../app_config_service.dart';

/// Asks before a step ([action]: "Move", "Add", "Save") that gives fields a
/// new visibility rule ([hurt]); true: go on. Nothing to ask ([hurt] has
/// no rule): true at once.
Future<bool> askVisibility(BuildContext context, StepHurtInfo hurt, {required String action}) async {
  if (hurt.none) return true;
  final fields = hurt.fields.join(', ');
  final rules = hurt.rules.join(' and ');
  final n = hurt.capped ? '${hurt.count} or more' : '${hurt.count}';
  final records = hurt.count == 0
      ? 'In this database no stored record has a value there yet.'
      : 'In this database $n ${hurt.count == 1 ? 'record has' : 'records have'} a value that would be emptied '
          'at the next save${hurt.exampleLabel == null ? '' : ', for example ${hurt.exampleLabel}'}.';
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Hidden fields are saved empty'),
      content: SizedBox(
        width: 440,
        child: testId(
          'designer.ask.visibility',
          Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$fields will be hidden by $rules.'),
            const SizedBox(height: 8),
            testId('designer.ask.records', Text(records)),
            const SizedBox(height: 8),
            Text('Undo brings back the form, not the lost values.',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
          ]),
        ),
      ),
      actions: [
        testId('designer.ask.cancel', TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel'))),
        testId('designer.ask.ok', FilledButton(onPressed: () => Navigator.pop(context, true), child: Text('$action anyway'))),
      ],
    ),
  );
  return ok == true;
}
