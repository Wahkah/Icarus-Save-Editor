import '../generated/generated.dart';
import 'stat_row.dart';

/// One named stat on an item.
///
/// The same concept appears in both save formats, so it is modelled once here:
///  * a prospect (binary) save writes `AdditionalStats` entries of
///    `{Index, Name, Value}`,
///  * a JSON save writes `CustomProperties.Stats` entries of
///    `{"Stat": {"Value": name}, "Value": value}`.
///
/// A stat applies to the player while the item is **held** — verified in game,
/// including stats unrelated to the item's own actions such as sprint stamina.
/// Stats on worn gear do nothing.
///
/// `index` is `-1` in every real save, meaning addressed by name rather than by
/// the numeric index the binary format's `DynamicData` uses for things like
/// durability.
class ItemStat {
  final String name;
  final int value;
  final int index;

  const ItemStat(this.name, this.value, {this.index = -1});

  StatRow? get row => statRows[name];

  /// Type tags such as `ToolType_Enum` say what an item *is*, not how strong it
  /// is. They must survive any edit or the game stops treating the item as that
  /// kind of tool.
  bool get isTypeTag => name.endsWith('_Enum');

  /// Readable form, e.g. `+100% Melee Damage`.
  ///
  /// Type tags are shown raw, since their numbers are enum values rather than
  /// magnitudes and phrasing them as bonuses would be misleading.
  String get description {
    if (isTypeTag) return '$name = $value';

    return row?.describe(value) ?? describeRawStat(name, value);
  }

  ItemStat withValue(int newValue) => ItemStat(name, newValue, index: index);

  @override
  String toString() => '$name=$value';
}
