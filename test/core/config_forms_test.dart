import 'package:cyrodracs_frontend/core/config_forms.dart';
import 'package:cyrodracs_frontend/core/description.dart';
import 'package:cyrodracs_frontend/core/list_source.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every coded config form is built here (widgetLibrary.md WG6): its code
/// has the reserved prefix and no dot (it fits the dotted test IDs), its
/// description survives the JSON round trip, its fields are writable, and
/// it asks lists only from the framework's built-in lists (`cy:`), which
/// never filter by a form (WG5.2: a coded form on a form-filtered
/// provider would show more than a form's select).
void main() {
  for (final entry in ConfigForms.byNodeType.entries) {
    group('coded form of ${entry.key}', () {
      final form = entry.value;

      test('code with the prefix, no dot; the node type as its record', () {
        expect(form.code, startsWith(ConfigForms.prefix));
        expect(form.code, isNot(contains('.')));
        expect(form.entityValue, entry.key);
        expect(ConfigForms.forNodeType(entry.key), same(form));
      });

      test('JSON round trip', () {
        final back = FormDescription.fromJson(form.toJson());
        expect(back.toJson(), form.toJson());
      });

      test('every field writable, lists only built-in', () {
        for (final e in form.elements) {
          expect(e.isWritable, isTrue, reason: e.key);
          final source = e.listSource(form.code!);
          if (source != null) {
            expect(source, isA<ProviderList>(), reason: e.key);
            expect((source as ProviderList).isBuiltIn, isTrue, reason: e.key);
          }
        }
      });
    });
  }

  test('the sort field: code, field with completions, direction without "(none)"', () {
    final f = ConfigForms.sortField;
    expect([for (final e in f.elements) e.key], ['code', 'field', 'direction']);
    expect([for (final e in f.elements) e.label], ['Code', 'Field (dot-path)', 'Direction']);
    expect(f.elements[1].widget, ConfigForms.textWithCompletions);
    expect(f.elements[2].listSource(f.code!), const ProviderList('cy:enumValues:SortDirection', 'code'));
    expect(f.elements[2].noneOption, isFalse);
    expect(f.elements[2].toJson()['noneOption'], isFalse);
    expect(f.elements[0].toJson().containsKey('noneOption'), isFalse, reason: 'written only when false');
  });

  test('other node types keep the hand-built panel', () {
    for (final t in ['DataForm', 'DataFormElement', 'ViewNode', 'FilterNode', 'Expression']) {
      expect(ConfigForms.forNodeType(t), isNull, reason: t);
    }
  });
}
