import 'dart:convert';

import 'json_file.dart';

/// Characters on this account (`Characters.json`).
///
/// The file is unusual: it stores each character as a JSON **string** inside an
/// array, so the contents must be decoded a second time.
/// ```json
/// { "Characters.json": ["{\"CharacterName\":\"...\",\"XP\":123}", ...] }
/// ```
class Characters {
  static const String _key = 'Characters.json';

  final JsonFile _file;
  final List<Character> all;

  Characters(this._file, this.all);

  static Characters from(JsonFile file) {
    final raw = file.document[_key];

    return Characters(file, [
      if (raw is List)
        for (final entry in raw)
          if (entry is String) Character(json.decode(entry) as Map)
    ]);
  }

  /// Re-encodes each character back to its nested string form.
  Future<void> save() async {
    _file.document[_key] = [
      for (final character in all) json.encode(character.data)
    ];
    await _file.save();
  }
}

/// A single character. Talents live here, and this editor never touches them —
/// buffs and gear stats are applied elsewhere, so a character's earned progress
/// stays untouched.
class Character {
  final Map data;

  Character(this.data);

  String get name => data['CharacterName']?.toString() ?? 'unnamed';

  int get xp => _int('XP');
  set xp(int value) => data['XP'] = value;

  int get xpDebt => _int('XP_Debt');
  set xpDebt(int value) => data['XP_Debt'] = value;

  bool get isDead => data['IsDead'] == true;
  set isDead(bool value) => data['IsDead'] = value;

  bool get isAbandoned => data['IsAbandoned'] == true;
  set isAbandoned(bool value) => data['IsAbandoned'] = value;

  /// How many talents the character has unlocked, shown so it is obvious the
  /// editor leaves the skill tree alone.
  int get talentCount {
    final talents = data['Talents'];

    return talents is List ? talents.length : 0;
  }

  String get lastWorld => data['LastProspectId']?.toString() ?? '';

  int _int(String key) {
    final value = data[key];

    return value is int ? value : 0;
  }

  @override
  String toString() => '$name ($xp XP)';
}

/// Account-wide currencies (`Profile.json`).
///
/// Amounts are held in a `MetaResources` list of `{MetaRow, Count}` pairs, one per
/// currency, and a currency the player has never earned is simply absent — so
/// setting one may need to create its entry.
class Profile {
  final JsonFile _file;

  Profile(this._file);

  static const Map<String, String> currencies = {
    'Credits': 'Credits',
    'Exotic1': 'Exotics',
    'Exotic2': 'Red Exotics',
    'Refund': 'Refund tokens',
    'Biomass': 'Biomass',
    'ExoticUranium': 'Exotic uranium',
  };

  String get steamId => _file.document['UserID']?.toString() ?? '';

  List get _resources {
    final raw = _file.document['MetaResources'];
    if (raw is List) return raw;

    final created = <dynamic>[];
    _file.document['MetaResources'] = created;

    return created;
  }

  int amountOf(String row) {
    for (final entry in _resources) {
      if (entry is Map && entry['MetaRow'] == row) {
        final count = entry['Count'];
        return count is int ? count : 0;
      }
    }

    return 0;
  }

  void setAmount(String row, int value) {
    for (final entry in _resources) {
      if (entry is Map && entry['MetaRow'] == row) {
        entry['Count'] = value;
        return;
      }
    }
    _resources.add({'MetaRow': row, 'Count': value});
  }

  Future<void> save() => _file.save();
}
