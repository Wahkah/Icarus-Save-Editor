import 'dart:typed_data';

import '../tables/item_stat.dart';
import 'prospect_actors.dart' show equippedInventoryId;
import 'ue_reader.dart';
import 'ue_splice.dart';
import 'ue_writer.dart';

/// The uncompressed prospect actor blob, with enough structure to make
/// length-changing edits inside the nested recorder streams.
///
/// Layout:
/// ```
/// StateRecorderBlobs : Array<Struct StateRecorderBlob>
///   each element: ComponentClassName (Str) + BinaryData (Array<Byte>)
///                 where BinaryData is itself a property stream
/// ```
/// An edit inside a nested stream changes that stream's length, so the outer
/// `BinaryData` byte count and every enclosing size field must move with it.
class ProspectDocument {
  Uint8List buffer;

  /// Offsets of the root array's own int64 size and its element-header int64
  /// size. Both span every recorder, so both track any edit.
  final int rootSizeOffset;
  final int rootElementSizeOffset;

  final List<RecorderRef> recorders;

  ProspectDocument._(
    this.buffer,
    this.rootSizeOffset,
    this.rootElementSizeOffset,
    this.recorders,
  );

  static ProspectDocument parse(Uint8List buffer) {
    final reader = UeReader(buffer);

    final name = reader.readString();
    if (name != 'StateRecorderBlobs') {
      throw UeParseException(
          'expected StateRecorderBlobs at the root, found "$name"');
    }
    reader.readString(); // ArrayProperty
    final rootSizeOffset = reader.offset;
    reader.readInt64();
    reader.readString(); // inner type
    reader.readByte(); // has-guid flag
    final count = reader.readInt32();
    reader.readString(); // element name
    reader.readString(); // element type
    final rootElementSizeOffset = reader.offset;
    reader.readInt64();
    reader.readString(); // struct type
    reader.readRaw(16); // struct guid
    reader.readByte(); // has-guid flag

    final recorders = <RecorderRef>[];
    for (var i = 0; i < count; i++) {
      final props = reader.readProperties();
      final className =
          findProperty(props, 'ComponentClassName')?.value as String? ?? '?';
      final objectName = findProperty(props, 'ObjectFName')?.value as String?;
      final binaryProp = findProperty(props, 'BinaryData');
      final binary = binaryProp?.value;
      if (binaryProp == null || binary is! UeByteArray) continue;

      recorders.add(RecorderRef(
        index: i,
        className: className,
        objectName: objectName,
        outerProperties: props,
        binaryData: binaryProp,
        nested: binary,
      ));
    }

    return ProspectDocument._(
        buffer, rootSizeOffset, rootElementSizeOffset, recorders);
  }

  /// Replaces [recorder]'s nested stream with [newNested], repairing the outer
  /// byte count and all enclosing size fields. Returns a re-parsed document.
  ProspectDocument replaceNestedStream(
      RecorderRef recorder, Uint8List newNested) {
    final nested = recorder.nested;
    final splicer = StreamSplicer(buffer, recorder.outerProperties);

    final result = splicer.splice(
      nested.offset,
      nested.offset + nested.data.length,
      newNested,
      countOffset: recorder.binaryData.countOffset,
      newCount: newNested.length,
      extraSizeOffsets: [rootSizeOffset, rootElementSizeOffset],
    );

    return ProspectDocument.parse(result.data);
  }

  /// Items that carry an `Alterations` array, in a stable order.
  List<ModdableItem> moddableItems() {
    final out = <ModdableItem>[];
    for (final recorder in recorders) {
      final nestedProps = UeReader(recorder.nested.data).readProperties();
      final ownerId = _ownerOf(nestedProps);
      var ordinal = 0;
      _walkItems(nestedProps, (props, staticName, inventoryId) {
        final alterations = findProperty(props, 'Alterations');
        final array = alterations?.value;
        if (alterations != null && array is UeStructArray) {
          out.add(ModdableItem(
            recorderIndex: recorder.index,
            ordinal: ordinal,
            container: recorder.label,
            staticName: staticName,
            mods: array.elements
                .map((e) => findProperty(e.properties, 'Name')?.value as String?)
                .whereType<String>()
                .toList(),
            modPropertyTypes: array.elements
                .expand((e) => e.properties.map((p) => '${p.name}:${p.type}'))
                .toSet()
                .toList(),
            structType: array.structType,
            additionalStats: _readStats(props),
            ownerId: ownerId,
            inventoryId: inventoryId,
          ));
        }
        ordinal++;
      });
    }
    return out;
  }

