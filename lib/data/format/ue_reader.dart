import 'dart:convert';
import 'dart:typed_data';

/// Reader for Icarus' UE4 tagged-property serialization.
///
/// Icarus writes properties as:
/// ```
///   FString Name, FString Type, int64 Size, <type metadata>, uint8 HasGuid, <value>
/// ```
/// Note there is **no ArrayIndex field**, unlike standard UE4 `.sav` (GVAS) files.
/// A property list is terminated by a property named `None`.
///
/// Every property records the byte span of its value plus the offset of its
/// `Size` field, so a structural edit can be spliced in and the enclosing size
/// fields adjusted by the delta instead of re-serializing the whole tree.
class UeReader {
  final Uint8List buf;
  final ByteData _data;
  final int end;
  int offset;

  UeReader(this.buf, {this.offset = 0, int? end})
      : _data = ByteData.sublistView(buf),
        end = end ?? buf.length;

  bool get atEnd => offset >= end;

  int readInt16() {
    final v = _data.getInt16(offset, Endian.little);
    offset += 2;
    return v;
  }

  int readInt32() {
    final v = _data.getInt32(offset, Endian.little);
    offset += 4;
    return v;
  }

  int readUint32() {
    final v = _data.getUint32(offset, Endian.little);
    offset += 4;
    return v;
  }

  int readInt64() {
    final v = _data.getInt64(offset, Endian.little);
    offset += 8;
    return v;
  }

  double readFloat32() {
    final v = _data.getFloat32(offset, Endian.little);
    offset += 4;
    return v;
  }

  double readFloat64() {
    final v = _data.getFloat64(offset, Endian.little);
    offset += 8;
    return v;
  }

  int readByte() => buf[offset++];

  Uint8List readRaw(int length) {
    final v = Uint8List.sublistView(buf, offset, offset + length);
    offset += length;
    return v;
  }

  /// Reads an FString: int32 length prefix, then bytes including a null
  /// terminator. A negative length means UTF-16LE.
  String readString() {
    final length = readInt32();
    if (length == 0) return '';
    if (length > 0) {
      final s = latin1.decode(buf.sublist(offset, offset + length - 1));
      offset += length;
      return s;
    }
    final count = -length;
    final bytes = buf.sublist(offset, offset + count * 2 - 2);
    offset += count * 2;
    final codes = <int>[];
    for (var i = 0; i + 1 < bytes.length; i += 2) {
      codes.add(bytes[i] | (bytes[i + 1] << 8));
    }
    return String.fromCharCodes(codes);
  }

  /// Reads properties until the terminating `None`.
  List<UeProperty> readProperties() {
    final props = <UeProperty>[];
    while (!atEnd) {
      final tagStart = offset;
      final name = readString();
      if (name.isEmpty || name == 'None') break;
      final type = readString();
      final sizeOffset = offset;
      final size = readInt64();
      props.add(_readValue(name, type, size, tagStart, sizeOffset));
    }
    return props;
  }

  UeProperty _readValue(
      String name, String type, int size, int tagStart, int sizeOffset) {
    switch (type) {
      case 'BoolProperty':
        // The value lives in the tag; the payload is empty (Size == 0).
        final value = readByte() != 0;
        readByte(); // has-guid flag
        return _prop(name, type, value, tagStart, sizeOffset, size,
            offset, offset);

      case 'ByteProperty':
      case 'EnumProperty':
        final enumName = readString();
        readByte(); // has-guid flag
        final valueStart = offset;
        final Object value =
            (type == 'ByteProperty' && size == 1) ? readByte() : readString();
        return _prop(name, type, value, tagStart, sizeOffset, size, valueStart,
            offset,
            enumName: enumName);

      case 'StructProperty':
        final structType = readString();
        final guid = readRaw(16);
        readByte(); // has-guid flag
        final valueStart = offset;
        final nativeSize = _nativeStructSizes[structType];
        if (nativeSize != null) {
          final raw = readRaw(nativeSize);
          return _prop(
              name,
              type,
              UeNativeStruct(structType, raw),
              tagStart,
              sizeOffset,
              size,
              valueStart,
              offset,
              structType: structType,
              structGuid: guid);
        }
        final body = readProperties();
        return _prop(name, type, UeStruct(structType, body), tagStart,
            sizeOffset, size, valueStart, offset,
            structType: structType, structGuid: guid);

      case 'ArrayProperty':
        return _readArray(name, type, size, tagStart, sizeOffset);

      case 'TextProperty':
        // FText has a versioned history format we don't need to interpret.
        // The tag's size covers the whole payload, so preserve it verbatim.
        readByte(); // has-guid flag
        final valueStart = offset;
        return _prop(name, type, readRaw(size), tagStart, sizeOffset, size,
            valueStart, offset);

      case 'MapProperty':
        final keyType = readString();
        final valueType = readString();
        readByte(); // has-guid flag
        final valueStart = offset;
        readInt32(); // entries-to-remove count
        final count = readInt32();
        final entries = <MapEntry<Object?, Object?>>[];
        for (var i = 0; i < count; i++) {
          final key = _readBareValue(keyType);
          final value = _readBareValue(valueType);
          entries.add(MapEntry(key, value));
        }
        return _prop(name, type, UeMap(keyType, valueType, entries), tagStart,
            sizeOffset, size, valueStart, offset);

      default:
        readByte(); // has-guid flag
        final valueStart = offset;
        final value = _readScalar(type);
        return _prop(name, type, value, tagStart, sizeOffset, size, valueStart,
            offset);
    }
  }

