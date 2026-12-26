import 'package:flutter/material.dart';

import '../filters/entity_ref_filter_input.dart';
import 'field_model.dart';
import 'locked_value.dart';

/// A searchable select (`filteredEntitySelect.md` F9): too many candidates
/// to list, so the field searches as the user types. The value is
/// `{id, label}` or null. The candidates come from [fetchPage] (the
/// caller's query; the field never calls the server itself). Parts
/// `<base>.search`, `<base>.option`, `<base>.more`. Read-only: the label as
/// a locked value.
class SearchableSelectField extends FieldWidget<Map<String, dynamic>?> {
  /// Creates a searchable select on [model]; candidates from [fetchPage].
  const SearchableSelectField({
    super.key,
    required super.model,
    required super.label,
    required this.fetchPage,
    this.elementCode = '',
    this.testIdBase,
  });

  /// Fetches a page of candidates for a search text.
  final CandidatePageFetcher fetchPage;

  /// The element's code (the search widget's column key).
  final String elementCode;

  /// The base test ID the parts are named from (given by the renderer).
  final String? testIdBase;

  @override
  State<SearchableSelectField> createState() => _SearchableSelectFieldState();
}

class _SearchableSelectFieldState extends FieldWidgetState<Map<String, dynamic>?, SearchableSelectField> {
  @override
  Widget build(BuildContext context) {
    final value = widget.model.value;
    if (readOnly) {
      return LockedValue(
          label: widget.label, text: value?['label']?.toString() ?? '', testIdBase: widget.testIdBase);
    }
    return EntityRefFilterInput(
      columnKey: widget.elementCode,
      value: value,
      decoration: InputDecoration(labelText: label, errorText: message),
      testIdPrefix: widget.testIdBase,
      fetchPage: widget.fetchPage,
      onChanged: write,
    );
  }
}
