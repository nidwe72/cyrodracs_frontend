// Boundary between framework and application in the web app (separation
// phase S3b, review 6b F14): the app code in lib/ is framework code and
// must not name the application. The backend's FrameworkBoundaryTest does
// the same for the Java code. Test fixtures under test/ may still use the
// photracs configuration until the playground topic.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('lib/ names neither the app package, photracs nor CAMERA_ entity types',
      () {
    final lib = Directory('lib');
    expect(lib.existsSync(), isTrue, reason: 'run from the repo root');
    final files = lib
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();
    expect(files, isNotEmpty);

    final forbidden = <RegExp, String>{
      RegExp(r'sciens\.cyrodracs\.camera'): 'the app model package',
      RegExp('photracs', caseSensitive: false): 'the app name',
      RegExp('''['"]CAMERA_'''): 'a string literal starting CAMERA_',
    };
    final hits = <String>[];
    for (final file in files) {
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i].trimLeft();
        if (line.startsWith('//') ||
            line.startsWith('/*') ||
            line.startsWith('*')) {
          continue;
        }
        forbidden.forEach((pattern, what) {
          if (pattern.hasMatch(line)) {
            hits.add('${file.path}:${i + 1}: $what: ${line.trim()}');
          }
        });
      }
    }
    expect(hits, isEmpty,
        reason: 'Framework code in lib/ must not name the application '
            '(take names from the backend, e.g. entityTypeNames, appInfo):\n'
            '${hits.join('\n')}');
  });

  test('lib/ has no main(): the library is started by an application',
      () {
    // repo split E5a: main.dart, web/ and start-frontend.sh live in the
    // application (photracs_frontend), which calls runCyrodracsApp.
    final mains = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) => RegExp(r'^\s*(Future<void>|void)\s+main\s*\(', multiLine: true)
            .hasMatch(f.readAsStringSync()))
        .map((f) => f.path)
        .toList();
    expect(mains, isEmpty, reason: 'a main() in the library: ${mains.join(', ')}');
  });
}
