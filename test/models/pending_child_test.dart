import 'package:cyrodracs_frontend/models/editor_stack.dart';
import 'package:flutter_test/flutter_test.dart';

/// Bug-fix plan B6: unsaved rows of an unsaved row are sent with the save.
void main() {
  test('nested pending children are serialized', () {
    final grandChild = PendingChild(
      dataFormCode: 'lensForm', contextBindingTarget: 'mount', values: {'name': 'L1'});
    final child = PendingChild(
      dataFormCode: 'mountForm', contextBindingTarget: 'producer', values: {'name': 'M1'},
      children: [grandChild]);

    final json = child.toJson();
    expect(json['pendingChildren'], [
      {
        'dataFormCode': 'lensForm',
        'contextBindingTarget': 'mount',
        'values': {'name': 'L1'},
        'pendingChildren': [],
      },
    ]);
  });
}
