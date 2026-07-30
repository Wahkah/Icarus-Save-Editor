import 'dart:typed_data';

import 'ue_reader.dart';

/// Replaces a byte range inside a single UE4 property stream and repairs the
/// size bookkeeping around it.
///
/// Structural edits change byte lengths, so every field that records a length
/// spanning the edit has to move by the same delta:
///
///  * the `Size` (int64) of every property whose value contains the edit,
///  * the shared element-header `Size` (int64) of every struct array whose
///    element bodies contain the edit,
///  * optionally an array's element `Count` (int32), when elements are added or
///    removed.
///
/// All of those fields sit in headers that *precede* their payload, so they are
/// always at offsets below the edit and are unaffected by the shift. That is
/// what makes this safe: bytes outside the edited range are copied verbatim.
///
/// Both invariants this relies on were measured on a real save by
/// `bin/verify_sizes.dart`: declared size equals the value span for all 68409
/// properties, and element-header size equals the element bodies for all 12704
/// struct arrays.
class StreamSplicer {
  final Uint8List data;
  final List<UeProperty> properties;

  StreamSplicer(this.data, this.properties);

  factory StreamSplicer.parse(Uint8List data) =>
      StreamSplicer(data, UeReader(data).readProperties());

  /// Replaces `[start, end)` with [replacement].
  ///
  /// When [countOffset] is given, that int32 is set to [newCount].
  /// [extraSizeOffsets] lets a caller adjust size fields this stream cannot see
  /// (for example a synthetic root array header read outside the tree).
  SpliceResult splice(
    int start,
    int end,
    Uint8List replacement, {
    int? countOffset,
    int? newCount,
    List<int> extraSizeOffsets = const [],
  }) {
    if (start < 0 || end < start || end > data.length) {
      throw ArgumentError('splice range $start..$end outside 0..${data.length}');
    }

    final delta = replacement.length - (end - start);

    final out = Uint8List(data.length + delta);
    out.setRange(0, start, data);
    out.setRange(start, start + replacement.length, replacement);
    out.setRange(start + replacement.length, out.length, data, end);

    final view = ByteData.sublistView(out);
    final adjusted = <int>[];

    if (delta != 0) {
      for (final prop in flattenProperties(properties)) {
        if (prop.valueStart <= start && prop.valueEnd >= end) {
          _requireBefore(prop.sizeOffset, start, 'size of ${prop.name}');
          view.setInt64(prop.sizeOffset, prop.declaredSize + delta, Endian.little);
          adjusted.add(prop.sizeOffset);
        }

        final value = prop.value;
        if (value is UeStructArray) {
          final bodiesEnd = value.elements.isEmpty
              ? value.elementsStart
              : value.elements.last.end;
          if (value.elementsStart <= start && bodiesEnd >= end) {
            _requireBefore(value.elementSizeOffset, start,
                'element size of ${prop.name}');
            view.setInt64(value.elementSizeOffset, value.elementSize + delta,
                Endian.little);
            adjusted.add(value.elementSizeOffset);
          }
        }
      }

      for (final offset in extraSizeOffsets) {
        _requireBefore(offset, start, 'external size field');
        final current = ByteData.sublistView(data).getInt64(offset, Endian.little);
        view.setInt64(offset, current + delta, Endian.little);
        adjusted.add(offset);
      }
    }

    if (countOffset != null && newCount != null) {
      _requireBefore(countOffset, start, 'element count');
      view.setInt32(countOffset, newCount, Endian.little);
    }

    return SpliceResult(out, delta, adjusted);
  }

  static void _requireBefore(int offset, int start, String what) {
    if (offset >= start) {
      throw StateError(
          'refusing to splice: $what at $offset is not before the edit at '
          '$start, so adjusting it would corrupt the stream');
    }
  }
}

class SpliceResult {
  /// The rewritten stream.
  final Uint8List data;

  /// Byte length change; negative when bytes were removed.
  final int delta;

  /// Offsets of the size fields that were adjusted.
  final List<int> adjustedSizeOffsets;

  const SpliceResult(this.data, this.delta, this.adjustedSizeOffsets);
}
