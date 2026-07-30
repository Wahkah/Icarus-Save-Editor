import '../generated/generated.dart';
import 'stat_row.dart';

/// One row of `D_Alterations` — an item mod.
///
/// A mod is self-contained: display information plus a set of stat modifiers.
/// Neither this table nor `D_ItemsStatic` records which items a mod may go on, so
/// the restriction seen in game comes from the crafting UI rather than the save
/// data. That is why an editor can put any mod on any item — though a stat the
/// item never reads simply does nothing.
class AlterationRow {
  final String name;
  final String label;
  final String description;

  /// Stat modifiers keyed by stat name, e.g. `BaseMeleeDamage_+%` -> 20.
  final Map<String, num> stats;

  const AlterationRow(this.name, this.label, this.description, this.stats);

  /// Readable effects, e.g. `['+20% Melee Damage']`.
  List<String> get effects => [
        for (final stat in stats.entries)
          statRows[stat.key]?.describe(stat.value) ??
              describeRawStat(stat.key, stat.value)
      ];

  /// True when this changes anything a weapon cares about, for filtering a long
  /// list down to the mods worth putting on gear.
  bool get affectsCombat => stats.keys.any((stat) =>
      stat.contains('Damage') ||
      stat.contains('Critical') ||
      stat.contains('AttackSpeed') ||
      stat.contains('Penetration') ||
      stat.contains('RateOfFire') ||
      stat.contains('Reload') ||
      stat.contains('AmmoCapacity') ||
      stat.contains('Projectile'));

  bool matches(String query) {
    final needle = query.toLowerCase();

    return label.toLowerCase().contains(needle) ||
        name.toLowerCase().contains(needle) ||
        effects.any((effect) => effect.toLowerCase().contains(needle));
  }

  @override
  String toString() => '$name ($label)';
}

/// Display name for a mod row, falling back to the row name.
String alterationLabel(String name) => alterationRows[name]?.label ?? name;
