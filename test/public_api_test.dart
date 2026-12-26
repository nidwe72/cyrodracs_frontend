import 'dart:io';

import 'package:cyrodracs_frontend/core.dart' as core;
import 'package:cyrodracs_frontend/cyrodracs_frontend.dart';
import 'package:cyrodracs_frontend/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The public API (widgetLibrary.md WG12.2, phase WB8): the libraries
/// `cyrodracs_frontend.dart`, `widgets.dart` and `core.dart`, the scope of
/// the "public members documented" lint, and Flutter's names.
void main() {
  // The folders whose analysis_options.yaml turns the lint off
  const optedOut = [
    'lib/admin/',
    'lib/app/',
    'lib/app_config_editor/',
    'lib/gallery/',
    'lib/widgets/filters/',
    'lib/widgets/grid/',
  ];

  List<String> exports(String library) => [
        for (final m in RegExp(r"^export '([^']+)'([^;]*);", multiLine: true)
            .allMatches(File('lib/$library').readAsStringSync()))
          'lib/${m[1]}${m[2]!.trim().isEmpty ? '' : ' ${m[2]!.trim()}'}',
      ];

  test('the opt-out folders are the ones with their own analysis_options.yaml', () {
    final found = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File && f.path.endsWith('/analysis_options.yaml')) f.parent.path.replaceAll('\\', '/'),
    ]..sort();
    expect(found, [for (final d in optedOut) d.substring(0, d.length - 1)]);
    for (final d in optedOut) {
      final text = File('${d}analysis_options.yaml').readAsStringSync();
      expect(text, contains('public_member_api_docs: false'), reason: d);
    }
    expect(File('analysis_options.yaml').readAsStringSync(), contains('public_member_api_docs: true'));
  });

  test('every exported file is in the lint scope; the gallery is not exported', () {
    final all = [...exports('cyrodracs_frontend.dart'), ...exports('widgets.dart'), ...exports('core.dart')];
    expect(all, isNotEmpty);
    for (final e in all) {
      expect(e, isNot(startsWith('lib/gallery/')));
      final inOptOut = optedOut.any(e.startsWith);
      // One name from a column-filter file: the searchable select's fetcher
      if (inOptOut) {
        expect(e, 'lib/widgets/filters/entity_ref_filter_input.dart show CandidatePageFetcher');
      }
    }
  });

  test("core.dart is the whole core; Flutter's Text and ValueChanged stay usable next to the libraries", () {
    final coreFiles = [
      for (final f in Directory('lib/core').listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart')) f.path.replaceAll('\\', '/'),
    ]..sort();
    expect(exports('core.dart')..sort(), coreFiles);
    // Compiles only while widgets.dart and cyrodracs_frontend.dart export
    // no Text and no ValueChanged of their own
    const Widget flutterText = Text('x');
    const ValueChanged<int> flutterCallback = _ignore;
    expect(flutterText, isA<StatelessWidget>());
    expect(flutterCallback, isNotNull);
    expect(const core.Text.literal('Name').resolve(), 'Name');
    expect(core.ValueChanged, isNotNull);
    expect(WidgetRegistry.standard.elementKinds, isNotEmpty);
    expect(BadgeWidget, isNotNull);
  });
}

void _ignore(int _) {}
