import 'package:flutter/painting.dart';
import 'package:songbird_music_notation/src/layout/engraving_style.dart';
import 'package:songbird_music_notation/src/layout/layout_elements.dart';
import 'package:songbird_smufl/songbird_smufl.dart';

/// The style that draws the glyphs of [font] at their full size on a staff
/// whose lines are [staffSpace] apart.
TextStyle musicTextStyle(
  SmuflFont font, {
  required Color color,
  required double staffSpace,
}) => TextStyle(
  fontFamily: font.family,
  package: font.package,
  fontSize: SmuflFont.fontSizeForStaffSpace(staffSpace),
  height: 1,
  color: color,
);

/// The style that draws the words of [element] on a staff whose lines are
/// [staffSpace] apart.
TextStyle wordsTextStyle(
  TextElement element, {
  required NotationFonts fonts,
  required Color color,
  required double staffSpace,
}) => TextStyle(
  fontFamily: fonts.familyFor(element.role),
  fontSize: element.fontSize * staffSpace,
  height: 1,
  color: color,
  fontStyle: element.italic ? FontStyle.italic : FontStyle.normal,
  fontWeight: element.bold ? FontWeight.w600 : FontWeight.normal,
);