  /// Rewrites [item]'s mod list. Handles add, remove and rename uniformly by
  /// rebuilding the whole element region of the `Alterations` array.
  ///
  /// Existing entries in a real save are `Name: StrProperty`, so new entries
  /// must match that exactly or the game reads garbage.
  ProspectDocument setMods(ModdableItem item, List<String> mods) {
    return _replaceArray(item, 'Alterations', mods.length, (writer) {
      for (final mod in mods) {
        writer.writeStringProperty('Name', mod, type: 'StrProperty');
        writer.writeNone();
      }
    });
  }

  /// Rewrites [item]'s `AdditionalStats` array.
  ///
  /// Pass the complete desired list: existing entries such as `ToolType_Enum`
  /// must be included or the item loses the tag that makes it a tool. Use
  /// [ModdableItem.additionalStats] as the starting point.
  ProspectDocument setAdditionalStats(ModdableItem item, List<ItemStat> stats) {
    return _replaceArray(item, 'AdditionalStats', stats.length, (writer) {
      for (final stat in stats) {
        writer.writeIntProperty('Index', stat.index);
        writer.writeStringProperty('Name', stat.name, type: 'StrProperty');
        writer.writeIntProperty('Value', stat.value);
        writer.writeNone();
      }
    });
  }

  /// Replaces every element of the struct array named [arrayName] on [item].
  ProspectDocument _replaceArray(
    ModdableItem item,
    String arrayName,
    int newCount,
    void Function(UeWriter writer) writeElements,
  ) {
    final recorder = recorders.firstWhere((r) => r.index == item.recorderIndex);
    final nestedProps = UeReader(recorder.nested.data).readProperties();

    UeProperty? target;
    var ordinal = 0;
    _walkItems(nestedProps, (props, staticName, inventoryId) {
      if (ordinal == item.ordinal) {
        final candidate = findProperty(props, arrayName);
        if (candidate != null && candidate.value is UeStructArray) {
          target = candidate;
        }
      }
      ordinal++;
    });

    final arrayProp = target;
    if (arrayProp == null) {
      throw StateError('could not re-locate $arrayName on ${item.staticName} '
          '(recorder ${item.recorderIndex}, ordinal ${item.ordinal})');
    }

    return _spliceArray(recorder, nestedProps, arrayProp, newCount, writeElements);
  }

  /// Splices new element bytes into [arrayProp] and propagates the length change
  /// out through the recorder's nested stream.
  ProspectDocument _spliceArray(
    RecorderRef recorder,
    List<UeProperty> nestedProps,
    UeProperty arrayProp,
    int newCount,
    void Function(UeWriter writer) writeElements,
  ) {
    final array = arrayProp.value as UeStructArray;

    final replacement = UeWriter();
    writeElements(replacement);

    final bodiesEnd =
        array.elements.isEmpty ? array.elementsStart : array.elements.last.end;

    final nestedResult = StreamSplicer(recorder.nested.data, nestedProps).splice(
      array.elementsStart,
      bodiesEnd,
      replacement.toBytes(),
      countOffset: arrayProp.countOffset,
      newCount: newCount,
    );

    return replaceNestedStream(recorder, nestedResult.data);
  }

  // --- player buffs ---------------------------------------------------------

  /// Buffs and debuffs currently on each player, keyed by Steam ID.
  Map<String, List<PlayerModifier>> playerModifiers() {
    final out = <String, List<PlayerModifier>>{};
    for (final recorder in recorders) {
      final nested = UeReader(recorder.nested.data).readProperties();
      final owner = _ownerOf(nested);
      if (owner == null) continue;

      final array = findProperty(nested, 'Modifiers')?.value;
      if (array is! UeStructArray) continue;

      out[owner] = array.elements.map((element) {
        final props = element.properties;
        return PlayerModifier(
          findProperty(props, 'RowName')?.value as String? ?? '?',
          timeRemaining: _asDouble(findProperty(props, 'TimeRemaining')?.value),
          initialLifetime:
              _asDouble(findProperty(props, 'InitialModifierLifeTime')?.value),
          durationBuff:
              _asDouble(findProperty(props, 'DurationBuffModifier')?.value, 1),
          effectiveness:
              findProperty(props, 'ModifierEffectiveness')?.value as int? ?? 100,
        );
      }).toList();
    }

    return out;
  }