  UeProperty _readArray(
      String name, String type, int size, int tagStart, int sizeOffset) {
    final inner = readString();
    readByte(); // has-guid flag
    final valueStart = offset;
    final countOffset = offset;
    final count = readInt32();

    if (inner == 'StructProperty') {
      final elementName = readString();
      final elementType = readString();
      final elementSizeOffset = offset;
      final elementSize = readInt64();
      final structType = readString();
      final structGuid = readRaw(16);
      readByte(); // has-guid flag
      final elementsStart = offset;

      final elements = <UeElement>[];
      for (var i = 0; i < count; i++) {
        final start = offset;
        final props = readProperties();
        elements.add(UeElement(props, start, offset));
      }

      final array = UeStructArray(
        structType: structType,
        structGuid: structGuid,
        elementName: elementName,
        elementType: elementType,
        elementSize: elementSize,
        elementSizeOffset: elementSizeOffset,
        elementsStart: elementsStart,
        elements: elements,
      );
      return _prop(name, type, array, tagStart, sizeOffset, size, valueStart,
          offset,
          innerType: inner, countOffset: countOffset, count: count);
    }

    if (inner == 'ByteProperty') {
      // Raw byte payload. For recorder components this is itself a nested
      // property stream, so keep the offset for patching and splicing.
      final dataStart = offset;
      final data = readRaw(count);
      return _prop(name, type, UeByteArray(data, dataStart), tagStart,
          sizeOffset, size, valueStart, offset,
          innerType: inner, countOffset: countOffset, count: count);
    }

    final values = <Object?>[];
    for (var i = 0; i < count; i++) {
      values.add(_readBareValue(inner));
    }
    return _prop(name, type, values, tagStart, sizeOffset, size, valueStart,
        offset,
        innerType: inner, countOffset: countOffset, count: count);
  }

  UeProperty _prop(
    String name,
    String type,
    Object? value,
    int tagStart,
    int sizeOffset,
    int declaredSize,
    int valueStart,
    int valueEnd, {
    String? enumName,
    String? structType,
    Uint8List? structGuid,
    String? innerType,
    int? countOffset,
    int? count,
  }) {
    return UeProperty(
      name,
      type,
      value,
      tagStart: tagStart,
      sizeOffset: sizeOffset,
      declaredSize: declaredSize,
      valueStart: valueStart,
      valueEnd: valueEnd,
      enumName: enumName,
      structType: structType,
      structGuid: structGuid,
      innerType: innerType,
      countOffset: countOffset,
      count: count,
    );
  }

  Object? _readBareValue(String type) {
    if (type == 'StructProperty') return readProperties();
    if (type == 'BoolProperty') return readByte() != 0;
    if (type == 'ByteProperty') return readByte();
    return _readScalar(type);
  }

  Object? _readScalar(String type) {
    switch (type) {
      case 'IntProperty':
      case 'Int32Property':
        return readInt32();
      case 'UInt32Property':
        return readUint32();
      case 'Int64Property':
        return readInt64();
      case 'Int16Property':
        return readInt16();
      case 'FloatProperty':
        return readFloat32();
      case 'DoubleProperty':
        return readFloat64();
      case 'StrProperty':
      case 'NameProperty':
        return readString();
      default:
        throw UeParseException('unsupported property type "$type" at $offset');
    }
  }

