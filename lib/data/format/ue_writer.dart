import 'dart:convert';
import 'dart:typed_data';

/// Builds UE4 tagged-property bytes in the layout Icarus uses.
///
/// Mirrors [UeReader]: `FString Name, FString Type, int64 Size, <metadata>,
/// uint8 HasGuid, <value>`, with no ArrayIndex field.
class UeWriter {
  final BytesBuilder _out = BytesBuilder();

  int get length => _out.length;

  Uint8List toBytes() => _out.toBytes();

  void writeByte(int value) => _out.addByte(value);

  void writeRaw(List<int> bytes) => _out.add(bytes);

  void writeInt32(int value) {
    final data = ByteData(4)..setInt32(0, value, Endian.little);
    _out.add(data.buffer.asUint8List());
  }

  void writeInt64(int value) {
    final data = ByteData(8)..setInt64(0, value, Endian.little);
    _out.add(data.buffer.asUint8List());
  }

  void writeFloat32(double value) {
    final data = ByteData(4)..setFloat32(0, value, Endian.little);
    _out.add(data.buffer.asUint8List());
  }

  /// Writes an FString the way UE does: length prefix including the null
  /// terminator, latin1 when every code unit fits in a byte, otherwise
  /// UTF-16LE with a negated length.
  void writeString(String value) {
    if (value.isEmpty) {
      writeInt32(0);
      return;
    }
    if (_isLatin1(value)) {
      writeInt32(value.length + 1);
      _out.add(latin1.encode(value));
      _out.addByte(0);
      return;
    }
    writeInt32(-(value.length + 1));
    for (final unit in value.codeUnits) {
      _out.addByte(unit & 0xFF);
      _out.addByte((unit >> 8) & 0xFF);
    }
    _out.addByte(0);
    _out.addByte(0);
  }

  /// Terminates a property list.
  void writeNone() => writeString('None');

  /// Writes a `StrProperty` or `NameProperty`.
  void writeStringProperty(String name, String value,
      {String type = 'StrProperty'}) {
    final payload = encodeString(value);
    writeString(name);
    writeString(type);
    writeInt64(payload.length);
    writeByte(0); // has-guid flag
    writeRaw(payload);
  }

  void writeIntProperty(String name, int value) {
    writeString(name);
    writeString('IntProperty');
    writeInt64(4);
    writeByte(0); // has-guid flag
    writeInt32(value);
  }

  void writeFloatProperty(String name, double value) {
    writeString(name);
    writeString('FloatProperty');
    writeInt64(4);
    writeByte(0); // has-guid flag
    writeFloat32(value);
  }

  /// A BoolProperty stores its value in the tag, so its payload size is zero.
  void writeBoolProperty(String name, bool value) {
    writeString(name);
    writeString('BoolProperty');
    writeInt64(0);
    writeByte(value ? 1 : 0);
    writeByte(0); // has-guid flag
  }

  static bool _isLatin1(String value) {
    for (final unit in value.codeUnits) {
      if (unit > 0xFF) return false;
    }
    return true;
  }

  /// Encodes just the FString bytes for [value], as used for a payload size.
  static Uint8List encodeString(String value) {
    final writer = UeWriter()..writeString(value);
    return writer.toBytes();
  }
}
