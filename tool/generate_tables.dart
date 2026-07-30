import 'dart:convert';
import 'dart:io';

import 'package:icarus_save_editor/data/builders/generators.dart';
import 'package:path/path.dart' as p;

/// Turns the game tables in `game_tables/` into Dart lookups under
/// `lib/data/generated/`.
///
/// ```
/// dart run tool/generate_tables.dart
/// ```
///
/// The extracted tables are the game's own data and stay out of version control;
/// only the generated Dart is committed. Use `scripts/Extract-Tables.ps1` to
/// produce them from an Icarus install.
const Map<String, ({String output, String Function(Map) generate})> _tables = {
  'D_ItemsStatic.json': (output: 'items.g.dart', generate: generateItems),
  'D_Itemable.json': (output: 'itemables.g.dart', generate: generateItemables),
  'D_Durable.json': (output: 'durables.g.dart', generate: generateDurables),
  'D_Alterations.json': (
    output: 'alterations.g.dart',
    generate: generateAlterations
  ),
  'D_Stats.json': (output: 'stats.g.dart', generate: generateStats),
  'D_ModifierStates.json': (
    output: 'modifiers.g.dart',
    generate: generateModifiers
  ),
};

Future<void> main(List<String> args) async {
  final root = Directory.current.path;
  final source = Directory(p.join(root, 'game_tables'));
  final target = Directory(p.join(root, 'lib', 'data', 'generated'));

  if (!await source.exists()) {
    stderr.writeln('No game_tables/ folder. Run scripts/Extract-Tables.ps1 '
        'against an Icarus install first.');
    exitCode = 2;
    return;
  }
  await target.create(recursive: true);

  var written = 0;
  final missing = <String>[];

  for (final entry in _tables.entries) {
    final file = File(p.join(source.path, entry.key));
    if (!await file.exists()) {
      missing.add(entry.key);
      continue;
    }

    // Extracted tables sometimes carry a byte order mark.
    final table = json.decode(await file.readAsString(encoding: utf8)) as Map;
    final code = entry.value.generate(table);
    final out = File(p.join(target.path, entry.value.output));
    await out.writeAsString(code);

    final rows = (table['Rows'] as List?)?.length ?? 0;
    print('${entry.key.padRight(24)} $rows rows -> ${entry.value.output}');
    written++;
  }

  await _writeBarrel(target);

  print('');
  print('generated $written file(s)');
  if (missing.isNotEmpty) {
    print('missing tables (skipped): ${missing.join(', ')}');
    print('anything relying on them will be empty.');
  }
}

/// Rewrites the barrel so it exports exactly what exists on disk.
Future<void> _writeBarrel(Directory target) async {
  final files = await target
      .list()
      .where((entry) => entry is File && entry.path.endsWith('.g.dart'))
      .map((entry) => p.basename(entry.path))
      .toList();
  files.sort();

  final buffer = StringBuffer()
    ..writeln('// GENERATED — DO NOT EDIT.')
    ..writeln('// Rewritten by tool/generate_tables.dart.')
    ..writeln();
  for (final file in files) {
    buffer.writeln("export '$file';");
  }

  await File(p.join(target.path, 'generated.dart'))
      .writeAsString(buffer.toString());
}
