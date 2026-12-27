// School Manager: real OpenType shaping (GSUB/GPOS) and UAX #9 bidi.
//
// Upstream `pdf` replaces each Arabic letter with its Unicode presentation
// form. That cannot spell Pashto: ټ ځ څ ښ ګ ڼ ړ ږ ۍ have no presentation
// forms, two letters that share one glyph collided in the font subset, and
// mark/kerning tables were never read. Here the font's own layout tables are
// executed (package `payv`, checked glyph by glyph against HarfBuzz), and the
// glyph ids they produce go straight into the document.

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:payv/payv.dart' as ot;

import 'font_metrics.dart';
import 'ttf_parser.dart';

/// One positioned glyph; distances are in ems.
@immutable
class PdfShapedGlyph {
  /// Creates a positioned glyph
  const PdfShapedGlyph({
    required this.glyphId,
    required this.advance,
    required this.dx,
    required this.dy,
    required this.source,
  });

  /// Index in the original font
  final int glyphId;

  /// How far the pen moves
  final double advance;

  /// Offset of the glyph from the pen
  final double dx;

  /// Offset of the glyph from the baseline
  final double dy;

  /// The text this glyph stands for (empty for the 2nd+ glyph of a cluster)
  final String source;
}

/// A piece of text, shaped, in visual (left to right) order.
@immutable
class PdfShapedText {
  /// Creates a shaped text
  const PdfShapedText(this.glyphs, this.metrics);

  /// Glyphs from left to right
  final List<PdfShapedGlyph> glyphs;

  /// Size of the whole piece, in ems
  final PdfFontMetrics metrics;
}

/// The mirror images `payv` leaves alone (it mirrors brackets only).
const _mirror = {
  0x00AB: 0x00BB, 0x00BB: 0x00AB, // « »
  0x2039: 0x203A, 0x203A: 0x2039, // ‹ ›
  0x003C: 0x003E, 0x003E: 0x003C, // < >
  0x2264: 0x2265, 0x2265: 0x2264, // ≤ ≥
};

/// Arabic signs that are "format characters" to Unicode but do take space:
/// the number signs and ۝.
bool _isVisibleSign(int c) => (c >= 0x0600 && c <= 0x0605) || c == 0x06DD;

/// Characters that act on their neighbours and never draw anything.
bool isInvisibleRune(int c) =>
    (c >= 0x200B && c <= 0x200F) ||
    (c >= 0x202A && c <= 0x202E) ||
    (c >= 0x2060 && c <= 0x2069) ||
    c == 0xFEFF ||
    c == 0x061C ||
    c == 0x00AD;

final _arabic = ot.Tag.parse('arab');

final _cursive = RegExp(
  '[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFE]',
);

/// Letters of these scripts join; adding space between them tears words apart.
bool isCursiveText(String text) => _cursive.hasMatch(text);

/// The bidi level of every UTF-16 unit of [text].
List<int> bidiLevels(String text, {required bool rtl}) {
  final base = rtl ? 1 : 0;
  if (text.isEmpty) {
    return const <int>[];
  }
  final runes = text.runes.toList();
  final levels = ot.Bidi.resolve(runes, paragraphLevel: base).levels;
  if (runes.length == text.length) {
    return levels;
  }
  final out = <int>[];
  for (var i = 0; i < runes.length; i++) {
    out.add(levels[i]);
    if (runes[i] > 0xFFFF) {
      out.add(levels[i]);
    }
  }
  return out;
}

/// Rule L2 of UAX #9: the visual (left to right) order of items whose levels
/// are given in logical order.
List<int> visualOrder(List<int> levels) {
  final order = [for (var i = 0; i < levels.length; i++) i];
  if (levels.isEmpty) {
    return order;
  }
  final highest = levels.reduce(math.max);
  var lowestOdd = highest + 1;
  for (final l in levels) {
    if (l.isOdd && l < lowestOdd) {
      lowestOdd = l;
    }
  }
  for (var level = highest; level >= lowestOdd; level--) {
    var i = 0;
    while (i < order.length) {
      if (levels[order[i]] < level) {
        i++;
        continue;
      }
      var j = i;
      while (j < order.length && levels[order[j]] >= level) {
        j++;
      }
      final run = order.sublist(i, j).reversed.toList();
      order.setRange(i, j, run);
      i = j;
    }
  }
  return order;
}

/// Shapes text with one font.
class PdfTextShaper {
  PdfTextShaper._(this._ttf, this._shaper);

  /// The shaper of a font. Parsing the layout tables is the expensive part, so
  /// it is done once for each font file, not once for each document.
  factory PdfTextShaper.of(TtfParser ttf) {
    final buffer = ttf.bytes.buffer;
    final shaper = _shapers[buffer] ??= ot.Shaper(
      ot.OpenTypeFont.parse(
        Uint8List.view(
          buffer,
          ttf.bytes.offsetInBytes,
          ttf.bytes.lengthInBytes,
        ),
      ),
    );
    return PdfTextShaper._(ttf, shaper);
  }

