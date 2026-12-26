/// Filter-input widget kinds supported by the inline column filter, returned
/// by the backend's `columnFilterMetadata` query. Mirrors the backend
/// `ColumnFilterType` enum.
enum ColumnFilterType {
  /// A text filter.
  string,
  /// A numeric filter.
  number,
  /// A date filter.
  date,
  /// A year-and-month filter.
  yearMonth,
  /// A date-and-time filter.
  datetime,
  /// A yes/no filter.
  boolean,
  /// A filter over the constants of an enum.
  entityEnum,    // Dart name avoids clash with the language `enum` keyword
  /// A filter over referenced entities.
  entityRef,
  /// A column the inline filter cannot filter.
  unsupported;

  /// The filter type for a backend wire value (`YEAR_MONTH`); unknown values give `unsupported`.
  static ColumnFilterType fromWire(String value) {
    return switch (value) {
      'STRING' => ColumnFilterType.string,
      'NUMBER' => ColumnFilterType.number,
      'DATE' => ColumnFilterType.date,
      'YEAR_MONTH' => ColumnFilterType.yearMonth,
      'DATETIME' => ColumnFilterType.datetime,
      'BOOLEAN' => ColumnFilterType.boolean,
      'ENUM' => ColumnFilterType.entityEnum,
      'ENTITY_REF' => ColumnFilterType.entityRef,
      _ => ColumnFilterType.unsupported,
    };
  }
}

/// Per-column filter descriptor returned by `columnFilterMetadata`.
class ColumnFilterMeta {
  /// The key of the column the descriptor belongs to.
  final String columnKey;
  /// The kind of filter input the column gets.
  final ColumnFilterType filterType;
  /// The code of the entity renderer that shows referenced entities, if any.
  final String? entityRendererRef;
  /// The constants an enum filter offers, if any.
  final List<String>? enumValues;

  /// CF3.4.5 — surfaces the column's `restrictByVisibleRows` flag for the
  /// admin editor checkbox. Defaults to true (matches backend default).
  /// Runtime filter widgets do NOT read this — backend handles the flag
  /// inside `enumValuesForColumn` / `entityRefPickerCandidates`.
  final bool restrictByVisibleRows;

  /// Creates a descriptor; [restrictByVisibleRows] defaults to true.
  ColumnFilterMeta({
    required this.columnKey,
    required this.filterType,
    this.entityRendererRef,
    this.enumValues,
    this.restrictByVisibleRows = true,
  });

  /// Reads a descriptor from the JSON of `columnFilterMetadata`.
  factory ColumnFilterMeta.fromJson(Map<String, dynamic> json) {
    return ColumnFilterMeta(
      columnKey: json['columnKey'] as String,
      filterType: ColumnFilterType.fromWire(json['filterType'] as String),
      entityRendererRef: json['entityRendererRef'] as String?,
      enumValues: (json['enumValues'] as List<dynamic>?)?.cast<String>(),
      restrictByVisibleRows: json['restrictByVisibleRows'] as bool? ?? true,
    );
  }
}
