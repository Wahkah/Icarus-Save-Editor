import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Handles the outer container of an Icarus prospect save
/// (`Prospects/<name>.json`).
///
/// The file is JSON of the form:
/// ```json
/// { "ProspectInfo": { ... }, "ProspectBlob": { ... } }
/// ```
/// where `ProspectBlob.BinaryBlob` is base64( zlib( uncompressed UE4 property bytes ) ).
///
/// Verified contract (see docs/PROSPECT_EDITOR_PLAN.md):
///   * `Hash`               = SHA1 hex of the *uncompressed* bytes
///   * `DataLength`         = `TotalLength` = length of the compressed bytes
///   * `UncompressedLength` = length of the uncompressed bytes
///   * single zlib stream (header 0x78 0x9c)
class ProspectFile {
  /// The full decoded JSON document (ProspectInfo + ProspectBlob preserved).
  final Map<String, dynamic> document;

  ProspectFile(this.document);

  Map<String, dynamic> get blob =>
      (document['ProspectBlob'] as Map).cast<String, dynamic>();

  /// Reads and parses a prospect file from disk, tolerating a UTF-8 BOM.
  static Future<ProspectFile> read(File file) async {
    final bytes = await file.readAsBytes();
    return ProspectFile.fromBytes(bytes);
  }

  static ProspectFile fromBytes(List<int> bytes) {
    // Strip a UTF-8 BOM if present (Icarus files sometimes carry one).
    var data = bytes;
    if (data.length >= 3 &&
        data[0] == 0xEF &&
        data[1] == 0xBB &&
        data[2] == 0xBF) {
      data = data.sublist(3);
    }
    final decoded = json.decode(utf8.decode(data)) as Map<String, dynamic>;
    return ProspectFile(decoded);
  }

  /// Returns the decompressed UE4 property bytes from the blob.
  Uint8List inflate() {
    final b64 = blob['BinaryBlob'] as String;
    final compressed = base64.decode(b64);
    final out = ZLibCodec().decoder.convert(compressed);
    return Uint8List.fromList(out);
  }

  /// Replaces the blob payload with [uncompressed], recomputing hash/lengths
  /// and re-compressing. Mutates [document] in place.
  ///
  /// A no-op repack (passing back the bytes from [inflate]) reproduces a
  /// byte-identical uncompressed payload and hash — the compressed stream may
  /// differ from the original since the exact compressor settings aren't
  /// reproduced, but it decompresses to the same bytes.
  void repack(Uint8List uncompressed) {
    final compressed = ZLibCodec(level: 6).encoder.convert(uncompressed);
    final hash = sha1.convert(uncompressed).toString();

    final b = blob;
    b['BinaryBlob'] = base64.encode(compressed);
    b['Hash'] = hash;
    b['DataLength'] = compressed.length;
    b['TotalLength'] = compressed.length;
    b['UncompressedLength'] = uncompressed.length;
    document['ProspectBlob'] = b;
  }

  /// Serializes the document back to JSON text (indented for readability;
  /// the game re-parses this as JSON so formatting is irrelevant to it).
  String encode() => const JsonEncoder.withIndent('\t').convert(document);

  /// Writes the document to [file].
  Future<void> write(File file) async {
    await file.writeAsString(encode());
  }
}
