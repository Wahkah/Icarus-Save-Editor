import '../generated/generated.dart';
import 'stat_row.dart';

/// One row of `D_ModifierStates` — a buff or debuff that can sit on a player.
///
/// A buff's stats apply to the player rather than to an item, so it can raise
/// damage without modifying any gear.
class ModifierRow {
  final String name;
  final String label;
  final String description;

  /// Stats granted while the buff is active.
  final Map<String, num> stats;

  /// Whether the game shows this in the player's buff bar.
  final bool visible;

  /// Whether the game persists this buff in a save.
  ///
  /// **A buff the game does not save is discarded when the save loads**, so
  /// adding one with an editor achieves nothing. Learned from `Ape_Slam_Boost`,
  /// which is otherwise identical to `Melee_Boost` and had no effect in game.
  final bool savable;

  const ModifierRow(this.name, this.label, this.description, this.stats,
      {this.visible = true, this.savable = true});

  /// Readable effects, e.g. `['+200% Melee Damage']`.
  List<String> get effects => [
        for (final stat in stats.entries)
          statRows[stat.key]?.describe(stat.value) ??
              describeRawStat(stat.key, stat.value)
      ];

  /// True when this buff is worth offering: it persists, and it grants something.
  bool get isUsable => savable && stats.isNotEmpty;

  bool matches(String query) {
    final needle = query.toLowerCase();

    return label.toLowerCase().contains(needle) ||
        name.toLowerCase().contains(needle) ||
        effects.any((effect) => effect.toLowerCase().contains(needle));
  }

  @override
  String toString() => '$name ($label)';
}

/// Display name for a buff row, falling back to the row name.
String modifierLabel(String name) => modifierRows[name]?.label ?? name;
