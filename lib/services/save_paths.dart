import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Locates Icarus' save files.
///
/// Layout on Windows:
/// ```
/// %LOCALAPPDATA%\Icarus\Saved\PlayerData\<steamId>\
///   Characters.json          persists  (XP, talents)
///   Profile.json             persists  (credits, exotics)
///   MetaInventory.json       persists  (station storage — MXC gear)
///   Loadout\Loadouts.json    persists  (what drops with you)
///   Prospects\<world>.json   per world (the compressed actor blob)
/// ```
///
/// Resolved from the `LOCALAPPDATA` environment variable, with `path_provider`
/// as a fallback. Reading the variable needs no plugin, so this also works from a
/// plain test or command line script.
class SavePaths {
  /// The account folder, named after the player's Steam ID.
  final Directory account;

  const SavePaths(this.account);

  String get steamId => p.basename(account.path);

  File get characters => File(p.join(account.path, 'Characters.json'));

  File get profile => File(p.join(account.path, 'Profile.json'));

  File get metaInventory => File(p.join(account.path, 'MetaInventory.json'));

  File get loadouts =>
      File(p.join(account.path, 'Loadout', 'Loadouts.json'));

  Directory get prospects => Directory(p.join(account.path, 'Prospects'));

  /// Prospect saves, newest first.
  ///
  /// The extension test is exact so the game's own `.backup`, `.backup_1` and
  /// `.old` files are skipped, along with the backups this editor writes.
  Future<List<File>> prospectFiles() async {
    if (!await prospects.exists()) return [];

    final files = await prospects
        .list()
        .where((entry) => entry is File && p.extension(entry.path) == '.json')
        .cast<File>()
        .toList();
    files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));

    return files;
  }

  /// Finds the account folder, or throws [SaveNotFoundException].
  ///
  /// Icarus keeps one folder per Steam account; when there are several the one
  /// modified most recently is taken, since that is the account being played.
  static Future<SavePaths> locate() async {
    final saved = await _savedDirectory();
    final playerData = Directory(p.join(saved.path, 'PlayerData'));
    if (!await playerData.exists()) {
      throw SaveNotFoundException(
          'No PlayerData folder under ${saved.path}. Has Icarus been run?');
    }

    final accounts = await playerData
        .list()
        .where((entry) => entry is Directory)
        .cast<Directory>()
        .toList();
    if (accounts.isEmpty) {
      throw SaveNotFoundException('No account folders in ${playerData.path}.');
    }
    accounts
        .sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));

    return SavePaths(accounts.first);
  }

  static Future<Directory> _savedDirectory() async {
    final local = Platform.environment['LOCALAPPDATA'];
    if (local != null && local.isNotEmpty) {
      final candidate = Directory(p.join(local, 'Icarus', 'Saved'));
      if (await candidate.exists()) return candidate;
    }

    // Fallback for when the variable is missing: derive Local from the app
    // support folder, which sits under Roaming.
    final support = await getApplicationSupportDirectory();
    final derived = Directory(p.normalize(
        p.join(support.path, '..', '..', '..', 'Local', 'Icarus', 'Saved')));
    if (await derived.exists()) return derived;

    throw const SaveNotFoundException(
        'Could not find the Icarus save folder under LOCALAPPDATA.');
  }
}

class SaveNotFoundException implements Exception {
  final String message;

  const SaveNotFoundException(this.message);

  @override
  String toString() => message;
}
