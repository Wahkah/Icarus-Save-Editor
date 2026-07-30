import 'dart:typed_data';

import '../generated/generated.dart';
import '../tables/item_row.dart';
import 'ue_reader.dart';

/// Index of the durability entry inside an item's `DynamicData` array.
///
/// Verified against a real save: `Metal_Axe` reported 40000 (its `D_Durable`
/// maximum), `Metal_Pickaxe` 38800 of 40000, `Wood_Bow` 5000 of 5000.
const int durabilityStatIndex = 6;

/// Inventory that holds what a player is wearing.
///
/// Verified on a real save: this inventory contains exactly one entry per armour
/// slot plus the suit, cosmetics and backpack — `Cloth_Head@0`, `Cloth_Chest@1`,
/// `Cloth_Arms@2`, `Cloth_Legs@3`, `Cloth_Feet@4`, `EnviroSuit@5`, ...
const int equippedInventoryId = 5;

/// One item found in a prospect save.
class ProspectItem {
  /// `D_ItemsStatic` row name, e.g. `Metal_Axe`.
  final String staticName;

  /// Where the item lives, e.g. `PlayerStateRecorderComponent (BP_Player)`.
  final String container;

  /// Current durability, or null if this item has no durability entry.
  final int? durability;

  /// Absolute offset of the durability int32 in the uncompressed buffer.
  /// Patching this in place keeps the byte length identical, so no
  /// re-serialization of the surrounding structure is required.
  final int? durabilityOffset;

  /// Property names present on each alteration (mod) entry, if any.
  final List<List<String>> alterations;

  /// Steam ID of the player who owns this item, or null for world containers
  /// such as crates and benches.
  final String? ownerId;

  /// Inventory the item sits in. [equippedInventoryId] means it is worn.
  final int? inventoryId;

  const ProspectItem({
    required this.staticName,
    required this.container,
    required this.durability,
    required this.durabilityOffset,
    required this.alterations,
    this.ownerId,
    this.inventoryId,
  });

  bool get isEquipped => inventoryId == equippedInventoryId;

  bool get belongsToPlayer => ownerId != null;

  /// Where the item is, phrased for a player. Pass the Steam ID of the account
  /// whose saves are open so their own gear reads as "You".
  String describeLocation(String? localUserId) {
    final owner = ownerId;
    if (owner == null) return container;

    final who = owner == localUserId
        ? 'You'
        : 'Player …${owner.length > 4 ? owner.substring(owner.length - 4) : owner}';
    final where = isEquipped ? 'equipped' : 'inventory $inventoryId';

    return '$who · $where';
  }

  bool get hasDurability => durabilityOffset != null;

  /// Maximum durability from the extracted game tables, if known.
  int? get maxDurability => itemsStatic[staticName]?.maxDurability;

  /// Name to show a player, falling back to the row name.
  String get label => itemLabel(staticName);

  bool get isWorn {
    final max = maxDurability;
    final current = durability;
    return max != null && current != null && current < max;
  }

  double? get durabilityPercentage {
    final max = maxDurability;
    final current = durability;
    if (max == null || current == null || max == 0) return null;
    return (current / max) * 100;
  }

  @override
  String toString() => '$staticName ($durability/${maxDurability ?? '?'})';
}

/// Result of parsing the uncompressed prospect actor blob.
class ProspectActors {
  /// Every item discovered, in file order.
  final List<ProspectItem> items;

  /// Number of recorder entries in `StateRecorderBlobs`.
  final int recorderCount;

  /// Recorders whose nested payload could not be parsed. These are skipped
  /// rather than fatal, but a non-zero count means coverage is incomplete.
  final List<String> failedRecorders;

  const ProspectActors({
    required this.items,
    required this.recorderCount,
    required this.failedRecorders,
  });

  Iterable<ProspectItem> get durableItems => items.where((i) => i.hasDurability);

  /// Parses the uncompressed actor blob.
  ///
  /// The blob is a single `StateRecorderBlobs` array; each element carries a
  /// `ComponentClassName` plus a `BinaryData` byte array that is itself a
  /// nested property stream containing the inventories.
  static ProspectActors parse(Uint8List buffer) {
    final reader = UeReader(buffer);

    final name = reader.readString();
    if (name != 'StateRecorderBlobs') {
      throw UeParseException(
          'expected StateRecorderBlobs at the root, found "$name"');
    }
    reader.readString(); // ArrayProperty
    reader.readInt64(); // payload size
    reader.readString(); // inner type (StructProperty)
    reader.readByte(); // has-guid flag
    final count = reader.readInt32();
    reader.readString(); // element name
    reader.readString(); // element type
    reader.readInt64(); // element payload size
    reader.readString(); // struct type (StateRecorderBlob)
    reader.readRaw(16); // struct guid
    reader.readByte(); // has-guid flag

    final items = <ProspectItem>[];
    final failed = <String>[];

    for (var i = 0; i < count; i++) {
      final recorder = reader.readProperties();
      final className =
          findProperty(recorder, 'ComponentClassName')?.value as String? ?? '?';
      final objectName =
          findProperty(recorder, 'ObjectFName')?.value as String?;
      final binary = findProperty(recorder, 'BinaryData')?.value;
      if (binary is! UeByteArray) continue;

      final label = _label(className, objectName);
      try {
        final nested = UeReader(binary.data).readProperties();
        _collectItems(nested, binary.offset, label, _ownerOf(nested), null,
            items);
      } on Exception catch (e) {
        failed.add('$label: $e');
      } on RangeError catch (e) {
        failed.add('$label: $e');
      }
    }

    return ProspectActors(
      items: items,
      recorderCount: count,
      failedRecorders: failed,
    );
  }

