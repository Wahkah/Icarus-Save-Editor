import 'dart:convert';
import 'dart:math';

import '../data/data.dart';

/// An item stored in a JSON save — station storage or a drop loadout.
///
/// Both files use the same shape, so one wrapper serves both:
/// ```json
/// {
///   "ItemStaticData":  {"RowName": "Meta_Knife_Printed"},
///   "ItemDynamicData": [{"PropertyType": "Durability", "Value": 30000}, ...],
///   "CustomProperties": {"Stats": [...], "Alterations": [], ...},
///   "DatabaseGUID": "8BB9EF8F...",
/// }
/// ```
///
/// Stats under `CustomProperties.Stats` are the JSON counterpart of the binary
/// `AdditionalStats`, and behave the same way: they apply to the player while the
/// item is held, without being listed as a mod on the tooltip.
class SaveItem {
  /// The raw JSON, mutated in place so anything this class does not model is
  /// preserved when the file is written back.
  final Map item;

  SaveItem(this.item);

  static final Random _random = Random();

  /// `D_ItemsStatic` row name, e.g. `Meta_Knife_Printed`.
  String get rowName {
    final data = item['ItemStaticData'];

    return data is Map ? (data['RowName']?.toString() ?? '?') : '?';
  }

  ItemRow? get row => itemsStatic[rowName];

  String get label => itemLabel(rowName);

  String get guid => item['DatabaseGUID']?.toString() ?? '';

  // --- durability -----------------------------------------------------------

  List get _dynamicData {
    final data = item['ItemDynamicData'];

    return data is List ? data : const [];
  }

  Map? _property(String type) {
    for (final entry in _dynamicData) {
      if (entry is Map && entry['PropertyType'] == type) return entry;
    }

    return null;
  }

  bool get hasDurability => _property('Durability') != null;

  int? get durability {
    final value = _property('Durability')?['Value'];

    return value is int ? value : null;
  }

  set durability(int? value) {
    if (value == null) return;
    _property('Durability')?['Value'] = value;
  }

  int? get maxDurability => row?.maxDurability;

  /// 0-100, or null when either side of the fraction is unknown.
  double? get durabilityPercent {
    final current = durability;
    final max = maxDurability;
    if (current == null || max == null || max == 0) return null;

    return (current / max) * 100;
  }

  bool get isWorn {
    final current = durability;
    final max = maxDurability;

    return current != null && max != null && current < max;
  }

  /// Restores full durability, if a maximum is known.
  void repair() {
    final max = maxDurability;
    if (max != null) durability = max;
  }

  int get stackSize {
    final value = _property('ItemableStack')?['Value'];

    return value is int ? value : 1;
  }

  set stackSize(int value) => _property('ItemableStack')?['Value'] = value;

  // --- stats ----------------------------------------------------------------

  Map? get _custom {
    final custom = item['CustomProperties'];

    return custom is Map ? custom : null;
  }

  /// Named stats on this item.
  List<ItemStat> get stats {
    final raw = _custom?['Stats'];
    if (raw is! List) return const [];

    final out = <ItemStat>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      final stat = entry['Stat'];
      final name = stat is Map ? stat['Value'] : null;
      final value = entry['Value'];
      if (name is String && value is int) out.add(ItemStat(name, value));
    }

    return out;
  }

  /// Replaces the stat list, keeping the shape the game writes.
  ///
  /// Pass the complete list: dropping a `*_Enum` entry would stop the game
  /// treating the item as the tool it is.
  set stats(List<ItemStat> value) {
    final custom = _custom;
    if (custom == null) return;

    custom['Stats'] = [
      for (final stat in value)
        {
          'Stat': {'Value': stat.name},
          'Value': stat.value,
        }
    ];
  }

  /// Stats that change numbers, i.e. excluding the `*_Enum` type tags.
  List<ItemStat> get effectStats =>
      stats.where((stat) => !stat.isTypeTag).toList();

  /// Mods, read only: every `Alterations` array in a real save is empty, so the
  /// shape of an entry is unverified and writing a guess could break the item.
  /// Stats cover strictly more anyway.
  int get modCount {
    final raw = _custom?['Alterations'];

    return raw is List ? raw.length : 0;
  }

  // --- creation -------------------------------------------------------------

  /// Builds an item of [rowName], shaped the way the game writes stored gear.
  static SaveItem create(String rowName, {int stack = 1}) {
    final max = itemsStatic[rowName]?.maxDurability;

    return SaveItem({
      'ItemStaticData': {
        'RowName': rowName,
        'DataTableName': 'D_ItemsStatic',
      },
      'ItemDynamicData': [
        {'PropertyType': 'AssociatedItemInventoryId', 'Value': 0},
        {'PropertyType': 'AssociatedItemInventorySlot', 'Value': 0},
        {'PropertyType': 'DynamicState', 'Value': 0},
        {'PropertyType': 'GunCurrentMagSize', 'Value': 0},
        {'PropertyType': 'CurrentAmmoType', 'Value': 0},
        {'PropertyType': 'BuildingVariation', 'Value': 0},
        {'PropertyType': 'ItemableStack', 'Value': stack},
        // Only durable items carry this property in a real save.
        if (max != null) {'PropertyType': 'Durability', 'Value': max},
      ],
      'ItemCustomStats': [],
      'CustomProperties': {
        'StaticWorldStats': [],
        'StaticWorldHeldStats': [],
        'Stats': [],
        'Alterations': [],
        'LivingItemSlots': [],
      },
      'DatabaseGUID': newGuid(),
      'ItemOwnerLookupId': -1,
      'RuntimeTags': {'GameplayTags': []},
    });
  }

  /// A deep copy with a fresh GUID.
  ///
  /// Deep so editing the copy's stats cannot reach back into the original, and a
  /// new GUID because two items sharing one are the same database entry to the
  /// game.
  SaveItem duplicate() {
    final copy = json.decode(json.encode(item)) as Map;
    copy['DatabaseGUID'] = newGuid();

    return SaveItem(copy);
  }

  /// 32 uppercase hex characters, matching what the game writes.
  static String newGuid() {
    const digits = '0123456789ABCDEF';

    return String.fromCharCodes(
        List.generate(32, (_) => digits.codeUnitAt(_random.nextInt(16))));
  }

  @override
  String toString() => '$rowName ($label)';
}
