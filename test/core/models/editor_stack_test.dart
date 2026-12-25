import 'package:cyrodracs_frontend/core/models/editor_stack.dart';
import 'package:flutter_test/flutter_test.dart';

/// A child form opened from a table carries the table as parent link
/// (gridElement.md G9); a frame opened from a list has none.
void main() {
  test('a frame from a table keeps its parent link, a frame from a list has none', () {
    final fromTable = EditorFrame(
      dataFormCode: 'mappingForm',
      sourceElementCode: 'mounts',
      parentLink: {'dataFormCode': 'producerForm', 'elementCode': 'mounts', 'entityId': 7},
      contextBindings: {'producer': 7},
    );
    expect(fromTable.parentLink, {'dataFormCode': 'producerForm', 'elementCode': 'mounts', 'entityId': 7});
    expect(fromTable.isNew, isTrue);
    expect(EditorFrame(dataFormCode: 'producerForm', entityId: 7).parentLink, isNull);
  });

  test('pending rows make a frame unsaved and keep their table', () {
    final frame = EditorFrame(dataFormCode: 'producerForm');
    expect(frame.hasUnsavedChanges, isFalse);
    frame.pendingChildren.add(PendingChild(
        dataFormCode: 'mappingForm', sourceElementCode: 'mounts', values: {'mount': 1}));
    expect(frame.hasUnsavedChanges, isTrue);
    expect(frame.pendingChildren.single.toJson()['sourceElementCode'], 'mounts');
  });
}
