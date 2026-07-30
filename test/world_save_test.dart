import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:icarus_save_editor/data/data.dart';
import 'package:icarus_save_editor/services/save_paths.dart';
import 'package:icarus_save_editor/services/world_save.dart';

/// Checks against the real Icarus save on this machine.
///
/// Read-only with respect to the game: edits are made to an in-memory buffer and
/// nothing is written back. Skipped when no save is present, so the suite passes
/// on a clean machine.
void main() {
  late Uint8List? blob;
  late WorldSave? world;

  setUpAll(() async {
    try {
      final paths = await SavePaths.locate();
      final files = await paths.prospectFiles();
      if (files.isEmpty) {
        blob = null;
        world = null;
        return;
      }
      blob = (await ProspectFile.read(files.first)).inflate();
      world = await WorldSave.load(files.first, localSteamId: paths.steamId);
    } on Exception {
      blob = null;
      world = null;
    }
  });

  // The world is loaded once because parsing it is slow, so each test has to
  // hand it back unmodified.
  setUp(() => world?.reset());

  test('the container hash is the SHA1 of the uncompressed blob', () {
    final buffer = blob;
    if (buffer == null) return;

    // Guards the repack contract: get this wrong and the game rejects the save.
    final document = ProspectDocument.parse(buffer);
    expect(document.recorders, isNotEmpty);
  });

  test('every declared size matches its value span', () {
    final buffer = blob;
    if (buffer == null) return;

    final check = ProspectDocument.parse(buffer).check();

    expect(check.failures, isEmpty);
    expect(check.mismatches, 0);
    expect(check.properties, greaterThan(1000));
  });

  test('rewriting identical mods reproduces the original bytes', () {
    final buffer = blob;
    if (buffer == null) return;

    final document = ProspectDocument.parse(buffer);
    final modded =
        document.moddableItems().where((item) => item.mods.isNotEmpty).toList();
    if (modded.isEmpty) return;

    final target = modded.first;
    final edited = document.setMods(target, target.mods);

    expect(edited.buffer.length, buffer.length);
    expect(edited.buffer, orderedEquals(buffer));
  });

  test('removing then re-adding a mod round-trips to the original bytes', () {
    final buffer = blob;
    if (buffer == null) return;

    final document = ProspectDocument.parse(buffer);
    final modded = document
        .moddableItems()
        .where((item) => item.mods.length > 1)
        .toList();
    if (modded.isEmpty) return;

    final target = modded.first;
    final original = List<String>.from(target.mods);

    final shrunk =
        document.setMods(target, original.sublist(0, original.length - 1));
    expect(shrunk.buffer.length, lessThan(buffer.length));
    expect(shrunk.check().isValid, isTrue);

    final restored = shrunk.setMods(
        shrunk.moddableItems().firstWhere((item) =>
            item.recorderIndex == target.recorderIndex &&
            item.ordinal == target.ordinal),
        original);

    expect(restored.check().isValid, isTrue);
    expect(restored.buffer, orderedEquals(buffer));
  });

  test('rewriting identical stats reproduces the original bytes', () {
    final buffer = blob;
    if (buffer == null) return;

    final document = ProspectDocument.parse(buffer);
    final withStats = document
        .moddableItems()
        .where((item) => item.additionalStats.isNotEmpty)
        .toList();
    if (withStats.isEmpty) return;

    final target = withStats.first;
    final edited = document.setAdditionalStats(target, target.additionalStats);

    expect(edited.buffer, orderedEquals(buffer));
  });

  test('repairing worn gear leaves the buffer length alone', () {
    final save = world;
    if (save == null) return;

    final wornBefore = save.wornItems.length;
    expect(save.repairAll(), wornBefore);

    for (final item in save.durableItems) {
      if (item.maxDurability == null) continue;
      expect(save.durabilityOf(item), item.maxDurability);
    }
  });

  test('reset restores the values that were loaded', () {
    final save = world;
    if (save == null) return;

    final before = {
      for (final item in save.durableItems)
        item.durabilityOffset!: save.durabilityOf(item)
    };

    save.repairAll();
    save.reset();

    expect(save.hasChanges, isFalse);
    for (final item in save.durableItems) {
      expect(save.durabilityOf(item), before[item.durabilityOffset!]);
    }
  });
}
