// A path rule of a visibility rule (FD81; formDesigner.md DS4.19; phase
// D3b): "visible when [field ▾] is set / is not set". The fields are the
// form entity's fields (`bindingProposals`, top level); a stored path that
// is not among them stays selectable. Used by a container's Rules section
// and by an Input's.

import 'package:flutter/material.dart';

import '../../widgets/test_id.dart';
import '../app_config_service.dart';

class PathRuleField extends StatefulWidget {
  const PathRuleField({
    super.key,
    required this.id,
    required this.service,
    required this.formCode,
    required this.path,
    required this.notSet,
    required this.onChanged,
    this.readOnly = false,
  });

  /// The test id's stem: `<id>.path`, `<id>.when`.
  final String id;
  final AppConfigService service;

  /// The form whose entity's fields are offered; null: only the stored path.
  final String? formCode;
  final String? path;

  /// "is not set" (the rule's negate).
  final bool notSet;
  final void Function(String? path, bool notSet) onChanged;
  final bool readOnly;

  @override
  State<PathRuleField> createState() => _PathRuleFieldState();
}

class _PathRuleFieldState extends State<PathRuleField> {
  late final Future<List<String>> _fields = _load();

  Future<List<String>> _load() async {
    final code = widget.formCode;
    if (code == null) return const [];
    try {
      final f = await widget.service.fetchFormFields(code);
      return [for (final c in f.completions) c.segment];
    } catch (_) {
      return const [];
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<String>>(
        future: _fields,
        builder: (context, snap) {
          final path = widget.path ?? '';
          final items = {'', ...?snap.data, if (path.isNotEmpty) path}.toList();
          // "visible when" above the row: the sidebar is narrow
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('or visible when a field', style: TextStyle(fontSize: 11, color: Colors.grey.shade700)),
            const SizedBox(height: 6),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: testId(
                  '${widget.id}.path',
                  DropdownButtonFormField<String>(
                    key: ValueKey('${widget.id}.path.${snap.hasData}.$path'),
                    initialValue: path,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'field', isDense: true),
                    items: [
                      for (final c in items) DropdownMenuItem(value: c, child: Text(c.isEmpty ? '(no field)' : c))
                    ],
                    onChanged:
                        widget.readOnly ? null : (c) => widget.onChanged((c ?? '').isEmpty ? null : c, widget.notSet),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 116,
                child: testId(
                  '${widget.id}.when',
                  DropdownButtonFormField<bool>(
                    key: ValueKey('${widget.id}.when.${widget.notSet}'),
                    initialValue: widget.notSet,
                    isExpanded: true,
                    decoration: const InputDecoration(isDense: true),
                    items: const [
                      DropdownMenuItem(value: false, child: Text('is set')),
                      DropdownMenuItem(value: true, child: Text('is not set')),
                    ],
                    onChanged:
                        widget.readOnly || path.isEmpty ? null : (v) => widget.onChanged(widget.path, v ?? false),
                  ),
                ),
              ),
            ]),
          ]);
        },
      );
}