  /// Replaces the buff list on the player identified by [playerId].
  ///
  /// A buff here changes the player's stats rather than an item's, so weapons
  /// stay unmodified — no attachment, no stat entry, and none of the visual
  /// treatment the game gives an altered item.
  ProspectDocument setPlayerModifiers(
      String playerId, List<PlayerModifier> modifiers) {
    for (final recorder in recorders) {
      final nested = UeReader(recorder.nested.data).readProperties();
      if (_ownerOf(nested) != playerId) continue;

      final arrayProp = findProperty(nested, 'Modifiers');
      if (arrayProp == null || arrayProp.value is! UeStructArray) continue;

      return _spliceArray(recorder, nested, arrayProp, modifiers.length,
          (writer) {
        for (final modifier in modifiers) {
          writer.writeStringProperty('RowName', modifier.rowName,
              type: 'NameProperty');
          writer.writeFloatProperty('TimeRemaining', modifier.timeRemaining);
          writer.writeFloatProperty(
              'InitialModifierLifeTime', modifier.initialLifetime);
          writer.writeFloatProperty(
              'DurationBuffModifier', modifier.durationBuff);
          writer.writeIntProperty(
              'ModifierEffectiveness', modifier.effectiveness);
          writer.writeNone();
        }
      });
    }

    throw StateError('no player recorder found for $playerId');
  }

  static double _asDouble(Object? value, [double fallback = 0]) {
    if (value is double) return value;
    if (value is int) return value.toDouble();
    return fallback;
  }

  /// Reads an item's `AdditionalStats` entries.
  static List<ItemStat> _readStats(List<UeProperty> props) {
    final array = findProperty(props, 'AdditionalStats')?.value;
    if (array is! UeStructArray) return const [];

    final stats = <ItemStat>[];
    for (final element in array.elements) {
      final name = findProperty(element.properties, 'Name')?.value;
      final value = findProperty(element.properties, 'Value')?.value;
      final index = findProperty(element.properties, 'Index')?.value;
      if (name is String && value is int) {
        stats.add(ItemStat(name, value, index: index is int ? index : -1));
      }
    }

    return stats;
  }

  /// Re-parses every stream and confirms the size bookkeeping is still exact.
  /// A structural edit that broke an enclosing length shows up here.
  DocumentCheck check() {
    var properties = 0;
    var mismatches = 0;
    final failures = <String>[];

    void inspect(List<UeProperty> props, String where) {
      for (final prop in flattenProperties(props)) {
        properties++;
        if (!prop.sizeIsConsistent) {
          mismatches++;
          if (failures.length < 10) {
            failures.add('$where: ${prop.name} (${prop.type}) '
                'declared=${prop.declaredSize} '
                'actual=${prop.valueEnd - prop.valueStart}');
          }
        }
        final value = prop.value;
        if (value is UeStructArray) {
          final bodies = value.elements.isEmpty
              ? 0
              : value.elements.last.end - value.elementsStart;
          if (value.elementSize != bodies) {
            mismatches++;
            if (failures.length < 10) {
              failures.add('$where: ${prop.name} element size '
                  '${value.elementSize} != bodies $bodies');
            }
          }
        }
      }
    }

    for (final recorder in recorders) {
      inspect(recorder.outerProperties, 'recorder ${recorder.index} outer');
      try {
        inspect(UeReader(recorder.nested.data).readProperties(),
            'recorder ${recorder.index} ${recorder.label}');
      } on Exception catch (e) {
        failures.add('recorder ${recorder.index} parse failed: $e');
      } on RangeError catch (e) {
        failures.add('recorder ${recorder.index} parse failed: $e');
      }
    }

    return DocumentCheck(
      recorders: recorders.length,
      properties: properties,
      mismatches: mismatches,
      failures: failures,
    );
  }

  /// Steam ID of the player a recorder belongs to, if it is a player recorder.
  static String? _ownerOf(List<UeProperty> nested) {
    final character = findProperty(nested, 'PlayerCharacterID')?.value;
    if (character is! UeStruct) return null;

    final id = findProperty(character.properties, 'PlayerID')?.value;
    return id is String && id.isNotEmpty ? id : null;
  }

