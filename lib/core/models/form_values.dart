// Comparing form values (bug-fix plan B2: a reliable "unsaved changes").

/// A value as the form compares it: empty text and empty lists are "no
/// value", whole doubles equal ints (12.0 == 12); a number and a text
/// that parses to it are equal ("12.50" == 12.5, see [formValueEqual]).
Object? normalizeFormValue(Object? v) {
  if (v is String) return v.isEmpty ? null : v;
  if (v is List) return v.isEmpty ? null : v.map(normalizeFormValue).toList();
  if (v is double && v == v.truncateToDouble() && v.isFinite) return v.toInt();
  return v;
}

bool _equal(Object? a, Object? b) {
  final na = normalizeFormValue(a), nb = normalizeFormValue(b);
  if (na is List && nb is List) {
    if (na.length != nb.length) return false;
    for (var i = 0; i < na.length; i++) {
      if (!_equal(na[i], nb[i])) return false;
    }
    return true;
  }
  if (na is num && nb is num) return na == nb;
  // A decimal arrives as text with its scale ("12.50", FB7, `dataForms.md`
  // DF2); typed into a number field it becomes a number (12.5): the same value
  if (na is num && nb is String) return num.tryParse(nb) == na;
  if (na is String && nb is num) return num.tryParse(na) == nb;
  if (na != null && nb != null && na.runtimeType != nb.runtimeType) {
    return na.toString() == nb.toString();
  }
  return na == nb;
}

/// Whether two value maps hold the same values (keys missing on one side
/// count as "no value").
bool formValuesEqual(Map<String, dynamic>? a, Map<String, dynamic>? b) {
  final keys = {...?a?.keys, ...?b?.keys};
  for (final k in keys) {
    if (!_equal(a?[k], b?[k])) return false;
  }
  return true;
}

/// Whether two single form values are the same (see [normalizeFormValue]).
bool formValueEqual(Object? a, Object? b) => _equal(a, b);

/// The values a form sends (FB2, `dataForms.md` DF1.2): of a stored
/// record all of [values]; of a new record only those in [sentKeys] (the
/// elements the user changed and the bound ones), so an untouched field
/// keeps the entity's default on the server.
Map<String, dynamic> valuesToSend(Map<String, dynamic> values,
        {required bool isNew, required Set<String> sentKeys}) =>
    isNew
        ? {
            for (final e in values.entries)
              if (sentKeys.contains(e.key)) e.key: e.value,
          }
        : values;
