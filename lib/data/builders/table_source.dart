/// Helpers shared by every generator that turns an extracted game table into a
/// Dart lookup.
///
/// The tables are the JSON exports of Unreal data tables, all shaped as
/// `{"RowStruct": ..., "Defaults": {...}, "Rows": [ {...}, ... ]}`.
library;

/// Rows of an extracted table, as maps.
Iterable<Map> tableRows(Map table) {
  final rows = table['Rows'];
  if (rows is! List) return const [];

  return rows.whereType<Map>();
}

/// The `Name` field of a row, or null when it is missing or blank — a row
/// without one cannot be looked up, so generators skip it.
String? rowName(Map row) {
  final name = row['Name'];

  return name is String && name.isNotEmpty ? name : null;
}

/// Reads a nested row reference such as `{"RowName": "Steel_Knife"}`.
String? rowReference(Object? value) {
  if (value is! Map) return null;
  final name = value['RowName'];
  if (name is! String || name.isEmpty || name == 'None') return null;

  return name;
}

/// Unwraps an Unreal localised-text literal down to the text a player sees.
///
/// Handles the two forms the tables use:
/// ```
/// NSLOCTEXT("D_Alterations", "Cooling-DisplayName", "Cooling")
/// INVTEXT("Some literal")
/// ```
/// The final quoted argument is taken as the text, so a value containing commas
/// survives — splitting on ',' would truncate it.
String localisedText(Object? raw) {
  if (raw is! String || raw.isEmpty) return '';

  final nsloctext = RegExp(
      r'^NSLOCTEXT\s*\(\s*".*?"\s*,\s*".*?"\s*,\s*"(.*)"\s*\)$',
      dotAll: true);
  final nsMatch = nsloctext.firstMatch(raw);
  if (nsMatch != null) return nsMatch.group(1)!;

  final invtext = RegExp(r'^INVTEXT\s*\(\s*"(.*)"\s*\)$', dotAll: true);
  final invMatch = invtext.firstMatch(raw);
  if (invMatch != null) return invMatch.group(1)!;

  return raw;
}

/// Unwraps a stat key, which the tables write as `(Value="BaseMeleeDamage_+%")`.
String statKey(Object? raw) {
  final key = raw.toString();
  final match = RegExp(r'^\(\s*Value\s*=\s*"(.*)"\s*\)$').firstMatch(key);

  return match != null ? match.group(1)! : key;
}

/// Escapes a value for embedding in a generated double-quoted Dart string.
String dartString(String value) {
  final escaped = value
      .replaceAll(r'\', r'\\')
      .replaceAll('"', r'\"')
      .replaceAll(r'$', r'\$')
      .replaceAll('\r', r'\r')
      .replaceAll('\n', r'\n');

  return '"$escaped"';
}

/// Renders a `{"stat": value}` map as a Dart map literal.
String statMapLiteral(Object? raw) {
  if (raw is! Map || raw.isEmpty) return '{}';

  final parts = <String>[];
  raw.forEach((key, value) {
    if (value is num) {
      parts.add('${dartString(statKey(key))}: $value');
    }
  });

  return '{${parts.join(', ')}}';
}

/// Opens a generated file with the standard header.
StringBuffer generatedFile({String? import}) {
  final buffer = StringBuffer()
    ..writeln('// GENERATED FROM GAME DATA — DO NOT EDIT.')
    ..writeln('// Regenerate with scripts/Extract-Tables.ps1.');
  if (import != null) {
    buffer.writeln("import '$import';");
  }
  buffer.writeln();

  return buffer;
}
