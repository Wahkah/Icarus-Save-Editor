import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../data/data.dart';
import 'json_file.dart';

/// One world save (`Prospects/<world>.json`).
///
/// The world's gear lives in a zlib-compressed UE4 property blob inside this
/// file. Two kinds of edit are possible:
///
///  * **durability** — an int32 patched in place, so nothing moves,
///  * **stats, mods and buffs** — arrays rebuilt, which changes the blob's
///    length, so it is re-spliced and every enclosing length repaired.
///
/// Writing is refused unless the whole blob parsed and the repacked bytes match
/// what was edited, so a partial understanding can never reach disk.
class WorldSave {
  final File file;
  final ProspectFile _prospect;

  /// Steam ID of the account these saves belong to, used to tell this player's
  /// gear from a co-op partner's.
  final String? localSteamId;

  /// Uncompressed blob. Replaced outright when an edit changes its length.
  Uint8List _buffer;

  ProspectActors _actors;

  /// Durability values changed since the last parse, keyed by buffer offset.
  /// The bytes are patched immediately; this only tracks what to show.
  final Map<int, int> _pendingDurability = {};

  bool _dirty = false;

  WorldSave._(this.file, this.localSteamId, this._prospect, this._buffer,
      this._actors);

  static Future<WorldSave> load(File file, {String? localSteamId}) async {
    final prospect = await ProspectFile.read(file);
    final buffer = Uint8List.fromList(prospect.inflate());

    return WorldSave._(
        file, localSteamId, prospect, buffer, ProspectActors.parse(buffer));
  }

  /// World name, taken from the file so any name the player chooses works.
  String get name => p.basenameWithoutExtension(file.path);

  bool get hasChanges => _dirty;

  /// True when the whole save was understood. Editing is blocked otherwise,
  /// because a gap in coverage means an edit could land in the wrong place.
  bool get isComplete => _actors.failedRecorders.isEmpty;

  List<String> get parseFailures => _actors.failedRecorders;

  int get itemCount => _actors.items.length;

  List<ProspectItem> get durableItems => _actors.durableItems.toList();

  String describeLocation(ProspectItem item) =>
      item.describeLocation(localSteamId);

  // --- durability -----------------------------------------------------------

  int? durabilityOf(ProspectItem item) {
    final offset = item.durabilityOffset;
    if (offset == null) return item.durability;

    return _pendingDurability[offset] ?? item.durability;
  }

  bool isWorn(ProspectItem item) {
    final max = item.maxDurability;
    final current = durabilityOf(item);

    return max != null && current != null && current < max;
  }

  List<ProspectItem> get wornItems => durableItems.where(isWorn).toList();

  /// Sets durability. The value replaces an int32 of the same width, so nothing
  /// else in the save moves.
  void setDurability(ProspectItem item, int value) {
    final offset = item.durabilityOffset;
    if (offset == null) return;

    ByteData.sublistView(_buffer).setInt32(offset, value, Endian.little);
    _pendingDurability[offset] = value;
    _dirty = true;
  }

  void repair(ProspectItem item) {
    final max = item.maxDurability;
    if (max != null) setDurability(item, max);
  }

  /// Restores every worn item with a known maximum. Returns how many changed.
  int repairAll() {
    var changed = 0;
    for (final item in wornItems) {
      if (item.maxDurability == null) continue;
      repair(item);
      changed++;
    }

    return changed;
  }

  // --- items ----------------------------------------------------------------

  List<ModdableItem> items() => ProspectDocument.parse(_buffer).moddableItems();

  void setMods(ModdableItem item, List<String> mods) =>
      _edit('mods', (doc, target) => doc.setMods(target, mods));

  void setStats(ModdableItem item, List<ItemStat> stats) =>
      _edit('stats', (doc, target) => doc.setAdditionalStats(target, stats),
          item: item);

  // --- buffs ----------------------------------------------------------------

  Map<String, List<PlayerModifier>> playerBuffs() =>
      ProspectDocument.parse(_buffer).playerModifiers();

  void setPlayerBuffs(String steamId, List<PlayerModifier> buffs) {
    _apply('buffs', (doc) => doc.setPlayerModifiers(steamId, buffs));
  }

  String describePlayer(String steamId) => steamId == localSteamId
      ? 'You'
      : 'Player …${steamId.length > 4 ? steamId.substring(steamId.length - 4) : steamId}';

  // --- edit plumbing --------------------------------------------------------

  void _edit(
    String what,
    ProspectDocument Function(ProspectDocument doc, ModdableItem target) apply, {
    ModdableItem? item,
  }) {
    final target = item;
    if (target == null) throw StateError('no item given for $what');

    _apply(what, (doc) {
      final match = doc.moddableItems().firstWhere(
            (candidate) =>
                candidate.recorderIndex == target.recorderIndex &&
                candidate.ordinal == target.ordinal,
            orElse: () => throw WorldSaveException(
                'Could not find ${target.staticName} again in "$name".'),
          );

      return apply(doc, match);
    });
  }

  /// Runs a structural edit and swaps in the result only if it verifies.
  void _apply(String what, ProspectDocument Function(ProspectDocument) edit) {
    if (!isComplete) {
      throw WorldSaveException(
          'Refusing to edit "$name": part of the save could not be parsed.');
    }

    final edited = edit(ProspectDocument.parse(_buffer));

    final check = edited.check();
    if (!check.isValid) {
      throw WorldSaveException(
          'Refusing to apply $what: the save would be structurally '
          'inconsistent (${check.mismatches} size mismatch(es), '
          '${check.failures.length} parse failure(s)).');
    }

    _buffer = edited.buffer;
    _actors = ProspectActors.parse(_buffer);
    // Offsets moved, so the pending map no longer applies; the edited values are
    // already in the bytes and show up in the fresh parse.
    _pendingDurability.clear();
    _dirty = true;
  }

  // --- persistence ----------------------------------------------------------

  /// Throws away unsaved edits.
  void reset() {
    _buffer = Uint8List.fromList(_prospect.inflate());
    _actors = ProspectActors.parse(_buffer);
    _pendingDurability.clear();
    _dirty = false;
  }

  /// Writes changes back, after taking a backup.
  Future<void> save() async {
    if (!_dirty) return;
    if (!isComplete) {
      throw WorldSaveException(
          'Refusing to write "$name": ${_actors.failedRecorders.length} '
          'part(s) of the save could not be parsed.');
    }

    await JsonFile.backup(file);

    _prospect.repack(_buffer);

    // The container must give back exactly the bytes that were edited.
    final roundTrip = _prospect.inflate();
    if (roundTrip.length != _buffer.length) {
      throw WorldSaveException(
          'Refusing to write "$name": repacked length ${roundTrip.length} '
          'does not match ${_buffer.length}.');
    }
    for (var i = 0; i < _buffer.length; i++) {
      if (roundTrip[i] != _buffer[i]) {
        throw WorldSaveException(
            'Refusing to write "$name": repacked data differs at byte $i.');
      }
    }

    await _prospect.write(file);
    _pendingDurability.clear();
    _dirty = false;
  }
}

class WorldSaveException implements Exception {
  final String message;

  const WorldSaveException(this.message);

  @override
  String toString() => message;
}