  static String _label(String className, String? objectName) {
    final short = className.split('.').last;
    return objectName == null || objectName.isEmpty || objectName == 'None'
        ? short
        : '$short ($objectName)';
  }

  /// Recursively finds every property list that looks like an item slot.
  ///
  /// Rather than assuming a fixed path (`SavedInventories` → `Slots`), any
  /// struct carrying `ItemStaticData` is treated as an item. This also covers
  /// container managers, deployables and equipment slots.
  /// Steam ID of the player a recorder belongs to, if it is a player recorder.
  static String? _ownerOf(List<UeProperty> nested) {
    final character = findProperty(nested, 'PlayerCharacterID')?.value;
    if (character is! UeStruct) return null;

    final id = findProperty(character.properties, 'PlayerID')?.value;
    return id is String && id.isNotEmpty ? id : null;
  }

  static void _collectItems(
    List<UeProperty> props,
    int baseOffset,
    String container,
    String? ownerId,
    int? inventoryId,
    List<ProspectItem> out,
  ) {
    final staticData = findProperty(props, 'ItemStaticData');
    if (staticData != null && staticData.value is String) {
      final staticName = staticData.value as String;
      if (staticName.isNotEmpty && staticName != 'None') {
        out.add(_buildItem(
            props, baseOffset, container, staticName, ownerId, inventoryId));
      }
    }

    for (final prop in props) {
      final value = prop.value;
      if (value is UeStruct) {
        _collectItems(value.properties, baseOffset, container, ownerId,
            inventoryId, out);
      } else if (value is UeStructArray) {
        for (final element in value.elements) {
          // An inventory element names itself, so items below it inherit that
          // id and can be reported as equipped or carried.
          final declared = findProperty(element.properties, 'InventoryID')?.value;
          _collectItems(element.properties, baseOffset, container, ownerId,
              declared is int ? declared : inventoryId, out);
        }
      }
    }
  }

  static ProspectItem _buildItem(
    List<UeProperty> props,
    int baseOffset,
    String container,
    String staticName,
    String? ownerId,
    int? inventoryId,
  ) {
    int? durability;
    int? durabilityOffset;

    final dynamicData = findProperty(props, 'DynamicData')?.value;
    if (dynamicData is UeStructArray) {
      for (final entry in dynamicData.elements) {
        final index = findProperty(entry.properties, 'Index')?.value;
        final valueProp = findProperty(entry.properties, 'Value');
        if (index == durabilityStatIndex && valueProp != null) {
          durability = valueProp.value as int?;
          durabilityOffset = baseOffset + valueProp.valueOffset;
          break;
        }
      }
    }

    final alterations = <List<String>>[];
    final alterationData = findProperty(props, 'Alterations')?.value;
    if (alterationData is UeStructArray) {
      for (final entry in alterationData.elements) {
        alterations
            .add(entry.properties.map((p) => '${p.name}=${p.value}').toList());
      }
    }

    return ProspectItem(
      staticName: staticName,
      container: container,
      durability: durability,
      durabilityOffset: durabilityOffset,
      alterations: alterations,
      ownerId: ownerId,
      inventoryId: inventoryId,
    );
  }
}

/// A durability change to apply to the uncompressed buffer.
class DurabilityPatch {
  final ProspectItem item;
  final int from;
  final int to;

  const DurabilityPatch(this.item, this.from, this.to);
}

/// Plans and applies in-place durability edits.
class DurabilityEditor {
  final Uint8List buffer;
  final ProspectActors actors;

  DurabilityEditor(this.buffer, this.actors);

  factory DurabilityEditor.parse(Uint8List buffer) =>
      DurabilityEditor(buffer, ProspectActors.parse(buffer));

  /// Items whose durability is below their known maximum.
  List<DurabilityPatch> planRepair() {
    final patches = <DurabilityPatch>[];
    for (final item in actors.durableItems) {
      final max = item.maxDurability;
      final current = item.durability;
      if (max != null && current != null && current < max) {
        patches.add(DurabilityPatch(item, current, max));
      }
    }
    return patches;
  }

  /// Raises every durable item to [value].
  ///
  /// Whether the game treats a very large value as effectively indestructible
  /// is unverified — it may clamp or display oddly. Test in-game before
  /// relying on it.
  List<DurabilityPatch> planSetAll(int value) {
    final patches = <DurabilityPatch>[];
    for (final item in actors.durableItems) {
      final current = item.durability;
      if (current != null && current != value) {
        patches.add(DurabilityPatch(item, current, value));
      }
    }
    return patches;
  }

  /// Writes [patches] into [buffer]. Each write is an int32 replacing an
  /// int32, so the buffer length never changes.
  void apply(List<DurabilityPatch> patches) {
    final data = ByteData.sublistView(buffer);
    for (final patch in patches) {
      final offset = patch.item.durabilityOffset;
      if (offset == null) continue;
      final actual = data.getInt32(offset, Endian.little);
      if (actual != patch.from) {
        throw StateError(
            'refusing to patch ${patch.item.staticName}: expected ${patch.from} '
            'at offset $offset but found $actual');
      }
      data.setInt32(offset, patch.to, Endian.little);
    }
  }
}
