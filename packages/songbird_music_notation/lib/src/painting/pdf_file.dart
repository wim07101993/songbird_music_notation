import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// The objects of a PDF file, and the writing of them.
///
/// This is the container alone: which objects there are and what is in them
/// is up to whoever adds them.
class PdfFile {
  final List<Uint8List?> _objects = [];

  /// Takes a number for an object that is added later, with [define] or
  /// [defineStream], so that others can refer to it before then.
  int reserve() {
    _objects.add(null);
    return _objects.length;
  }

  void define(int number, String content) =>
      _objects[number - 1] = latin1.encode(content);

  int add(String content) {
    final number = reserve();
    define(number, content);
    return number;
  }

  /// Adds [bytes], compressed, with [entries] in the dictionary before them.
  int addStream(List<int> bytes, {String entries = ''}) {
    final number = reserve();
    final packed = const ZLibEncoder().encodeBytes(bytes);
    _objects[number - 1] =
        (BytesBuilder()
              ..add(
                latin1.encode(
                  '<< $entries /Filter /FlateDecode '
                  '/Length ${packed.length} >>\nstream\n',
                ),
              )
              ..add(packed)
              ..add(latin1.encode('\nendstream')))
            .takeBytes();
    return number;
  }

  /// The whole file, opening with the object numbered [catalog].
  Uint8List write({required int catalog, required int info}) {
    final out = BytesBuilder()
      ..add(latin1.encode('%PDF-1.7\n'))
      // Four bytes over 127, which tell whatever carries the file that it is
      // not text.
      ..add(const [0x25, 0xE2, 0xE3, 0xCF, 0xD3, 0x0A]);
    final offsets = <int>[];
    for (final (index, object) in _objects.indexed) {
      if (object == null) {
        throw StateError('object ${index + 1} was reserved and never defined');
      }
      offsets.add(out.length);
      out
        ..add(latin1.encode('${index + 1} 0 obj\n'))
        ..add(object)
        ..add(latin1.encode('\nendobj\n'));
    }
    final table = out.length;
    final trailer = StringBuffer(
      'xref\n0 ${_objects.length + 1}\n0000000000 65535 f \n',
    );
    for (final offset in offsets) {
      trailer.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
    }
    trailer.write(
      'trailer\n<< /Size ${_objects.length + 1} /Root $catalog 0 R '
      '/Info $info 0 R >>\nstartxref\n$table\n%%EOF\n',
    );
    out.add(latin1.encode(trailer.toString()));
    return out.takeBytes();
  }

  /// [text] as a string in a dictionary, in whatever script it is.
  static String textString(String text) {
    final hex = StringBuffer('<FEFF');
    for (final unit in text.codeUnits) {
      hex.write(unit.toRadixString(16).padLeft(4, '0'));
    }
    return '$hex>';
  }

  /// [value] as the format writes numbers, which have no exponent.
  static String number(double value) {
    final text = value.toStringAsFixed(4);
    var end = text.length;
    while (text[end - 1] == '0') {
      end--;
    }
    if (text[end - 1] == '.') end--;
    final short = text.substring(0, end);
    return short == '-0' ? '0' : short;
  }
}
