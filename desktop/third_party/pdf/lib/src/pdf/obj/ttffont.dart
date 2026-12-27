/*
 * Copyright (C) 2017, David PHAM-VAN <dev.nfet.net@gmail.com>
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

import 'dart:convert';
import 'dart:typed_data';

import '../document.dart';
import '../font/font_metrics.dart';
import '../font/shaping.dart';
import '../font/ttf_parser.dart';
import '../font/ttf_writer.dart';
import '../format/array.dart';
import '../format/dict.dart';
import '../format/name.dart';
import '../format/num.dart';
import '../format/stream.dart';
import '../format/string.dart';
import 'font.dart';
import 'font_descriptor.dart';
import 'object.dart';
import 'object_stream.dart';
import 'unicode_cmap.dart';

class PdfTtfFont extends PdfFont {
  /// Constructs a [PdfTtfFont]
  PdfTtfFont(PdfDocument pdfDocument, ByteData bytes, {bool protect = false})
    : font = TtfParser(bytes),
      super.create(pdfDocument, subtype: '/TrueType') {
    file = PdfObjectStream(pdfDocument, isBinary: true);
    unicodeCMap = PdfUnicodeCmap(pdfDocument, protect);
    descriptor = PdfFontDescriptor(this, file);
    widthsObject = PdfObject<PdfArray>(pdfDocument, params: PdfArray());
  }

  @override
  String get subtype => font.unicode ? '/Type0' : super.subtype;

  late PdfUnicodeCmap unicodeCMap;

  late PdfFontDescriptor descriptor;

  late PdfObjectStream file;

  late PdfObject<PdfArray> widthsObject;

  final TtfParser font;

  /// Lays text out with the font's own GSUB/GPOS tables
  late final PdfTextShaper shaper = PdfTextShaper.of(font);

  @override
  String get fontName => font.fontName;

  @override
  double get ascent => font.ascent.toDouble() / font.unitsPerEm;

  @override
  double get descent => font.descent.toDouble() / font.unitsPerEm;

  @override
  int get unitsPerEm => font.unitsPerEm;

  @override
  PdfFontMetrics glyphMetrics(int charCode) {
    final g = font.charToGlyphIndexMap[charCode];

    if (g == null) {
      return PdfFontMetrics.zero;
    }

    return font.glyphInfoMap[g] ?? PdfFontMetrics.zero;
  }

  void _buildTrueType(PdfDict params) {
    int charMin;
    int charMax;

    file.buf.putBytes(font.bytes.buffer.asUint8List());
    file.params['/Length1'] = PdfNum(font.bytes.lengthInBytes);

    params['/BaseFont'] = PdfName('/$fontName');
    params['/FontDescriptor'] = descriptor.ref();
    charMin = 32;
    charMax = 255;
    for (var i = charMin; i <= charMax; i++) {
      widthsObject.params.add(
        PdfNum((glyphMetrics(i).advanceWidth * 1000.0).toInt()),
      );
    }
    params['/FirstChar'] = PdfNum(charMin);
    params['/LastChar'] = PdfNum(charMax);
    params['/Widths'] = widthsObject.ref();
  }

  void _buildType0(PdfDict params) {
    // The code of a glyph in the document is its index in the font: two
    // letters may share a glyph and can never be mixed up.
    final used = unicodeCMap.glyphs.keys.toList()..sort();
    final data = TtfWriter(font).withGlyphs(used);
    file.buf.putBytes(data);
    file.params['/Length1'] = PdfNum(data.length);

    final descendantFont = PdfDict.values({
      '/Type': const PdfName('/Font'),
      '/BaseFont': PdfName('/$fontName'),
      '/FontFile2': file.ref(),
      '/FontDescriptor': descriptor.ref(),
      '/W': widthsObject.ref(),
      '/CIDToGIDMap': const PdfName('/Identity'),
      '/DW': const PdfNum(1000),
      '/Subtype': const PdfName('/CIDFontType2'),
      '/CIDSystemInfo': PdfDict.values({
        '/Supplement': const PdfNum(0),
        '/Registry': PdfString.fromString('Adobe'),
        '/Ordering': PdfString.fromString('Identity-H'),
      }),
    });

    params['/BaseFont'] = PdfName('/$fontName');
    params['/Encoding'] = const PdfName('/Identity-H');
    params['/DescendantFonts'] = PdfArray([descendantFont]);
    params['/ToUnicode'] = unicodeCMap.ref();

    for (final glyph in used) {
      widthsObject.params
        ..add(PdfNum(glyph))
        ..add(PdfArray([PdfNum(declaredWidth(glyph))]));
    }
  }

  /// The advance the document declares for a glyph, in thousandths of an em
  double declaredWidth(int glyph) =>
      ((font.glyphInfoMap[glyph]?.advanceWidth ?? 0) * 100000).round() / 100;

  @override
  void prepare() {
    super.prepare();

    if (font.unicode) {
      _buildType0(params);
    } else {
      _buildTrueType(params);
    }
  }

  @override
  void putText(PdfStream stream, String text) {
    if (!font.unicode) {
      super.putText(stream, text);
      return;
    }

    putShaped(stream, shaper.shape(text), 1);
  }

  /// Writes the inside of a `TJ` array. [size] scales the vertical offsets,
  /// which need a text rise and so close and reopen the array.
  void putShaped(PdfStream stream, PdfShapedText text, double size) {
    String n(double v) =>
        v.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
    var pen = 0.0; // where the glyph has to be, in thousandths
    var viewer = 0.0; // where the reader will put it
    var rise = 0.0;
    var open = false;

    void close() {
      if (open) {
        stream.putByte(0x3e);
        open = false;
      }
    }

    for (final g in text.glyphs) {
      if ((g.dy - rise).abs() > 0.0005) {
        close();
        stream.putString(']TJ ${n(g.dy * size)} Ts [');
        rise = g.dy;
      }
      final shift = pen + g.dx * 1000 - viewer;
      if (shift.abs() > 0.05) {
        close();
        stream.putString(n(-shift));
        viewer += shift;
      }
      if (!open) {
        stream.putByte(0x3c);
        open = true;
      }
      unicodeCMap.use(g.glyphId, g.source);
      stream.putBytes(
        latin1.encode(g.glyphId.toRadixString(16).padLeft(4, '0')),
      );
      viewer += declaredWidth(g.glyphId);
      pen += g.advance * 1000;
    }
    close();
    if (rise != 0) {
      stream.putString(']TJ 0 Ts [');
    }
  }

  @override
  PdfFontMetrics stringMetrics(String s, {double letterSpacing = 0}) {
    if (s.isEmpty || !font.unicode) {
      return super.stringMetrics(s, letterSpacing: letterSpacing);
    }
    return spaced(shaper.shape(s), letterSpacing);
  }

  /// Metrics of a shaped text drawn with extra space between its glyphs
  PdfFontMetrics spaced(PdfShapedText text, double letterSpacing) {
    final m = text.metrics;
    if (letterSpacing == 0 || text.glyphs.length < 2) {
      return m;
    }
    final extra = letterSpacing * (text.glyphs.length - 1);
    return m.copyWith(
      right: m.right + extra,
      advanceWidth: m.advanceWidth + extra,
    );
  }

  @override
  bool isRuneSupported(int charCode) {
    return font.charToGlyphIndexMap.containsKey(charCode);
  }
}
