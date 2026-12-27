import 'dart:typed_data';

/// The outlines of an OpenType font, as a PDF takes them in: its `CFF ` table,
/// and which glyph of it each character is.
///
/// Only fonts with PostScript outlines have that table, which is what SMuFL
/// fonts are published with. Anything else is refused by [parse].
class OpenTypeOutlines {
  OpenTypeOutlines._(
    this._cff,
    this._glyphOfCharacter,
    this.unitsPerEm,
    this.boundingBox,
  );

  /// Reads the font file in [data], or gives null when it is not a font this
  /// can read the outlines of.
  static OpenTypeOutlines? parse(ByteData data) {
    try {
      if (data.getUint32(0) != 0x4F54544F /* OTTO */ ) return null;
      final tables = <int, ByteData>{};
      for (var i = 0; i < data.getUint16(4); i++) {
        final record = 12 + 16 * i;
        tables[data.getUint32(record)] = ByteData.sublistView(
          data,
          data.getUint32(record + 8),
          data.getUint32(record + 8) + data.getUint32(record + 12),
        );
      }
      final cff = tables[0x43464620 /* CFF  */];
      final cmap = tables[0x636D6170 /* cmap */];
      final head = tables[0x68656164 /* head */];
      if (cff == null || cmap == null || head == null) return null;
      final glyphs = _readCharacterMap(cmap);
      if (glyphs == null) return null;
      return OpenTypeOutlines._(
        Uint8List.sublistView(cff),
        glyphs,
        head.getUint16(18),
        [for (var i = 0; i < 4; i++) head.getInt16(36 + 2 * i)],
      );
    } on Object {
      // Cut short, or no font at all.
      return null;
    }
  }

  final Uint8List _cff;
  final Map<int, int> _glyphOfCharacter;
  final int unitsPerEm;

  /// Left, bottom, right and top of all the glyphs together, in font units.
  final List<int> boundingBox;

  /// The number of the glyph for [character], or null when there is none.
  int? glyphOf(int character) => _glyphOfCharacter[character];

  /// The `CFF ` table with every outline emptied that is not in [glyphs].
  ///
  /// The outlines are overwritten and not taken out, so that nothing in the
  /// table moves and no offset in it has to be written anew. A run of one
  /// value compresses to next to nothing, which is all that is asked: of the
  /// thousands of signs in a music font a score has a few dozen.
  Uint8List cffWithOnly(Set<int> glyphs) {
    final cff = Uint8List.fromList(_cff);
    final data = ByteData.sublistView(cff);
    final names = _CffIndex(data, data.getUint8(2));
    final topDicts = _CffIndex(data, names.end);
    final (top, topEnd) = topDicts.rangeOf(0);
    final charStrings = _offsetOfCharStrings(data, top, topEnd);
    if (charStrings == null) return cff;
    final outlines = _CffIndex(data, charStrings);
    for (var glyph = 1; glyph < outlines.count; glyph++) {
      if (glyphs.contains(glyph)) continue;
      final (start, end) = outlines.rangeOf(glyph);
      cff.fillRange(start, end, 14 /* endchar */);
    }
    return cff;
  }

  static Map<int, int>? _readCharacterMap(ByteData cmap) {
    final offsets = [
      for (var i = 0; i < cmap.getUint16(2); i++) cmap.getUint32(8 + 8 * i),
    ];
    // Format 12 has every character of Unicode and format 4 the first plane
    // of it, so the one is taken before the other.
    for (final offset in offsets) {
      if (cmap.getUint16(offset) != 12) continue;
      final glyphs = <int, int>{};
      for (var i = 0; i < cmap.getUint32(offset + 12); i++) {
        final group = offset + 16 + 12 * i;
        final first = cmap.getUint32(group);
        final last = cmap.getUint32(group + 4);
        for (var c = first; c <= last && c <= 0x10FFFF; c++) {
          glyphs[c] = cmap.getUint32(group + 8) + c - first;
        }
      }
      return glyphs;
    }
    for (final offset in offsets) {
      if (cmap.getUint16(offset) != 4) continue;
      final glyphs = <int, int>{};
      final doubledCount = cmap.getUint16(offset + 6);
      final ends = offset + 14;
      final starts = ends + doubledCount + 2;
      final deltas = starts + doubledCount;
      final ranges = deltas + doubledCount;
      for (var i = 0; i < doubledCount; i += 2) {
        final start = cmap.getUint16(starts + i);
        final range = cmap.getUint16(ranges + i);
        for (var c = start; c <= cmap.getUint16(ends + i); c++) {
          if (c == 0xFFFF) break;
          var glyph = c;
          if (range != 0) {
            glyph = cmap.getUint16(ranges + i + range + 2 * (c - start));
            if (glyph == 0) continue;
          }
          glyph = (glyph + cmap.getUint16(deltas + i)) & 0xFFFF;
          if (glyph != 0) glyphs[c] = glyph;
        }
      }
      return glyphs;
    }
    return null;
  }

  /// Reads through the dictionary between [start] and [end] to the operator
  /// that says where the outlines are.
  static int? _offsetOfCharStrings(ByteData data, int start, int end) {
    var operand = 0;
    var at = start;
    while (at < end) {
      final byte = data.getUint8(at++);
      if (byte == 17) return operand;
      if (byte == 12) {
        at++;
      } else if (byte == 28) {
        operand = data.getInt16(at);
        at += 2;
      } else if (byte == 29) {
        operand = data.getInt32(at);
        at += 4;
      } else if (byte == 30) {
        // A real number, two digits to the byte up to one that says it ends.
        while (true) {
          final digits = data.getUint8(at++);
          if (digits & 0xF == 0xF || digits >> 4 == 0xF) break;
        }
      } else if (byte >= 32 && byte <= 246) {
        operand = byte - 139;
      } else if (byte >= 247 && byte <= 250) {
        operand = (byte - 247) * 256 + data.getUint8(at++) + 108;
      } else if (byte >= 251 && byte <= 254) {
        operand = -(byte - 251) * 256 - data.getUint8(at++) - 108;
      }
    }
    return null;
  }
}

/// A numbered list of blocks of bytes, as the CFF format stores them.
class _CffIndex {
  _CffIndex(
    this._data,
    this._start,
  ) : count = _data.getUint16(_start);

  final ByteData _data;
  final int _start;
  final int count;

  int get _offsetSize => _data.getUint8(_start + 2);

  int _boundary(int index) {
    var offset = 0;
    for (var i = 0; i < _offsetSize; i++) {
      offset =
          offset << 8 | _data.getUint8(_start + 3 + index * _offsetSize + i);
    }
    // Counted from the byte before the first block.
    return _start + 2 + (count + 1) * _offsetSize + offset;
  }

  (int, int) rangeOf(int index) => (_boundary(index), _boundary(index + 1));

  int get end => count == 0 ? _start + 2 : _boundary(count);
}
