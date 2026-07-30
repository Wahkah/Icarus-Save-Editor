import 'package:flutter/foundation.dart';

import 'account.dart';
import 'json_file.dart';
import 'loadout.dart';
import 'meta_inventory.dart';
import 'save_paths.dart';
import 'world_save.dart';

/// Everything the editor has open, and the single place changes are written from.
///
/// A [ChangeNotifier] rather than a state-management framework: this is one
/// screen's worth of state, and the whole app can just listen.
class GameSave extends ChangeNotifier {
  final SavePaths paths;
  final Characters characters;
  final Profile profile;
  final MetaInventory metaInventory;

  /// Absent until the player first claims a world.
  final Loadout? loadout;

  final List<WorldSave> worlds;

  /// Worlds that could not be read at all, keyed by file name. The rest of the
  /// editor stays usable when one is unreadable.
  final Map<String, String> worldErrors;

  GameSave._({
    required this.paths,
    required this.characters,
    required this.profile,
    required this.metaInventory,
    required this.loadout,
    required this.worlds,
    required this.worldErrors,
  });

  static Future<GameSave> load() async {
    final paths = await SavePaths.locate();

    final charactersFile = await JsonFile.read(paths.characters);
    if (charactersFile == null) {
      throw SaveNotFoundException(
          'No Characters.json in ${paths.account.path}.');
    }
    final profileFile = await JsonFile.read(paths.profile);
    if (profileFile == null) {
      throw SaveNotFoundException('No Profile.json in ${paths.account.path}.');
    }

    // Station storage is absent until the player stores something.
    final inventoryFile = await JsonFile.read(paths.metaInventory) ??
        JsonFile(paths.metaInventory, {
          'InventoryID': 'MetaInventoryID_Main',
          'Items': <dynamic>[],
        });
    final loadoutFile = await JsonFile.read(paths.loadouts);

    final worlds = <WorldSave>[];
    final errors = <String, String>{};
    for (final file in await paths.prospectFiles()) {
      try {
        worlds.add(await WorldSave.load(file, localSteamId: paths.steamId));
      } on Exception catch (error) {
        errors[file.uri.pathSegments.last] = error.toString();
      }
    }

    return GameSave._(
      paths: paths,
      characters: Characters.from(charactersFile),
      profile: Profile(profileFile),
      metaInventory: MetaInventory.from(inventoryFile),
      loadout: loadoutFile == null ? null : Loadout.from(loadoutFile),
      worlds: worlds,
      worldErrors: errors,
    );
  }

  /// Tells listeners something changed, so screens redraw.
  void touch() => notifyListeners();

  /// Writes everything. Each file is backed up before being overwritten.
  Future<void> saveAll() async {
    await characters.save();
    await profile.save();
    await metaInventory.save();
    await loadout?.save();
    for (final world in worlds) {
      await world.save();
    }
    notifyListeners();
  }

  /// Worlds with unsaved edits.
  List<WorldSave> get changedWorlds =>
      worlds.where((world) => world.hasChanges).toList();
}
