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

import '../document.dart';
import 'object_stream.dart';

/// Unicode character map object
class PdfUnicodeCmap extends PdfObjectStream {
  /// Create a Unicode character map object
  PdfUnicodeCmap(PdfDocument pdfDocument, this.protect) : super(pdfDocument);

  /// The glyphs the document draws, and the text each one stands for
  final glyphs = <int, String>{0: ''};

  /// Records that a glyph is drawn. The first text wins: a map has room for
  /// one only.
  void use(int glyph, String text) {
    final known = glyphs[glyph];
    if (known == null || known.isEmpty) {
      glyphs[glyph] = text;
    }
  }

  /// Protects the text from being "seen" by the PDF reader.
  final bool protect;

  @override
  void prepare() {
    buf.putString(
      '/CIDInit/ProcSet\nfindresource begin\n'
      '12 dict begin\n'
      'begincmap\n'
      '/CIDSystemInfo<<\n'
      '/Registry (Adobe)\n'
      '/Ordering (UCS)\n'
      '/Supplement 0\n'
      '>> def\n'
      '/CMapName/Adobe-Identity-UCS def\n'
      '/CMapType 2 def\n'
      '1 begincodespacerange\n'
      '<0000> <FFFF>\n'
      'endcodespacerange\n',
    );

    String hex(int v) => v.toRadixString(16).toUpperCase().padLeft(4, '0');
    final entries = [
      for (final e in glyphs.entries)
        if (e.value.isNotEmpty) (e.key, protect ? ' ' : e.value),
    ]..sort((a, b) => a.$1.compareTo(b.$1));

    // The format allows 100 entries in one block.
    for (var i = 0; i < entries.length; i += 100) {
      final block = entries.skip(i).take(100);
      buf.putString('${block.length} beginbfchar\n');
      for (final (glyph, text) in block) {
        buf.putString('<${hex(glyph)}> <${text.codeUnits.map(hex).join()}>\n');
      }
      buf.putString('endbfchar\n');
    }

    buf.putString(
      'endcmap\n'
      'CMapName currentdict /CMap defineresource pop\n'
      'end\n'
      'end',
    );
    super.prepare();
  }
}
