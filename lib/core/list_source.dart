// Where a list model's items come from (widgetLibrary.md WG5.2, WG5.3):
// two list sources in the core.
//
// - ElementCandidates(form, element): the choices of a configured field.
//   The server takes the field's provider and renderer from the
//   configuration and adds its convenience filter (with the form's values);
//   app fields use only this one (today's calls: the evaluation's options,
//   EntitySelectCandidates).
// - ProviderList(name, renderer): a list asked by its name, for coded
//   forms: the generic list query (GraphQL `providerList`) with a search
//   and a page. Built-in lists carry the reserved prefix `cy:`
//   (`cy:elementTypes`, `cy:enumValues:<Enum>`, later `cy:texts`).
//
// A test checks that no configured element uses ProviderList
// (test/core/list_source_test.dart).

import 'form_data_source.dart';

/// Where a list model's items come from (WG5.2, WG5.3).
sealed class ListSource {
  const ListSource();
}

/// The choices of element [element] of configured form [form].
class ElementCandidates extends ListSource {
  /// The code of the configured form.
  final String form;
  /// The key of the element in that form.
  final String element;
  /// Creates the choices of [element] in [form].
  const ElementCandidates(this.form, this.element);

  @override
  bool operator ==(Object other) =>
      other is ElementCandidates && other.form == form && other.element == element;

  @override
  int get hashCode => Object.hash(form, element);

  @override
  String toString() => 'ElementCandidates($form, $element)';
}

/// A list asked by name: provider [name] drawn by renderer code
/// [renderer] (a code, never template text; the server checks that it
/// fits the provider).
class ProviderList extends ListSource {
  /// The prefix of the framework's built-in lists; an application's
  /// provider and renderer codes may not use it.
  static const reservedPrefix = 'cy:';

  /// The provider's name.
  final String name;
  /// The renderer code that draws the provider's items.
  final String renderer;
  /// Creates a list of provider [name] drawn by [renderer].
  const ProviderList(this.name, this.renderer);

  /// One of the framework's built-in lists (fixed lists, no records).
  bool get isBuiltIn => name.startsWith(reservedPrefix);

  @override
  bool operator ==(Object other) =>
      other is ProviderList && other.name == name && other.renderer == renderer;

  @override
  int get hashCode => Object.hash(name, renderer);

  @override
  String toString() => 'ProviderList($name, $renderer)';
}

/// The generic list query (WG5.2), implemented in the binding (GraphQL
/// `providerList`) or by a fake. A page's items are maps: `id` (a record)
/// or `code` (a built-in entry), and `label`; later lists may add fields.
abstract interface class ListQuery {
  /// The server's default page size and its cap.
  static const defaultPageSize = 25;
  /// The largest page size the server accepts.
  static const maxPageSize = 50;

  /// Page [page] (from 0) of [source], narrowed by [search] (one text the
  /// provider matches; blank: all), at most [pageSize] items (the server
  /// caps it at [maxPageSize]). [ListPage.total] counts all matches;
  /// [ListPage.formFiltered] says the provider's filter needs a form and
  /// was left out.
  Future<ListPage> list(ProviderList source, {String search = '', int page = 0, int? pageSize});
}
