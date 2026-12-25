// The template subset (widgetLibrary.md WG4.6): every case of the table
// shared with the server's LabelRenderer test (Java,
// LabelRendererTableTest). The framework keeps an identical copy in its
// test resources; in the workspace this test checks the two are the same.
import 'dart:convert';
import 'dart:io';

import 'package:cyrodracs_frontend/core/template.dart';
import 'package:flutter_test/flutter_test.dart';

const _table = 'test/core/template_cases.json';
const _javaCopy = '../cyrodracs/framework/src/test/resources/widgets/template_cases.json';

void main() {
  final cases = (jsonDecode(File(_table).readAsStringSync())['cases'] as List)
      .cast<Map<String, dynamic>>();

  test('the table has cases', () => expect(cases.length, greaterThan(20)));

  for (final c in cases) {
    test('case: ${c['name']}', () {
      expect(renderTemplate(c['template'] as String, (c['data'] as Map).cast<String, Object?>()),
          c['expected']);
    });
  }

  test('the framework\'s copy of the table is identical', () {
    final copy = File(_javaCopy);
    if (!copy.existsSync()) {
      markTestSkipped('framework repo not next to this one ($_javaCopy)');
      return;
    }
    expect(copy.readAsStringSync(), File(_table).readAsStringSync(),
        reason: 'copy $_table to $_javaCopy (one table, WG4.6)');
  });

  group('outside the table (the server behaves differently)', () {
    test('a name the record does not have renders empty (the server throws)', () {
      expect(renderTemplate('[{{nope}}]', {}), '[]');
    });

    test('standalone section lines keep their line break (the server strips them)', () {
      expect(renderTemplate('a\n{{#x}}\nb\n{{/x}}\nc', {'x': true}), 'a\n\nb\n\nc');
    });

    test('an unclosed or mismatched section is an error', () {
      expect(() => renderTemplate('{{#a}}x', {}), throwsFormatException);
      expect(() => renderTemplate('{{#a}}x{{/b}}', {}), throwsFormatException);
      expect(() => renderTemplate('{{a', {}), throwsFormatException);
    });
  });
}
