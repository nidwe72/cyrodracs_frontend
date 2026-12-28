import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The colour check (widgetLibrary.md WG9.3): the widgets moved in T0 take
/// their colours from the design tokens through one helper
/// (`lib/theme/field_colors.dart`), never directly. Scope: every file in
/// `lib/widgets/fields/` and `lib/widgets/display/` (the display widgets,
/// WB6), the files directly in `lib/widgets/` (action
/// button, checking marker, …) and the form grid. The filter inputs and the
/// Trina grid files (`lib/widgets/filters/`, the rest of `lib/widgets/grid/`)
/// were not moved in T0; their direct colours follow later.
const _scopeFolders = ['lib/widgets/fields', 'lib/widgets/display', 'lib/widgets/rendered'];
const _scopeFlatFolders = ['lib/widgets'];
const _scopeFiles = ['lib/widgets/grid/form_grid.dart'];

final _pattern = RegExp(r'\bColors\.|\bColor\(|\bColor\.from|BootstrapTheme');

List<File> _scope() => [
      for (final d in _scopeFolders)
        ...Directory(d).listSync(recursive: true).whereType<File>(),
      for (final d in _scopeFlatFolders)
        ...Directory(d).listSync().whereType<File>(),
      for (final f in _scopeFiles) File(f),
    ].where((f) => f.path.endsWith('.dart')).toList();

List<String> _offenders(String path, List<String> lines) => [
      for (var i = 0; i < lines.length; i++)
        if (_pattern.hasMatch(lines[i].split('//').first)) '$path:${i + 1}: ${lines[i].trim()}',
    ];

void main() {
  test('the moved widgets name no colour directly', () {
    final files = _scope();
    expect(files.length, greaterThan(25), reason: 'run from the repo root');
    for (final f in _scopeFiles) {
      expect(File(f).existsSync(), isTrue, reason: f);
    }
    final offenders = [for (final f in files) ..._offenders(f.path, f.readAsLinesSync())];
    expect(offenders, isEmpty, reason: 'colours only through FieldColors (design tokens)');
  });

  test('the check catches each kind of direct colour', () {
    for (final bad in [
      'color: Colors.red,',
      'color: Colors.grey.shade600,',
      'const Color(0xFFF8F9FA)',
      'Color.fromARGB(255, 0, 0, 0)',
      'BootstrapTheme.of(context).colors.secondary',
    ]) {
      expect(_offenders('x', [bad]), isNotEmpty, reason: bad);
    }
    for (final good in [
      'color: colors.destructive,',
      'Color.lerp(a, b, 0.3)',
      '// Colors.red in a comment',
      'final Color? accent;',
    ]) {
      expect(_offenders('x', [good]), isEmpty, reason: good);
    }
  });
}
