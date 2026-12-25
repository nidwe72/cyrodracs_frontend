// The list model (widgetLibrary.md WG4.1): many items with search, page
// and total, for example the candidates of a select or the rows of a grid.

import 'notifier.dart';

class ListModel<T> with CoreNotifier {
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

  int get length => _items.length;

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

  void add(T item) {
    _items.add(item);
    _total++;
    notifyListeners();
  }

  void removeAt(int index) {
    _items.removeAt(index);
    _total--;
    notifyListeners();
  }
}
