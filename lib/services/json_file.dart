import 'dart:convert';
import 'dart:io';

/// A JSON save file, read and written with a backup.
///
/// Every save this editor touches gets copied aside before being overwritten, so
/// a bad edit is always recoverable. Backups are named
/// `<file>.editor_backup_<timestamp>` and are ignored by the game, which only
/// reads exact `.json` names.
class JsonFile {
  final File file;

  /// The decoded document. Edits mutate this in place and are written on [save].
  Map<String, dynamic> document;

  JsonFile(this.file, this.document);

  static Future<JsonFile?> read(File file) async {
    if (!await file.exists()) return null;

    final bytes = await file.readAsBytes();
    return JsonFile(file, decode(bytes));
  }

  /// Decodes JSON, tolerating the byte order mark Icarus sometimes writes.
  static Map<String, dynamic> decode(List<int> bytes) {
    var data = bytes;
    if (data.length >= 3 &&
        data[0] == 0xEF &&
        data[1] == 0xBB &&
        data[2] == 0xBF) {
      data = data.sublist(3);
    }

    return json.decode(utf8.decode(data)) as Map<String, dynamic>;
  }

  /// Writes the document back, after taking a backup.
  Future<void> save() async {
    await backup(file);
    await file.writeAsString(json.encode(document));
  }

  /// Copies [file] aside. Returns the backup, or null when there was nothing to
  /// copy.
  static Future<File?> backup(File file) async {
    if (!await file.exists()) return null;

    final target = File('${file.path}.editor_backup_${timestamp()}');
    if (await target.exists()) return target;

    return file.copy(target.path);
  }

  /// `20260729_224500`, sortable and safe in a filename.
  static String timestamp() {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');

    return '${now.year}${two(now.month)}${two(now.day)}_'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}';
  }
}
