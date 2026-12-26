// Value formats shared by the field widgets and the renderer.

import 'package:flutter/material.dart';

/// A read-only value as text: a list joined by ", ", a whole double
/// without ".0".
String displayText(dynamic v) {
  if (v == null) return '';
  if (v is List) return v.join(', ');
  if (v is double && v == v.truncateToDouble()) return v.toInt().toString();
  return v.toString();
}

/// ISO date `yyyy-MM-dd`.
String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// ISO time `HH:mm`.
String isoTime(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// `HH:mm` of an ISO time or date-time text (`10:30:00`, `2026-01-02T10:30`).
String? timePart(String? s) {
  if (s == null || s.isEmpty) return null;
  final t = s.contains('T') ? s.split('T')[1] : s;
  return t.length >= 5 ? t.substring(0, 5) : t;
}

/// The time of an ISO time or date-time text; null when there is none.
TimeOfDay? parseTime(String? s) {
  final t = timePart(s);
  if (t == null) return null;
  final parts = t.split(':');
  if (parts.length < 2) return null;
  final h = int.tryParse(parts[0]), m = int.tryParse(parts[1]);
  return h == null || m == null ? null : TimeOfDay(hour: h, minute: m);
}
