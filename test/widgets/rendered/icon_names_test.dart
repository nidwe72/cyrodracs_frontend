// The icon list of renderables.md RN14.8 (phase R2B): the Dart table
// `rendererIcons` names exactly the icons of the framework's Java list
// `IconNames.NAMES`, in the same order (check, don't sync). In the workspace
// the test reads the Java source next to this repo.
import 'dart:io';

import 'package:cyrodracs_frontend/widgets/rendered/icon_names.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _javaList = '../cyrodracs/framework/src/main/java/sciens/cyrodracs/renderer/IconNames.java';

void main() {
  test('the table has the 59 names of step 2, each a Material icon', () {
    expect(rendererIcons.length, 59);
    expect(rendererIcons['business'], Icons.business);
    expect(rendererIcons['broken_image'], Icons.broken_image);
  });

  test('the Dart table equals the Java list (Dart = Java)', () {
    final file = File(_javaList);
    if (!file.existsSync()) {
      markTestSkipped('framework repo not next to this one ($_javaList)');
      return;
    }
    final source = file.readAsStringSync();
    final start = source.indexOf('NAMES = List.of(');
    expect(start, greaterThan(0), reason: 'IconNames.NAMES in $_javaList');
    final body = source.substring(start, source.indexOf(');', start));
    final javaNames = [for (final m in RegExp(r'"([a-z_]+)"').allMatches(body)) m.group(1)!];
    expect(rendererIcons.keys.toList(), javaNames, reason: 'add a name to both lists (RN14.8)');
  });
}
