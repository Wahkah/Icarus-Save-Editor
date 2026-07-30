import 'json_file.dart';
import 'save_item.dart';

/// Station storage (`MetaInventory.json`).
///
/// Account level, not per world: it sits beside `Characters.json` rather than
/// inside `Prospects/`, so gear here outlives any single world. It is also plain
/// JSON, which makes it much safer to edit than a prospect save.
///
/// Verified in game: stats written here survive the whole journey —
/// `MetaInventory.json` → drop loadout → in-world item — so buffing gear here
/// buffs it in **every** world.
class MetaInventory {
  final JsonFile _file;
  final List<SaveItem> items;

  MetaInventory(this._file, this.items);

  static MetaInventory from(JsonFile file) {
    final raw = file.document['Items'];

    return MetaInventory(file, [
      if (raw is List)
        for (final item in raw)
          if (item is Map) SaveItem(item)
    ]);
  }

  bool get isEmpty => items.isEmpty;

  List get _raw {
    final raw = _file.document['Items'];
    if (raw is List) return raw;

    final created = <dynamic>[];
    _file.document['Items'] = created;

    return created;
  }

  /// Adds a new item of the given `D_ItemsStatic` row.
  SaveItem add(String rowName, {int stack = 1}) {
    final item = SaveItem.create(rowName, stack: stack);
    _raw.add(item.item);
    items.add(item);

    return item;
  }

  /// Copies an item, stats and durability included, with a fresh GUID.
  SaveItem duplicate(SaveItem item) {
    final copy = item.duplicate();
    _raw.add(copy.item);
    items.add(copy);

    return copy;
  }

  void remove(SaveItem item) {
    _raw.remove(item.item);
    items.remove(item);
  }

  Future<void> save() => _file.save();
}
