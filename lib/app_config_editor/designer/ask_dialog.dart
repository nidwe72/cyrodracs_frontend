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

/// Asks before inline forms' new limits are saved (formDesigner.md DS4.21;
/// FD60 A, FD66 A; phase D4b), in the shape of [askVisibility]: "phones: at
/// most 1. In this database 4 contacts have more phones, for example
/// Austrian Chess Federation (2 phones). They cannot be saved until a phone
/// is removed." [pieces] names the inline forms' records (`phones`),
/// [records] the form's (`contacts`); [max] a lowered, [min] a raised limit.
/// True: save anyway. No stored record outside the limits: true at once.
Future<bool> askLimit(BuildContext context, StepHurtInfo hurt,
    {required String code, required String pieces, required String records, int? min, int? max}) async {
  if (hurt.count == 0) return true;
  final one = pieces.endsWith('s') ? pieces.substring(0, pieces.length - 1) : pieces;
  final limit = [if (min != null) 'at least $min', if (max != null) 'at most $max'].join(' and ');
  final n = hurt.capped ? '${hurt.count} or more' : '${hurt.count}';
  final what = max != null ? 'more' : 'fewer';
  final example = hurt.exampleLabel == null
      ? ''
      : ', for example ${hurt.exampleLabel}${hurt.exampleCount == null ? '' : ' (${hurt.exampleCount} ${hurt.exampleCount == 1 ? one : pieces})'}';
  final until = max != null ? 'a $one is removed' : 'a $one is added';
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Stored records break the new limit'),
      content: SizedBox(
        width: 440,
        child: testId(
          'designer.ask.limit',
          Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$code: $limit.'),
            const SizedBox(height: 8),
            testId(
                'designer.ask.records',
                Text('In this database $n $records have $what $pieces$example. '
                    'They cannot be saved until $until.')),
            const SizedBox(height: 8),
            Text('The count is advice from this database, not proof.',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
          ]),
        ),
      ),
      actions: [
        testId('designer.ask.cancel', TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel'))),
        testId('designer.ask.ok', FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save anyway'))),
      ],
    ),
  );
  return ok == true;
}
