import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The colour check (widgetLibrary.md WG9.3): the field widgets take their
/// colours from the theme through one helper (`lib/theme/field_colors.dart`),
/// never directly.
void main() {
  test('no file in lib/widgets/fields/ names a colour directly', () {
    final dir = Directory('lib/widgets/fields');
    final files = dir.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')).toList();
    expect(files, isNotEmpty);
    final offenders = <String>[];
    final pattern = RegExp(r'\bColors\.|\bColor\(|\bColor\.from|BootstrapTheme');
    for (final f in files) {
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final code = lines[i].split('//').first;
        if (pattern.hasMatch(code)) offenders.add('${f.path}:${i + 1}: ${lines[i].trim()}');
      }
    }
    expect(offenders, isEmpty, reason: 'colours only through FieldColors');
  });
}