  /// Native structs are serialized as raw bytes rather than property lists.
  static const Map<String, int> _nativeStructSizes = {
    'Guid': 16,
    'Vector': 12,
    'Vector2D': 8,
    'Vector4': 16,
    'Rotator': 12,
    'Quat': 16,
    'Color': 4,
    'LinearColor': 16,
    'DateTime': 8,
    'Timespan': 8,
    'IntPoint': 8,
  };
}

class UeParseException implements Exception {
  final String message;
  const UeParseException(this.message);

  @override
  String toString() => 'UeParseException: $message';
}

/// A single tagged property, including where it lives in the buffer.
class UeProperty {
  final String name;
  final String type;
  final Object? value;

  /// Start of the property tag (its name length prefix).
  final int tagStart;

  /// Offset of the int64 `Size` field.
  final int sizeOffset;

  /// The `Size` value as stored in the file.
  final int declaredSize;

  /// Byte span of the value payload. For a well-formed property,
  /// `valueEnd - valueStart == declaredSize`.
  final int valueStart;
  final int valueEnd;

  final String? enumName;
  final String? structType;
  final Uint8List? structGuid;
  final String? innerType;

  /// Arrays: offset of the int32 element count, and its value.
  final int? countOffset;
  final int? count;

  const UeProperty(
    this.name,
    this.type,
    this.value, {
    required this.tagStart,
    required this.sizeOffset,
    required this.declaredSize,
    required this.valueStart,
    required this.valueEnd,
    this.enumName,
    this.structType,
    this.structGuid,
    this.innerType,
    this.countOffset,
    this.count,
  });

  /// Offset of the value bytes, for scalars. Patching a fixed-width scalar here
  /// keeps the byte length identical, so no size fields need adjusting.
  int get valueOffset => valueStart;

  /// True when the declared size matches the bytes actually consumed.
  bool get sizeIsConsistent => valueEnd - valueStart == declaredSize;

  @override
  String toString() => '$name ($type) = $value';
}

/// A struct serialized as a nested property list.
class UeStruct {
  final String structType;
  final List<UeProperty> properties;

  const UeStruct(this.structType, this.properties);

  UeProperty? operator [](String name) => findProperty(properties, name);
}

/// A struct serialized as raw bytes (Vector, Guid, ...).
class UeNativeStruct {
  final String structType;
  final Uint8List raw;

  const UeNativeStruct(this.structType, this.raw);
}

/// One element of a struct array, with its byte span.
class UeElement {
  final List<UeProperty> properties;
  final int start;
  final int end;

  const UeElement(this.properties, this.start, this.end);

  UeProperty? operator [](String name) => findProperty(properties, name);
}

/// An array of structs, each a property list. The element header is shared by
/// all elements and is present even when the array is empty.
class UeStructArray {
  final String structType;
  final Uint8List structGuid;
  final String elementName;
  final String elementType;
  final int elementSize;
  final int elementSizeOffset;

  /// Offset where the first element body starts (after the shared header).
  final int elementsStart;

  final List<UeElement> elements;

  const UeStructArray({
    required this.structType,
    required this.structGuid,
    required this.elementName,
    required this.elementType,
    required this.elementSize,
    required this.elementSizeOffset,
    required this.elementsStart,
    required this.elements,
  });
}

/// A raw byte array; [offset] is where its bytes start in the source buffer.
class UeByteArray {
  final Uint8List data;
  final int offset;

  const UeByteArray(this.data, this.offset);
}

class UeMap {
  final String keyType;
  final String valueType;
  final List<MapEntry<Object?, Object?>> entries;

  const UeMap(this.keyType, this.valueType, this.entries);
}

/// Looks up a property by name in a property list.
UeProperty? findProperty(List<UeProperty> props, String name) {
  for (final p in props) {
    if (p.name == name) return p;
  }
  return null;
}

/// Every property in [props], including those nested in structs and arrays.
List<UeProperty> flattenProperties(List<UeProperty> props) {
  final out = <UeProperty>[];
  void walk(List<UeProperty> list) {
    for (final prop in list) {
      out.add(prop);
      final value = prop.value;
      if (value is UeStruct) {
        walk(value.properties);
      } else if (value is UeStructArray) {
        for (final element in value.elements) {
          walk(element.properties);
        }
      }
    }
  }

  walk(props);
  return out;
}
