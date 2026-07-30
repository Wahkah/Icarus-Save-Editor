import '../generated/generated.dart';

/// One row of `D_ItemsStatic`, the game's master list of every item.
///
/// A row on its own carries almost nothing: it points at other tables for the
/// pieces that matter. `itemableKey` resolves through `D_Itemable` to the name a
/// player sees, and `durableKey` through `D_Durable` to how much durability the
/// item has. Both are absent for plenty of items, hence the lookups rather than
/// stored values.
class ItemRow {
  /// Row name as it appears in a save, e.g. `Meta_Knife_Printed`.
  final String name;

  final String? itemableKey;
  final String? durableKey;

  const ItemRow(this.name, this.itemableKey, this.durableKey);

  /// Name to show a player, falling back to the row name so this is never empty.
  String get label {
    final display = itemables[itemableKey];

    return display == null || display.isEmpty ? name : display;
  }

  /// Maximum durability, or null when the item cannot wear out.
  int? get maxDurability => durables[durableKey];

  bool get isDurable => maxDurability != null;

  /// True when [query] matches either the player-facing name or the row name, so
  /// searching works whichever one someone knows.
  bool matches(String query) {
    final needle = query.toLowerCase();

    return label.toLowerCase().contains(needle) ||
        name.toLowerCase().contains(needle);
  }

  @override
  String toString() => '$name ($label)';
}

/// The item with row name [name], or null when the game has no such row.
ItemRow? itemRow(String? name) => name == null ? null : itemsStatic[name];

/// Player-facing name for a row name, falling back to the row name itself.
String itemLabel(String name) => itemsStatic[name]?.label ?? name;
