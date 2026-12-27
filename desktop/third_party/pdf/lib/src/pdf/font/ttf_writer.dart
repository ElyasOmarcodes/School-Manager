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

import 'dart:math' as math;
import 'dart:typed_data';

import 'ttf_parser.dart';

/// Generate a TTF font copy with the minimal number of glyph to embed
/// into the PDF document
///
/// https://opentype.js.org/
/// https://github.com/HinTak/Font-Validator
class TtfWriter {
  /// Create a TrueType Writer object
  TtfWriter(this.ttf);

  /// Original TrueType file
  final TtfParser ttf;

  int _calcTableChecksum(ByteData table) {
    assert(table.lengthInBytes % 4 == 0);
    var sum = 0;
    for (var i = 0; i < table.lengthInBytes - 3; i += 4) {
      sum = (sum + table.getUint32(i)) & 0xffffffff;
    }
    return sum;
  }

  int _wordAlign(int offset, [int align = 4]) {
    return offset + ((align - (offset % align)) % align);
  }

  /// Write a font that holds only these glyphs, **at their original index**.
  ///
  /// Keeping the index costs a few empty entries and removes a whole class of
  /// errors: no renumbering, so no letter can take the place of another.
  Uint8List withGlyphs(Iterable<int> glyphs) {
    final tables = <String, Uint8List>{};
    final tablesLength = <String, int>{};

    final keep = <int, Uint8List>{};
    void add(int index) {
      if (keep.containsKey(index) || index >= ttf.glyphOffsets.length) {
        return;
      }
      final length = ttf.glyphSizes[index];
      if (length == 0) {
        keep[index] = Uint8List(0); // a space draws nothing
        return;
      }
      final glyph = ttf.readGlyph(index);
      keep[index] = Uint8List.sublistView(
        ttf.bytes,
        ttf.tableOffsets[TtfParser.glyf_table]! + ttf.glyphOffsets[index],
        ttf.tableOffsets[TtfParser.glyf_table]! +
            ttf.glyphOffsets[index] +
            length,
      );
      glyph.compounds.forEach(add);
    }

    add(0);
    glyphs.forEach(add);

    final count = ttf.glyphOffsets.length;
    var size = 0;
    for (final data in keep.values) {
      size += _wordAlign(data.lengthInBytes);
    }
    final glyf = Uint8List(math.max(4, size));
    final short = ttf.indexToLocFormat == 0;
    final locaLength = (count + 1) * (short ? 2 : 4);
    final locaBytes = Uint8List(_wordAlign(locaLength));
    final loca = locaBytes.buffer.asByteData();
    var offset = 0;
    for (var i = 0; i <= count; i++) {
      if (short) {
        loca.setUint16(i * 2, offset ~/ 2);
      } else {
        loca.setUint32(i * 4, offset);
      }
      final data = keep[i];
      if (data != null) {
        glyf.setAll(offset, data);
        offset += _wordAlign(data.lengthInBytes);
      }
    }
    tables[TtfParser.glyf_table] = glyf;
    tablesLength[TtfParser.glyf_table] = glyf.length;
    tables[TtfParser.loca_table] = locaBytes;
    tablesLength[TtfParser.loca_table] = locaLength;

    // Copy some tables from the original file
    for (final tn in {
      TtfParser.head_table,
      TtfParser.maxp_table,
      TtfParser.hhea_table,
      TtfParser.os_2_table,
      TtfParser.hmtx_table,
    }) {
      final start = ttf.tableOffsets[tn];
      if (start == null) {
        continue;
      }
      final len = ttf.tableSize[tn]!;
      final data = Uint8List.fromList(
        ttf.bytes.buffer.asUint8List(start, _wordAlign(len)),
      );
      tables[tn] = data;
      tablesLength[tn] = len;
    }

    tables[TtfParser.head_table]!.buffer.asByteData().setUint32(
      8,
      0,
    ); // checkSumAdjustment

    {
      // post Table
      final start = ttf.tableOffsets[TtfParser.post_table]!;
      const len = 32;
      final data = Uint8List.fromList(
        ttf.bytes.buffer.asUint8List(start, _wordAlign(len)),
      );
      data.buffer.asByteData().setUint32(0, 0x00030000); // Version 3.0 no names
      tables[TtfParser.post_table] = data;
      tablesLength[TtfParser.post_table] = len;
    }

    {
      // CMAP table
      const len = 40;
      final cmap = Uint8List(_wordAlign(len));
      final cmapData = cmap.buffer.asByteData();
      cmapData.setUint16(0, 0); // Table version number
      cmapData.setUint16(2, 1); // Number of encoding tables that follow.
      cmapData.setUint16(4, 3); // Platform ID
      cmapData.setUint16(6, 10); // Platform-specific encoding ID
      cmapData.setUint32(8, 12); // Offset from beginning of table
      cmapData.setUint16(12, 12); // Table format
      cmapData.setUint32(16, 28); // Table length
      cmapData.setUint32(20, 1); // Table language
      cmapData.setUint32(24, 1); // numGroups
      cmapData.setUint32(28, 32); // startCharCode
      cmapData.setUint32(32, 32); // endCharCode
      cmapData.setUint32(36, 0); // startGlyphID

      tables[TtfParser.cmap_table] = cmap;
      tablesLength[TtfParser.cmap_table] = len;
    }

    {
      // name table
      const len = 18;
      final nameBuf = Uint8List(_wordAlign(len));
      final nameData = nameBuf.buffer.asByteData();
      nameData.setUint16(0, 0); // Table version number 0
      nameData.setUint16(2, 0); // Count 0 -> no names
      nameData.setUint16(4, 6); // Storage Offset
      tables[TtfParser.name_table] = nameBuf;
      tablesLength[TtfParser.name_table] = len;
    }

    {
      final bytes = BytesBuilder();

      final numTables = tables.length;

      // Create the file header
      final start = ByteData(12 + numTables * 16);
      start.setUint32(0, 0x00010000);
      start.setUint16(4, numTables);
      var pot = numTables;
      while (pot & (pot - 1) != 0) {
        pot++;
      }
      start.setUint16(6, pot * 16);
      start.setUint16(8, math.log(pot).toInt());
      start.setUint16(10, pot * 16 - numTables * 16);

      // Create the table directory
      var count = 0;
      var offset = 12 + numTables * 16;
      var headOffset = 0;

      final tableKeys = [
        TtfParser.head_table,
        TtfParser.hhea_table,
        TtfParser.maxp_table,
        TtfParser.os_2_table,
        TtfParser.hmtx_table,
        TtfParser.cmap_table,
        TtfParser.loca_table,
        TtfParser.glyf_table,
        TtfParser.name_table,
        TtfParser.post_table,
      ];

      for (final name in tableKeys) {
        final data = tables[name]!;
        final runes = name.runes.toList();
        start.setUint8(12 + count * 16, runes[0]);
        start.setUint8(12 + count * 16 + 1, runes[1]);
        start.setUint8(12 + count * 16 + 2, runes[2]);
        start.setUint8(12 + count * 16 + 3, runes[3]);
        start.setUint32(
          12 + count * 16 + 4,
          _calcTableChecksum(data.buffer.asByteData()),
        ); // checkSum
        start.setUint32(12 + count * 16 + 8, offset); // offset
        start.setUint32(12 + count * 16 + 12, tablesLength[name]!); // length

        if (name == 'head') {
          headOffset = offset;
        }
        offset += data.lengthInBytes;
        count++;
      }
      bytes.add(start.buffer.asUint8List());

      for (final name in tableKeys) {
        final data = tables[name]!;
        bytes.add(data.buffer.asUint8List());
      }

      final output = bytes.toBytes();

      final crc = 0xB1B0AFBA - _calcTableChecksum(output.buffer.asByteData());
      output.buffer.asByteData().setUint32(
        headOffset + 8,
        crc & 0xffffffff,
      ); // checkSumAdjustment

      return output;
    }
  }
}
