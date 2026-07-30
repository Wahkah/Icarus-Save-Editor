import 'json_file.dart';
import 'save_item.dart';

/// The drop loadout (`Loadout/Loadouts.json`).
///
/// Each entry pairs a world with the station gear queued to travel there — what
/// the game calls "Items on Drops".
///
/// The queue holds a **copy** of each item, taken when it is queued. So edit gear
/// in station storage *before* queueing it; changes made afterwards will not
/// reach a copy that is already sitting here.
class Loadout {
  final JsonFile _file;
  final List<LoadoutEntry> entries;

  Loadout(this._file, this.entries);

  static Loadout from(JsonFile file) {
    final raw = file.document['Loadouts'];

    return Loadout(file, [
      if (raw is List)
        for (final entry in raw)
          if (entry is Map) LoadoutEntry(entry)
    ]);
  }

  int get queuedCount =>
      entries.fold(0, (total, entry) => total + entry.items.length);

  bool get hasQueued => queuedCount > 0;

  Future<void> save() => _file.save();
}

/// One loadout, tied to a single world.
class LoadoutEntry {
  final Map entry;
  late List<SaveItem> items;

  LoadoutEntry(this.entry) {
    _rebuild();
  }

  void _rebuild() {
    final raw = entry['MetaItems'];
    items = [
      if (raw is List)
        for (final item in raw)
          if (item is Map) SaveItem(item)
    ];
  }

  Map? get _prospect {
    final prospect = entry['AssociatedProspect'];

    return prospect is Map ? prospect : null;
  }

  /// World this loadout drops into.
  String get worldName {
    final id = _prospect?['ProspectID'];

    return id is String && id.isNotEmpty ? id : 'unknown world';
  }

  /// Map the world runs on, e.g. `Outpost006_Olympus`.
  String get mapName => _prospect?['ProspectDTKey']?.toString() ?? '';

  /// Unqueues a single item. It stays in station storage.
  void remove(SaveItem item) {
    final raw = entry['MetaItems'];
    if (raw is List) raw.remove(item.item);
    items.remove(item);
  }

  /// Cancels the whole drop assignment.
  void clear() {
    entry['MetaItems'] = [];
    _rebuild();
  }
}