  static final _shapers = Expando<ot.Shaper>('shapers');

  final TtfParser _ttf;
  final ot.Shaper _shaper;
  final _cache = <(String, int), PdfShapedText>{};

  /// Shapes [text]. [levels] are the bidi levels of its UTF-16 units; without
  /// them they are resolved here, with a paragraph direction of [rtl].
  PdfShapedText shape(String text, {List<int>? levels, bool? rtl}) {
    final base = rtl ?? isCursiveText(text);
    final all = levels ?? bidiLevels(text, rtl: base);

    // Runs of one level, then their visual order.
    final runs = <(int, int, int)>[];
    var start = 0;
    for (var i = 1; i <= text.length; i++) {
      if (i == text.length || all[i] != all[start]) {
        if (i > start) {
          runs.add((start, i, all[start]));
        }
        start = i;
      }
    }
    if (runs.length == 1) {
      return _run(text, runs.single.$3);
    }
    final glyphs = <PdfShapedGlyph>[];
    for (final i in visualOrder([for (final r in runs) r.$3])) {
      final (from, to, level) = runs[i];
      glyphs.addAll(_run(text.substring(from, to), level).glyphs);
    }
    return PdfShapedText(glyphs, _measure(glyphs));
  }

  PdfShapedText _run(String text, int level) {
    final key = (text, level & 1);
    final known = _cache[key];
    if (known != null) {
      return known;
    }
    final scalars = text.runes.toList();
    final scale = 1 / _ttf.unitsPerEm;
    final rtl = level.isOdd;
    final scripts = ot.ScriptItemizer.itemize(scalars);
    final glyphs = <PdfShapedGlyph>[];
    for (final s in rtl ? scripts.reversed : scripts) {
      final part = scalars.sublist(s.start, s.end);
      final run = _shaper.shapeScalars(
        rtl ? [for (final c in part) _mirror[c] ?? c] : part,
        // Punctuation alone has no script; in a right-to-left run it follows
        // Arabic rules, brackets included.
        script: rtl && s.scriptTag == ot.Tag.dflt ? _arabic : s.scriptTag,
        direction: rtl ? ot.TextDirection.rtl : ot.TextDirection.ltr,
      );
      final starts = {for (final g in run.infos) g.cluster}.toList()..sort();
      final seen = <int>{};
      for (var i = 0; i < run.length; i++) {
        final info = run.infos[i];
        final pos = run.positions[i];
        final next = starts.indexOf(info.cluster) + 1;
        final end = next < starts.length ? starts[next] : part.length;
        final cluster = part.sublist(info.cluster, end);
        if (cluster.every(isInvisibleRune)) {
          continue;
        }
        glyphs.add(
          PdfShapedGlyph(
            glyphId: info.glyphId,
            advance: cluster.length == 1 && _isVisibleSign(cluster.first)
                ? _ttf.glyphInfoMap[info.glyphId]?.advanceWidth ?? 0
                : pos.xAdvance * scale,
            dx: pos.xOffset * scale,
            dy: pos.yOffset * scale,
            source: seen.add(info.cluster)
                ? String.fromCharCodes(
                    cluster.where((c) => !isInvisibleRune(c)),
                  )
                : '',
          ),
        );
      }
    }
    if (_cache.length > 4000) {
      _cache.clear();
    }
    return _cache[key] = PdfShapedText(glyphs, _measure(glyphs));
  }

  PdfFontMetrics _measure(List<PdfShapedGlyph> glyphs) {
    if (glyphs.isEmpty) {
      return PdfFontMetrics.zero;
    }
    var pen = 0.0;
    double? left;
    double? right;
    var top = 0.0;
    var bottom = 0.0;
    for (final g in glyphs) {
      final m = _ttf.glyphInfoMap[g.glyphId] ?? PdfFontMetrics.zero;
      if (m.width > 0) {
        final l = pen + g.dx + m.left;
        final r = pen + g.dx + m.right;
        top = left == null ? m.top + g.dy : math.min(top, m.top + g.dy);
        bottom = left == null
            ? m.bottom + g.dy
            : math.max(bottom, m.bottom + g.dy);
        left = left == null ? l : math.min(left, l);
        right = right == null ? r : math.max(right, r);
      }
      pen += g.advance;
    }
    return PdfFontMetrics(
      left: left ?? 0,
      right: right ?? pen,
      top: top,
      bottom: bottom,
      ascent: _ttf.ascent / _ttf.unitsPerEm,
      descent: _ttf.descent / _ttf.unitsPerEm,
      advanceWidth: pen,
    );
  }
}
