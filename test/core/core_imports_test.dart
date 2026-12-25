// The import check of the core (widgetLibrary.md WG3.2): lib/core/ is pure
// Dart. No file below it imports or exports package:flutter, dart:ui,
// package:flutter_test, a GraphQL library (WG3.5) or a library file
// outside lib/core/ (relative or package import). Same style as
// test/boundary_test.dart.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('lib/core/ imports neither Flutter nor library files outside lib/core/', () {
    final core = Directory('lib/core');
    expect(core.existsSync(), isTrue, reason: 'run from the repo root');
    final files = core
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();
    expect(files, isNotEmpty);

    final coreRoot = core.absolute.uri.normalizePath();
    final directive = RegExp(r'''^\s*(import|export|part)\s+['"]([^'"]+)['"]''');
    final hits = <String>[];
    for (final file in files) {
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final m = directive.firstMatch(lines[i]);
        if (m == null) continue;
        final target = m[2]!;
        final problem = _problem(target, file, coreRoot);
        if (problem != null) hits.add('${file.path}:${i + 1}: $problem: $target');
      }
    }
    expect(hits, isEmpty,
        reason: 'The core must stay pure Dart (widgetLibrary.md WG3.2):\n${hits.join('\n')}');
  });

  test('the check itself catches each kind of forbidden import', () {
    final file = File('lib/core/models/x.dart');
    final coreRoot = Directory('lib/core').absolute.uri.normalizePath();
    for (final bad in [
      'package:flutter/material.dart',
      'dart:ui',
      'package:flutter_test/flutter_test.dart',
      'package:graphql_flutter/graphql_flutter.dart',
      'package:cyrodracs_frontend/basic/form_renderer_view.dart',
      '../../widgets/filters/debouncer.dart',
    ]) {
      expect(_problem(bad, file, coreRoot), isNotNull, reason: bad);
    }
    for (final good in [
      'dart:async',
      'form_values.dart',
      '../text.dart',
      'package:cyrodracs_frontend/core/text.dart',
    ]) {
      expect(_problem(good, file, coreRoot), isNull, reason: good);
    }
  });
}

/// Why [target], imported by [file], is not allowed in the core; null
/// when it is.
String? _problem(String target, File file, Uri coreRoot) {
  if (target == 'dart:ui') return 'dart:ui';
  if (target.startsWith('package:flutter/') || target.startsWith('package:flutter_test/')) {
    return 'Flutter';
  }
  if (target.startsWith('package:graphql')) return 'a GraphQL library (WG3.5)';
  if (target.startsWith('package:cyrodracs_frontend/')) {
    return target.startsWith('package:cyrodracs_frontend/core/')
        ? null
        : 'a library file outside lib/core/';
  }
  if (target.startsWith('dart:') || target.startsWith('package:')) return null;
  final resolved = file.absolute.uri.resolve(target).normalizePath();
  return resolved.toString().startsWith(coreRoot.toString())
      ? null
      : 'a library file outside lib/core/';
}
