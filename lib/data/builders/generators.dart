import 'table_source.dart';

/// Generators for each extracted game table.
///
/// Every one turns a table into a `const` Dart map keyed by row name, so lookups
/// at runtime cost nothing and the app carries no game files.

/// `D_ItemsStatic` -> the master item list.
String generateItems(Map table) {
  final buffer = generatedFile(import: 'package:icarus_save_editor/data/data.dart')
    ..writeln('const itemsStatic = <String, ItemRow>{');

  for (final row in tableRows(table)) {
    final name = rowName(row);
    if (name == null) continue;

    final itemable = rowReference(row['Itemable']);
    final durable = rowReference(row['Durable']);
    buffer.writeln('  ${dartString(name)}: ItemRow(${dartString(name)}, '
        '${itemable == null ? 'null' : dartString(itemable)}, '
        '${durable == null ? 'null' : dartString(durable)}),');
  }

  buffer.writeln('};');
  return buffer.toString();
}

/// `D_Itemable` -> row name to the name a player sees.
String generateItemables(Map table) {
  final buffer = generatedFile()..writeln('const itemables = <String, String>{');

  for (final row in tableRows(table)) {
    final name = rowName(row);
    if (name == null) continue;

    final display = localisedText(row['DisplayName']);
    if (display.isEmpty) continue;
    buffer.writeln('  ${dartString(name)}: ${dartString(display)},');
  }

  buffer.writeln('};');
  return buffer.toString();
}

/// `D_Durable` -> row name to maximum durability.
///
/// Rows with no maximum are skipped rather than stored as null: absent from the
/// map and mapped-to-null mean the same thing to callers, and skipping keeps the
/// generated file smaller.
String generateDurables(Map table) {
  final buffer = generatedFile()..writeln('const durables = <String, int>{');

  for (final row in tableRows(table)) {
    final name = rowName(row);
    if (name == null) continue;

    final maximum = row['Max_Durability'];
    if (maximum is! int) continue;
    buffer.writeln('  ${dartString(name)}: $maximum,');
  }

  buffer.writeln('};');
  return buffer.toString();
}

/// `D_Alterations` -> the item mods, with the stats each one grants.
String generateAlterations(Map table) {
  final buffer =
      generatedFile(import: 'package:icarus_save_editor/data/data.dart')
        ..writeln('const alterationRows = <String, AlterationRow>{');

  for (final row in tableRows(table)) {
    final name = rowName(row);
    if (name == null) continue;

    var display = localisedText(row['DisplayName']);
    if (display.isEmpty) display = name;
    final description = localisedText(row['Description']);

    buffer.writeln('  ${dartString(name)}: AlterationRow(${dartString(name)}, '
        '${dartString(display)}, ${dartString(description)}, '
        '${statMapLiteral(row['Stats'])}),');
  }

  buffer.writeln('};');
  return buffer.toString();
}

/// `D_Stats` -> the stat vocabulary an item or buff can use.
String generateStats(Map table) {
  final buffer =
      generatedFile(import: 'package:icarus_save_editor/data/data.dart')
        ..writeln('const statRows = <String, StatRow>{');

  for (final row in tableRows(table)) {
    final name = rowName(row);
    if (name == null) continue;

    // The positive phrasing carries the unit and reads like the tooltip,
    // e.g. "+{0}% Melee Damage".
    var template = localisedText(row['PositiveDescription']);
    if (template.isEmpty) template = localisedText(row['Title']);

    final category = rowReference(row['StatCategory']) ?? '';
    final hidden = row['bHideStatInUserInterface'] == true;

    buffer.write('  ${dartString(name)}: StatRow(${dartString(name)}, '
        '${dartString(template)}, ${dartString(category)}');
    if (hidden) buffer.write(', hidden: true');
    buffer.writeln('),');
  }

  buffer.writeln('};');
  return buffer.toString();
}

/// `D_ModifierStates` -> buffs and debuffs that can sit on a player.
///
/// `SaveToDatabase` and `VisibleToPlayer` are carried through because they decide
/// whether a buff is any use to a save editor: one the game does not persist is
/// discarded on load, and one that is not visible shows no buff-bar icon.
String generateModifiers(Map table) {
  final buffer =
      generatedFile(import: 'package:icarus_save_editor/data/data.dart')
        ..writeln('const modifierRows = <String, ModifierRow>{');

  for (final row in tableRows(table)) {
    final name = rowName(row);
    if (name == null) continue;

    var display = localisedText(row['ModifierName']);
    if (display.isEmpty) display = name;
    final description = localisedText(row['ModifierDescription']);

    // Defaults come from the table's own Defaults block.
    final visible = row['VisibleToPlayer'] as bool? ?? true;
    final savable = row['SaveToDatabase'] as bool? ?? true;

    buffer.write('  ${dartString(name)}: ModifierRow(${dartString(name)}, '
        '${dartString(display)}, ${dartString(description)}, '
        '${statMapLiteral(row['GrantedStats'])}');
    if (!visible) buffer.write(', visible: false');
    if (!savable) buffer.write(', savable: false');
    buffer.writeln('),');
  }

  buffer.writeln('};');
  return buffer.toString();
}
