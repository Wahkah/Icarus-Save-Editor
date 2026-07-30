/// One row of `D_Stats` — a stat the game understands by name.
///
/// Stat names are the keys an item's stat list is written under, so this is the
/// vocabulary available when buffing gear.
class StatRow {
  final String name;

  /// How the game phrases the stat, with `{0}` for the value,
  /// e.g. `+{0}% Melee Damage`.
  final String template;

  /// Grouping the game uses, e.g. `Melee_Weapon` or `Stamina`.
  final String category;

  /// True when the game hides this from its own stat screens. It can still be
  /// set; it just is not listed.
  final bool hidden;

  const StatRow(this.name, this.template, this.category, {this.hidden = false});

  /// The stat with [value] filled in, e.g. `+100% Melee Damage`.
  String describe(num value) {
    if (template.isEmpty) return '$name $value';

    return template.replaceAll('{0}', formatNumber(value));
  }

  /// True when [query] matches the name, phrasing or category.
  bool matches(String query) {
    final needle = query.toLowerCase();

    return name.toLowerCase().contains(needle) ||
        template.toLowerCase().contains(needle) ||
        category.toLowerCase().contains(needle);
  }

  @override
  String toString() => '$name ($category)';
}

/// Trims a trailing `.0` so 20.0 reads as 20.
String formatNumber(num value) {
  if (value is int || value == value.roundToDouble()) {
    return value.toInt().toString();
  }

  return value.toString();
}

/// Describes a stat from its raw name and value, used when the stat is not in
/// `D_Stats` or when no row is to hand.
///
/// The name encodes how the value applies: `_+%` additive percentage, `_%`
/// percentage, `_+` flat, `_?` a flag.
String describeRawStat(String name, num value) {
  var label = name;
  if (label.startsWith('Base')) label = label.substring(4);

  String suffix;
  if (label.endsWith('_+%')) {
    label = label.substring(0, label.length - 3);
    suffix = '${_signed(value)}%';
  } else if (label.endsWith('_%')) {
    label = label.substring(0, label.length - 2);
    suffix = '${formatNumber(value)}%';
  } else if (label.endsWith('_+')) {
    label = label.substring(0, label.length - 2);
    suffix = _signed(value);
  } else if (label.endsWith('_?')) {
    label = label.substring(0, label.length - 2);
    return '${_spaceWords(label)}: ${value == 0 ? 'no' : 'yes'}';
  } else {
    suffix = formatNumber(value);
  }

  return '${_spaceWords(label)} $suffix';
}

String _signed(num value) =>
    value >= 0 ? '+${formatNumber(value)}' : formatNumber(value);

/// `MeleeDamage` -> `Melee Damage`, leaving runs of capitals alone.
String _spaceWords(String value) {
  final buffer = StringBuffer();
  for (var i = 0; i < value.length; i++) {
    final char = value[i];
    if (char == '_') {
      buffer.write(' ');
      continue;
    }
    if (i > 0 && _isUpper(char)) {
      final previousLower = _isLower(value[i - 1]);
      final nextLower = i + 1 < value.length && _isLower(value[i + 1]);
      if (previousLower || nextLower) buffer.write(' ');
    }
    buffer.write(char);
  }

  return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

bool _isUpper(String c) => c.toUpperCase() == c && c.toLowerCase() != c;

bool _isLower(String c) => c.toLowerCase() == c && c.toUpperCase() != c;
