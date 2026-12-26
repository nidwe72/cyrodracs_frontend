import 'package:flutter/material.dart';

import 'field_ids.dart';
import 'field_model.dart';

/// MULTI_SELECT: the chosen options as chips; a click opens a dialog with
/// one checkbox per option (stored values that are no longer options stay
/// in it), confirmed with OK. The dialog's Cancel is `dialog.cancel`.
class MultiSelectField extends FieldWidget<List<String>> {
  /// Creates a multi-select on [model] with [options].
  const MultiSelectField({super.key, required super.model, required super.label, required this.options});

  /// The options offered.
  final List<String> options;

  @override
  State<MultiSelectField> createState() => _MultiSelectFieldState();
}

class _MultiSelectFieldState extends FieldWidgetState<List<String>, MultiSelectField> {
  late final Set<String> _selected = {...widget.model.value};

  Future<void> _open() async {
    if (readOnly) return;
    final temp = Set<String>.from(_selected);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(label),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: {...widget.options, ...temp}
                .map((o) => CheckboxListTile(
                      title: Text(o),
                      value: temp.contains(o),
                      dense: true,
                      onChanged: (v) => setDialogState(() {
                        if (v == true) {
                          temp.add(o);
                        } else {
                          temp.remove(o);
                        }
                      }),
                    ))
                .toList(),
          ),
          actions: [
            partTestId('dialog', 'cancel',
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel'))),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('OK')),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      setState(() {
        _selected.clear();
        _selected.addAll(temp);
      });
      write(_selected.toList());
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _open,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          errorText: message,
          enabled: !readOnly,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          suffixIcon: const Icon(Icons.arrow_drop_down),
        ),
        child: Wrap(
          spacing: 4,
          runSpacing: 2,
          children: _selected.isEmpty
              ? [const SizedBox(height: 20)]
              : _selected
                  .map((s) => Chip(
                        label: Text(s, style: const TextStyle(fontSize: 12)),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                      ))
                  .toList(),
        ),
      ),
    );
  }
}
