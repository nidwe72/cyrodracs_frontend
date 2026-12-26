// Loading a DataForm (widgetLibrary.md WG2: layer 3 → layer 2): the forms
// of a configuration tree as form descriptions (WG12.3, v1). The renderer
// draws only descriptions; the app's data source fetches the tree
// (EntityFormDataSource.loadForms, lib/basic/entity_form_data_source.dart)
// and reads its forms here.
//
// The mapping is the one the app view used before (WB4b1): key and label
// are the element's code, its type resolved by
// [DataFormElement.resolveType] (an unknown type becomes a placeholder),
// the table columns from its `tableColumns` collection, and a table's
// [ElementDescription.rowFormLabel] the label of the form its rows open
// in (else that form's code). Width, line break, min/max and rows are not
// read from the tree (their defaults), as before.

import 'description.dart';
import 'models/app_config_node.dart';
import 'models/data_form_element.dart';

/// The forms of one configuration tree ([root], the answer of the
/// configuration query).
class ConfiguredForms {
  /// Creates the forms of the configuration tree [root].
  ConfiguredForms(this.root);

  /// The root node of the configuration tree.
  final AppConfigNode root;

  /// The version of the configuration the forms come from.
  String? get configVersion => root.configVersion;

  /// The description of form [dataFormCode], or null when the
  /// configuration has no such form.
  FormDescription? form(String dataFormCode) {
    for (final child in root.children) {
      if (child.isCollection && child.label == 'dataForms') {
        for (final formNode in child.children) {
          if (formNode.label == dataFormCode) return _describe(child, formNode);
        }
      }
    }
    return null;
  }

  /// [formNode], one of the [forms] collection's children.
  static FormDescription _describe(AppConfigNode forms, AppConfigNode formNode) {
    final elements = <ElementDescription>[];
    for (final c in formNode.children) {
      if (c.isCollection && c.label == 'elements') {
        for (final elem in c.children) {
          elements.add(_element(forms, elem));
        }
      }
    }
    return FormDescription(formNode.label, entityValue: formNode.entityValue, elements: elements);
  }

  static ElementDescription _element(AppConfigNode forms, AppConfigNode elem) {
    final resolved = DataFormElement.resolveType(elem.typeValue);
    final tableColumns = <GridTableColumn>[];
    for (final elemChild in elem.children) {
      if (elemChild.isCollection && elemChild.label == 'tableColumns') {
        for (final colNode in elemChild.children) {
          tableColumns.add(GridTableColumn(
            key: colNode.dataBinding ?? colNode.label,
            header: colNode.viewNodeLabel ?? colNode.label,
            entityRendererRef: colNode.entityRendererRef,
          ));
        }
      }
    }
    return ElementDescription(
      key: elem.label,
      label: elem.label,
      type: resolved.type,
      unknownType: resolved.unknownType,
      dataBinding: elem.dataBinding,
      dataBindingNodeId: elem.dataBindingNodeId,
      entityProviderRef: elem.entityProviderRef,
      entityRendererRef: elem.entityRendererRef,
      tableColumns: tableColumns,
      reloadOnChangeOf: elem.reloadOnChangeOf,
      mandatory: elem.mandatory,
      editable: elem.editable,
      editabilityExpressionRef: elem.editabilityExpressionRef,
      bindingProblem: elem.bindingProblem,
      options: elem.options,
      parentReference: elem.parentReference,
      dataFormRef: elem.dataFormRef,
      allowAdd: elem.allowAdd,
      tone: elem.toneValue,
      rowFormLabel: elem.dataFormRef == null
          ? null
          : (forms.children.where((f) => f.label == elem.dataFormRef).map((f) => f.formLabel).firstOrNull ??
              elem.dataFormRef),
    );
  }
}
