import 'data_form_element.dart';

/// A configured form: its code, its entity and its elements.
class DataForm {
  /// The form's code.
  final String? code;
  /// The entity the form edits; null or empty for a form without one.
  final String? entityValue;
  /// The form's elements, in order.
  final List<DataFormElement> elements;

  /// Creates a form with the given [elements].
  const DataForm({this.code, this.entityValue, required this.elements});

  /// Whether the form edits an entity.
  bool get hasEntity => entityValue != null && entityValue!.isNotEmpty;

  /// Reads a form, with its elements, from the backend's JSON.
  factory DataForm.fromJson(Map<String, dynamic> json) {
    return DataForm(
      code: json['code'] as String?,
      entityValue: json['entityValue'] as String?,
      elements: (json['elements'] as List<dynamic>)
          .map((e) => DataFormElement.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
