// The list model (widgetLibrary.md WG4.1): many items with search, page
// and total, for example the candidates of a select or the rows of a grid.

import 'notifier.dart';

/// A list of items with search, page and total (WG4.1).
class ListModel<T> with CoreNotifier {
  /// Creates a list model with [items], a [search] text, a [page] and a [total] that defaults to the item count.
  ListModel({List<T> items = const [], String search = '', int page = 0, int? total})
      : _items = List.of(items),
        _search = search,
        _page = page,
        _total = total ?? items.length;

  List<T> _items;
  String _search;
  int _page;
  int _total;

  /// The items of the current page.
  List<T> get items => List.unmodifiable(_items);

  /// The search text the items match.
  String get search => _search;
  set search(String v) {
    if (v == _search) return;
    _search = v;
    _page = 0;
    notifyListeners();
  }

  /// The page shown, counted from 0.
  int get page => _page;
  set page(int v) {
    if (v == _page) return;
    _page = v;
    notifyListeners();
  }

  /// How many items match the search over all pages.
  int get total => _total;

  /// How many items the current page holds.
  int get length => _items.length;

  /// The item at [index] of the current page.
  T operator [](int index) => _items[index];

  /// Replaces the items (an answer arrived); [total] defaults to their count.
  void setItems(List<T> items, {int? total}) {
    _items = List.of(items);
    _total = total ?? items.length;
    notifyListeners();
  }

  /// Replaces one item.
  void setItem(int index, T item) {
    _items[index] = item;
    notifyListeners();
  }

  /// Appends [item] and counts it in the total.
  void add(T item) {
    _items.add(item);
    _total++;
    notifyListeners();
  }

  /// Removes the item at [index] and takes it off the total.
  void removeAt(int index) {
    _items.removeAt(index);
    _total--;
    notifyListeners();
  }
}