  /// Visits every property list that looks like an item slot, tracking which
  /// inventory it was found in.
  static void _walkItems(
    List<UeProperty> props,
    void Function(List<UeProperty> props, String staticName, int? inventoryId)
        visit, {
    int? inventoryId,
  }) {
    final staticData = findProperty(props, 'ItemStaticData');
    if (staticData != null && staticData.value is String) {
      final staticName = staticData.value as String;
      if (staticName.isNotEmpty && staticName != 'None') {
        visit(props, staticName, inventoryId);
      }
    }

    for (final prop in props) {
      final value = prop.value;
      if (value is UeStruct) {
        _walkItems(value.properties, visit, inventoryId: inventoryId);
      } else if (value is UeStructArray) {
        for (final element in value.elements) {
          final declared =
              findProperty(element.properties, 'InventoryID')?.value;
          _walkItems(element.properties, visit,
              inventoryId: declared is int ? declared : inventoryId);
        }
      }
    }
  }
}

class RecorderRef {
  final int index;
  final String className;
  final String? objectName;

  /// Properties of the recorder element, with spans in the outer buffer.
  final List<UeProperty> outerProperties;

  /// The `BinaryData` array property in the outer buffer.
  final UeProperty binaryData;

  /// The nested property stream.
  final UeByteArray nested;

  const RecorderRef({
    required this.index,
    required this.className,
    required this.objectName,
    required this.outerProperties,
    required this.binaryData,
    required this.nested,
  });

  String get label {
    final short = className.split('.').last;
    return objectName == null || objectName!.isEmpty || objectName == 'None'
        ? short
        : '$short ($objectName)';
  }
}

/// One buff or debuff on a player, an entry of the `Modifiers` array.
///
/// The `RowName` is a `D_ModifierStates` row, whose `GrantedStats` are applied
/// to the player while the buff lasts. `Melee_Boost`, for example, grants
/// `BaseMeleeDamage_+%: 200`.
///
/// Because the stats land on the player rather than an item, weapons stay
/// visually unmodified.
class PlayerModifier {
  final String rowName;

  /// Seconds left. Real buffs count down; a very large value effectively never
  /// expires.
  final double timeRemaining;

  final double initialLifetime;
  final double durationBuff;

  /// Percentage strength, normally 100.
  final int effectiveness;

  const PlayerModifier(
    this.rowName, {
    this.timeRemaining = 99999999,
    this.initialLifetime = 99999999,
    this.durationBuff = 1,
    this.effectiveness = 100,
  });

  @override
  String toString() =>
      '$rowName (${timeRemaining.toStringAsFixed(0)}s, $effectiveness%)';
}

class ModdableItem {
  final int recorderIndex;

  /// Position of this item within its recorder, used to re-locate it after the
  /// buffer shifts.
  final int ordinal;

  final String container;
  final String staticName;
  final List<String> mods;

  /// `name:type` pairs seen on existing entries, to confirm the shape we write.
  final List<String> modPropertyTypes;

  final String structType;

  /// Named per-item stats. Editing these changes an item's numbers without
  /// listing anything in the tooltip's mod section.
  final List<ItemStat> additionalStats;

  /// Steam ID of the owning player, or null for world containers.
  final String? ownerId;

  /// Inventory the item sits in. [equippedInventoryId] means it is worn.
  final int? inventoryId;

  const ModdableItem({
    required this.recorderIndex,
    required this.ordinal,
    required this.container,
    required this.staticName,
    required this.mods,
    required this.modPropertyTypes,
    required this.structType,
    this.additionalStats = const [],
    this.ownerId,
    this.inventoryId,
  });

  bool get isEquipped => inventoryId == equippedInventoryId;

  bool get belongsToPlayer => ownerId != null;

  /// See [ProspectItem.describeLocation].
  String describeLocation(String? localUserId) {
    final owner = ownerId;
    if (owner == null) return container;

    final who = owner == localUserId
        ? 'You'
        : 'Player …${owner.length > 4 ? owner.substring(owner.length - 4) : owner}';
    final where = isEquipped ? 'equipped' : 'inventory $inventoryId';

    return '$who · $where';
  }

  @override
  String toString() => '$staticName mods=$mods';
}

class DocumentCheck {
  final int recorders;
  final int properties;
  final int mismatches;
  final List<String> failures;

  const DocumentCheck({
    required this.recorders,
    required this.properties,
    required this.mismatches,
    required this.failures,
  });

  bool get isValid => mismatches == 0 && failures.isEmpty;
}
