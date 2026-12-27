/// The size of a sheet of paper, in millimetres.
class PaperSize {
  const PaperSize({
    required this.width,
    required this.height,
  }) : assert(width > 0 && height > 0, 'paper has a width and a height');

  static const PaperSize a3 = PaperSize(width: 297, height: 420);
  static const PaperSize a4 = PaperSize(width: 210, height: 297);
  static const PaperSize letter = PaperSize(width: 215.9, height: 279.4);

  final double width;
  final double height;

  /// The same sheet turned on its side.
  PaperSize get turned => PaperSize(width: height, height: width);

  @override
  bool operator ==(Object other) =>
      other is PaperSize && other.width == width && other.height == height;

  @override
  int get hashCode => Object.hash(width, height);

  @override
  String toString() => 'PaperSize($width x $height mm)';
}
