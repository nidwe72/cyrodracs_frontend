import 'package:cyrodracs_frontend/core/models/editor_stack.dart';
import 'package:flutter_test/flutter_test.dart';

/// Bug-fix plan B6: unsaved rows of an unsaved row are sent with the save.
/// Each row names the table it was added in; the server sets the parent
/// from that table's parentReference (gridElement.md G9).
void main() {
  test('nested pending children are serialized with their table', () {
    final grandChild = PendingChild(
      dataFormCode: 'lensForm', sourceElementCode: 'lenses', values: {'name': 'L1'});
    final child = PendingChild(
      dataFormCode: 'mountForm', sourceElementCode: 'mounts', values: {'name': 'M1'},
      children: [grandChild]);

    final json = child.toJson();
    expect(json['sourceElementCode'], 'mounts');
    expect(json.containsKey('contextBindingTarget'), isFalse);
    expect(json['pendingChildren'], [
      {
        'dataFormCode': 'lensForm',
        'sourceElementCode': 'lenses',
        'values': {'name': 'L1'},
        'pendingChildren': [],
      },
    ]);
  });
}
