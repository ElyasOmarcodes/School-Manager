import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as img;
import 'package:path_parsing/path_parsing.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/l10n/script.dart';
import '../../core/l10n/strings.dart';
import '../../core/utils/photo_store.dart';
import 'card_art.dart';
import 'card_canvas.dart';
import 'card_glyphs.dart';
import 'card_layout.dart';
import '../../core/l10n/tr.dart';

/// **د آی‌ډي کارتونو چاپ — له ډیزاینه.**
///
/// **ولې د پردې د عکس اخیستل نه؟** ځکه چې د پردې رینډر د پکسلونو
/// دی — چاپ يې خځلن کوي. دلته PDF ویکټور دی، نو QR په هره کچه
/// روښانه چاپېږي او سکینر يې اسانه لولي. یوازې **هنري شالید** (سیوري،
/// زرین فویل، نقشونه — [CardArtPainter]) د ۶۰۰ DPI انځور دی، ځکه چې نرم
/// سیوري په PDF کې ویکټور نه لري؛ متن، نښې او QR تل ویکټور دي.
///
/// **او ولې د کارت اندازه دلته پورته کېږي؟** ځکه چې د ډیزاینر یوه
/// کوچنۍ اندازه (چې په یوه پاڼه کې زیات کارتونه ځای شي) به یو
/// بې‌ګټې کارت جوړ کړ: په هېڅ کارت‌ساتونکي کې به نه ځایېده او QR
/// به يې د سکینر لپاره ډېر کوچنی و. نو **چاپ تل لږ تر لږه CR80
/// دی** — نسبت ساتل کېږي، نو ډیزاین نه ماتېږي.
class CardPdf {
  const CardPdf._();

  static Future<pw.Font> _font(String name) async =>
      pw.Font.ttf(await rootBundle.load('assets/fonts/$name.ttf'));

  /// د یوه مخ شالید — د ټولې ډلې لپاره **یو** انځور (فایل وړوکی پاتې کېږي).
  static Future<pw.ImageProvider?> _art(
    CardLayout side,
    bool emblem,
    String micro,
  ) async {
    if (side.art == null) return null;
    final r = await CardArtPainter.rasterize(
      side,
      emblem: emblem,
      micro: micro,
    );
    final jpg = img.encodeJpg(
      img.Image.fromBytes(
        width: r.width,
        height: r.height,
        bytes: r.rgba.buffer,
        numChannels: 4,
      ),
      quality: 94,
    );
    return pw.MemoryImage(jpg);
  }

  static Future<Uint8List> build({
    required List<CardValues> cards,
    required CardLayout layout,
    required AppLocale locale,
    double widthMm = cr80WidthMm,
    double heightMm = cr80HeightMm,
  }) async {
    final fonts = _Fonts(
      await _font('Vazirmatn-Medium'),
      await _font('Vazirmatn-Bold'),
      await _font('NotoNaskhArabic-Regular'),
      await _font('NotoNaskhArabic-Bold'),
    );

    // **همدلته تضمین پلې کېږي.**
    final size = printSize(widthMm: widthMm, heightMm: heightMm);
    final cardW = size.width * PdfPageFormat.mm;
    final cardH = size.height * PdfPageFormat.mm;

    // په یوه A4 کې څو کارتونه ځایېږي — د اندازې له مخې، نه ټینګ.
    const margin = 8 * PdfPageFormat.mm;
    const gap = 4 * PdfPageFormat.mm;
    final usableW = PdfPageFormat.a4.width - margin * 2;
    final usableH = PdfPageFormat.a4.height - margin * 2;
    final perRow = ((usableW + gap) / (cardW + gap)).floor().clamp(1, 6);
    final rows = ((usableH + gap) / (cardH + gap)).floor().clamp(1, 12);
    final perPage = perRow * rows;

    final doc = pw.Document(
      theme: pw.ThemeData.withFont(
        base: fonts.base,
        bold: fonts.bold,
        fontFallback: [fonts.naskh],
      ),
    );

    // لوګو د ښوونځي ده، نو ټول کارتونه یو شان شالید لري.
    final emblem = !cards.any((c) => cardFileExists(c.logoPath));
    final art = {
      for (final side in [layout, ?layout.back])
        side: await _art(
          side,
          emblem,
          cards.isEmpty ? '' : cards.first.schoolName,
        ),
    };
    final images = <String, pw.ImageProvider>{};
    pw.ImageProvider? image(String? path) {
      if (path == null || path.isEmpty) return null;
      final known = images[path];
      if (known != null) return known;
      final bytes = _read(path);
      if (bytes == null) return null;
      try {
        return images[path] = pw.MemoryImage(bytes);
      } on Object {
        return null; // خراب انځور چاپ نه ودروي
      }
    }

    // هغه انځورونه چې د پروګرام له پخوانۍ نسخې یا بل ځایه راغلي، ښايي
    // د تلیفون بشپړ عکس وي — د ۱۸۲ کارتونو PDF به ۷۰۰ MB شوی و.
    for (final path in {for (final c in cards) ?c.photoPath}) {
      final bytes = _read(path);
      if (bytes == null || bytes.length < 1024 * 1024) continue;
      final small = await Isolate.run(() => shrinkPhoto(bytes, 'jpg'));
      images[path] = pw.MemoryImage(small.bytes);
    }

    // **دوه مخیز چاپ.** د هرې مخکنۍ پاڼې وروسته د شا پاڼه راځي،
    // او ستنې يې **هنداره** شوې دي: کله چې پاڼه د اوږدې غاړې له
    // مخې واړول شي، هر کارت چې ښي خوا و، کیڼ خوا ته ځي. پرته له دې،
    // د یوه شاګرد شا به د بل شاګرد پر مخ چاپېده.
    final back = layout.back;
    for (var start = 0; start < cards.length; start += perPage) {
      final slice = cards.skip(start).take(perPage).toList();
      for (final side in [layout, if (back != null) back]) {
        final isBack = identical(side, back);
        doc.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            margin: const pw.EdgeInsets.all(margin),
            textDirection: pw.TextDirection.rtl,
            build: (context) => pw.SizedBox(
              width: usableW,
              height: usableH,
              child: pw.Stack(
                children: [
                  for (var i = 0; i < slice.length; i++)
                    pw.Positioned(
                      top: (i ~/ perRow) * (cardH + gap),
                      // مخ له ښي پیلېږي (RTL)؛ شا له کیڼ — هنداره.
                      right: isBack ? null : (i % perRow) * (cardW + gap),
                      left: isBack ? (i % perRow) * (cardW + gap) : null,
                      child: _CardPrinter(
                        fonts: fonts,
                        locale: locale,
                        image: image,
                        art: art[side],
                      )._card(slice[i], side, cardW, cardH),
                    ),
                ],
              ),
            ),
          ),
        );
      }
    }

    return doc.save();
  }

  /// **یو ورک انځور چاپ نه ودروي.**
  ///
  /// د ۳۰۰ شاګردانو په چاپ کې، یو انځور چې له ډیسکه ورک شوی، باید
  /// یوازې خپله خانه تشه پرېږدي — نه دا چې ټول چاپ ناکام شي.
  static Uint8List? _read(String? path) {
    if (path == null || path.isEmpty) return null;
    try {
      final f = File(path);
      return f.existsSync() ? f.readAsBytesSync() : null;
    } on Object {
      return null;
    }
  }
}

class _Fonts {
  final pw.Font base;
  final pw.Font bold;
  final pw.Font naskh;
  final pw.Font naskhBold;
  const _Fonts(this.base, this.bold, this.naskh, this.naskhBold);
}

class _CardPrinter {
  final _Fonts fonts;
  final AppLocale locale;
  final pw.ImageProvider? Function(String?) image;
  final pw.ImageProvider? art;

  const _CardPrinter({
    required this.fonts,
    required this.locale,
    required this.image,
    required this.art,
  });

  pw.Widget _card(CardValues v, CardLayout layout, double w, double h) {
    return pw.ClipRRect(
      horizontalRadius: layout.cornerRadius * h,
      verticalRadius: layout.cornerRadius * h,
      child: pw.Container(
        width: w,
        height: h,
        decoration: pw.BoxDecoration(
          color: PdfColor.fromInt(layout.background),
          borderRadius: pw.BorderRadius.circular(layout.cornerRadius * h),
          // **د پرې کولو کرښه** — پرته له دې، څوک نه پوهېږي چېرې
          // قیچي وکړي، او یو کج پرې شوی کارت بېرته نه جوړېږي.
          border: pw.Border.all(color: PdfColors.grey400, width: 0.4),
        ),
        child: pw.Stack(
          children: [
            // **شالید — انځور، بیا پرده.** ترتیب يې مهم دی: پرده باید
            // د انځور پر سر وي، که نه یو روښانه انځور به متن پټ کړ.
            if (image(layout.backgroundImage) case final bg?)
              pw.Positioned(
                top: 0,
                right: 0,
                child: pw.Opacity(
                  opacity: layout.backgroundOpacity.clamp(0.0, 1.0),
                  child: pw.SizedBox(
                    width: w,
                    height: h,
                    child: pw.Image(
                      bg,
                      fit: switch (layout.backgroundFit) {
                        'contain' => pw.BoxFit.contain,
                        'fill' => pw.BoxFit.fill,
                        _ => pw.BoxFit.cover,
                      },
                    ),
                  ),
                ),
              ),
            if (layout.overlayOpacity > 0)
              pw.Positioned(
                top: 0,
                right: 0,
                child: pw.Opacity(
                  opacity: layout.overlayOpacity.clamp(0.0, 1.0),
                  child: pw.Container(
                    width: w,
                    height: h,
                    color: PdfColor.fromInt(layout.overlayColor),
                  ),
                ),
              ),
            if (layout.bandHeight > 0 && layout.bandSide != BandSide.none)
              _band(layout, w, h),
            if (art case final a?)
              pw.Positioned(
                top: 0,
                left: 0,
                child: pw.Image(a, width: w, height: h, fit: pw.BoxFit.fill),
              ),
            // **بڼې د SVG په توګه** — ویکټور، نو څپې په هره کچه نرمې
            // چاپېږي. هماغه شمېرې چې پرده يې په CustomPainter رسموي.
            if (layout.shapes.isNotEmpty)
              pw.Positioned(
                top: 0,
                left: 0,
                child: pw.SvgImage(
                  svg: shapesToSvg(layout.shapes, w, h),
                  width: w,
                  height: h,
                  fit: pw.BoxFit.fill,
                ),
              ),
            for (final f in layout.fields)
              if (f.visible) ..._field(f, v, w, h),
          ],
        ),
      ),
    );
  }

  /// د رنګه کرښې — پرده او چاپ باید یو شان يې کېږدي.
  pw.Widget _band(CardLayout layout, double w, double h) {
    final box = pw.Container(
      width: layout.bandSide == BandSide.side ? layout.bandHeight * w : w,
      height: layout.bandSide == BandSide.side ? h : layout.bandHeight * h,
      decoration: pw.BoxDecoration(
        gradient: pw.LinearGradient(
          colors: [
            PdfColor.fromInt(layout.bandColor),
            PdfColor.fromInt(layout.bandColor2 ?? layout.bandColor),
          ],
          begin: pw.Alignment.centerRight,
          end: pw.Alignment.centerLeft,
        ),
      ),
    );

    return switch (layout.bandSide) {
      BandSide.bottom => pw.Positioned(bottom: 0, right: 0, child: box),
      BandSide.side => pw.Positioned(top: 0, right: 0, child: box),
      _ => pw.Positioned(top: 0, right: 0, child: box),
    };
  }

  pw.TextStyle _style(CardField f, double h) => pw.TextStyle(
    fontSize: f.fontScale * h,
    fontWeight: f.bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    color: PdfColor.fromInt(f.color),
    lineSpacing: f.fontScale * h * 0.25,
  );

  double _radius(CardField f, double bw, double bh, double fallback) {
    if (f.radius < 0) return fallback;
    final side = bw < bh ? bw : bh;
    return f.radius.clamp(0.0, 0.5) * side;
  }

  List<pw.Widget> _field(CardField f, CardValues v, double w, double h) {
    final boxW = fieldWidth(f, w);
    final boxH = f.kind.isBox ? fieldHeight(f, h) : null;

    // **د معلوماتو خانه** — د پردې په څېر، له هماغه حسابه.
    if (f.icon != null && f.h > 0) {
      return _cell(f, v, boxW, f.h * h, w, h);
    }

    // **«نښه: ارزښت»** — دوه جلا ځایونه، لکه په پرده کې.
    if ((f.label ?? '').isNotEmpty && !f.kind.isBox) {
      final value = v.textFor(
        f.kind,
        locale,
        staticText: f.text,
        labelled: true,
      );
      final lw = (f.labelW * w).clamp(0.0, boxW);
      final style = _style(f, h);
      return [
        pw.Positioned(
          right: f.x * w,
          top: f.y * h,
          child: pw.SizedBox(
            width: lw,
            child: pw.Text(
              f.label!,
              textDirection: _direction(f.label!),
              maxLines: 1,
              overflow: pw.TextOverflow.clip,
              textAlign: pw.TextAlign.right,
              style: style.copyWith(
                color: PdfColor.fromInt(f.labelColor),
                fontWeight: pw.FontWeight.normal,
              ),
            ),
          ),
        ),
        pw.Positioned(
          right: f.x * w + lw,
          top: f.y * h,
          child: pw.SizedBox(
            width: (boxW - lw).clamp(1.0, w),
            child: pw.Text(
              value.isEmpty ? '—' : value,
              textDirection: _direction(value),
              maxLines: f.maxLines,
              overflow: pw.TextOverflow.clip,
              textAlign: pw.TextAlign.right,
              style: style,
            ),
          ),
        ),
      ];
    }

    pw.Widget child;
    switch (f.kind) {
      case CardFieldKind.box:
        child = pw.Container(
          decoration: pw.BoxDecoration(
            color: PdfColor.fromInt(f.color),
            borderRadius: pw.BorderRadius.circular(_radius(f, boxW, boxH!, 0)),
          ),
        );

      case CardFieldKind.qr:
        // **مربع** — د پردې په څېر. که نه، سپین شالید به تر QR بهر
        // غځېدلی و او چاپ به له مخکتنې توپیر لاره.
        final side = [boxW, boxH ?? boxW].reduce((a, b) => a < b ? a : b);
        child = pw.Center(
          child: pw.Container(
            width: side,
            height: side,
            padding: pw.EdgeInsets.all(0.02 * h),
            decoration: pw.BoxDecoration(
              color: PdfColors.white,
              borderRadius: pw.BorderRadius.circular(
                _radius(f, side, side, 0.015 * h),
              ),
            ),
            child: v.qrPayload.isEmpty
                ? pw.SizedBox.shrink()
                : pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(),
                    data: v.qrPayload,
                    color: PdfColor.fromInt(f.color),
                    drawText: false,
                  ),
          ),
        );

      case CardFieldKind.photo:
      case CardFieldKind.logo:
        final isPhoto = f.kind == CardFieldKind.photo;
        final path = isPhoto ? v.photoPath : v.logoPath;
        final picture = image(path);
        if (isPhoto && f.shape == 'arch') {
          child = _PathClip(
            archSvg(boxW, boxH!),
            pw.SizedBox(
              width: boxW,
              height: boxH,
              child: picture == null
                  ? _silhouette(boxW, boxH)
                  : pw.Image(picture, fit: pw.BoxFit.cover),
            ),
          );
          break;
        }
        final r = _radius(f, boxW, boxH!, isPhoto ? 0.05 * h : 0);
        final bw = f.borderColor != null ? f.borderWidth * h : 0.0;
        final inner = picture == null
            ? (isPhoto
                  ? _silhouette(boxW - bw * 2, boxH - bw * 2)
                  : pw.SizedBox.shrink())
            : pw.Image(
                picture,
                fit: isPhoto ? pw.BoxFit.cover : pw.BoxFit.contain,
              );
        child = pw.Container(
          decoration: pw.BoxDecoration(
            borderRadius: pw.BorderRadius.circular(r),
            border: bw > 0
                ? pw.Border.all(
                    color: PdfColor.fromInt(f.borderColor!),
                    width: bw,
                  )
                : null,
          ),
          child: pw.ClipRRect(
            horizontalRadius: (r - bw).clamp(0.0, double.infinity),
            verticalRadius: (r - bw).clamp(0.0, double.infinity),
            child: pw.SizedBox(
              width: boxW - bw * 2,
              height: boxH - bw * 2,
              child: inner,
            ),
          ),
        );

      case CardFieldKind.signature:
        child = pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          mainAxisSize: pw.MainAxisSize.min,
          children: [
            pw.SizedBox(height: 0.035 * h),
            pw.Container(height: 0.0035 * h, color: PdfColor.fromInt(f.color)),
            pw.SizedBox(height: 0.006 * h),
            pw.Text(
              f.text ?? tr('لاسلیک'),
              textDirection: _direction(f.text ?? tr('لاسلیک')),
              textAlign: pw.TextAlign.center,
              maxLines: 1,
              style: _style(f, h),
            ),
          ],
        );

      default:
        final text = v.textFor(f.kind, locale, staticText: f.text);
        if (text.isEmpty) return const [];
        final align = switch (f.align) {
          'center' => pw.TextAlign.center,
          'end' => pw.TextAlign.left,
          _ => pw.TextAlign.right,
        };
        if (f.fits) {
          child = _fitBox(f, text, boxW, f.h * h, h);
        } else if (f.fill == null) {
          child = pw.Text(
            text,
            textDirection: _direction(text),
            maxLines: f.maxLines,
            overflow: pw.TextOverflow.clip,
            textAlign: align,
            style: _style(f, h),
          );
        } else {
          child = pw.Align(
            alignment: switch (f.align) {
              'center' => pw.Alignment.center,
              'end' => pw.Alignment.centerLeft,
              _ => pw.Alignment.centerRight,
            },
            child: pw.Container(
              padding: pw.EdgeInsets.symmetric(
                horizontal: f.fontScale * h * 0.9,
                vertical: f.fontScale * h * 0.28,
              ),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromInt(f.fill!),
                borderRadius: pw.BorderRadius.circular(f.fontScale * h),
              ),
              child: pw.Text(
                text,
                textDirection: _direction(text),
                maxLines: 1,
                style: _style(f, h),
              ),
            ),
          );
        }
    }

    return [
      pw.Positioned(
        right: f.x * w,
        top: f.y * h,
        child: pw.SizedBox(width: boxW, height: boxH, child: child),
      ),
    ];
  }

  /// د پردې `_fitted` سیال: عمودي منځ، او که اوږد وي کوچنی.
  pw.Widget _fitted(
    CardField f,
    String text, {
    required double size,
    required double width,
    required double height,
    int? color,
    int? maxLines,
    bool? bold,
    String? align,
  }) {
    final g = bold == null ? f : f.copyWith(bold: bold);
    final lines = maxLines ?? f.maxLines;
    final fs = fitCardText(
      g,
      text,
      size: size,
      width: width,
      height: height,
      maxLines: lines,
    );
    final a = align ?? f.align;
    return pw.SizedBox(
      width: width,
      height: height,
      child: pw.OverflowBox(
        minWidth: width,
        maxWidth: width + (lines == 1 ? 1 : 0.2),
        minHeight: 0,
        maxHeight: double.infinity,
        child: _alpha(
          color ?? f.color,
          pw.Text(
            text,
            textDirection: _direction(text),
            maxLines: lines,
            softWrap: lines > 1,
            overflow: pw.TextOverflow.visible,
            textAlign: switch (a) {
              'center' => pw.TextAlign.center,
              'end' => pw.TextAlign.left,
              _ => pw.TextAlign.right,
            },
            style: _fitStyle(g, fs, color ?? f.color),
          ),
        ),
      ),
    );
  }

  pw.TextStyle _fitStyle(CardField f, double fs, int color) {
    final naskh = f.font == 'naskh';
    final font = f.bold
        ? (naskh ? fonts.naskhBold : fonts.bold)
        : (naskh ? fonts.naskh : fonts.base);
    return pw.TextStyle(
      font: font,
      fontNormal: font,
      fontBold: font,
      fontFallback: [f.bold ? fonts.bold : fonts.base, fonts.naskh],
      fontSize: fs,
      color: PdfColor.fromInt(color),
    );
  }

  pw.Widget _fitBox(CardField f, String text, double bw, double bh, double h) {
    final size = f.fontScale * h;
    if (f.fill == null) {
      return _fitted(f, text, size: size, width: bw, height: bh);
    }
    final pad = bh * 0.55;
    final fs = fitCardText(
      f,
      text,
      size: size,
      width: bw - pad * 2,
      height: bh,
      maxLines: 1,
    );
    return pw.Align(
      alignment: switch (f.align) {
        'center' => pw.Alignment.center,
        'end' => pw.Alignment.centerLeft,
        _ => pw.Alignment.centerRight,
      },
      child: pw.Container(
        height: bh,
        padding: pw.EdgeInsets.symmetric(horizontal: pad),
        decoration: pw.BoxDecoration(
          color: f.fill2 == null ? PdfColor.fromInt(f.fill!) : null,
          gradient: f.fill2 == null
              ? null
              : pw.LinearGradient(
                  begin: pw.Alignment.centerRight,
                  end: pw.Alignment.centerLeft,
                  colors: [
                    PdfColor.fromInt(f.fill!),
                    PdfColor.fromInt(f.fill2!),
                  ],
                ),
          borderRadius: pw.BorderRadius.circular(
            f.radius < 0 ? bh / 2 : f.radius * bh,
          ),
          border: f.borderColor == null
              ? null
              : pw.Border.all(
                  color: PdfColor.fromInt(f.borderColor!),
                  width: f.borderWidth * h,
                ),
        ),
        // د ګولۍ لوړوالی له متنه نه اخیستل کېږي — متن پکې منځ ته راځي.
        child: pw.FittedBox(
          fit: pw.BoxFit.none,
          child: pw.Text(
            text,
            textDirection: _direction(text),
            maxLines: 1,
            softWrap: false,
            style: _fitStyle(f, fs, f.color),
          ),
        ),
      ),
    );
  }

  List<pw.Widget> _cell(
    CardField f,
    CardValues v,
    double bw,
    double bh,
    double w,
    double h,
  ) {
    final c = cellGeometry(f, bw, bh, h);
    final value = v.textFor(f.kind, locale, staticText: f.text, labelled: true);
    final right = f.x * w;
    final top = f.y * h;
    return [
      pw.Positioned(
        right: right,
        top: top,
        child: _alpha(
          f.iconFill,
          pw.Container(
            width: c.icon,
            height: c.icon,
            decoration: pw.BoxDecoration(
              color: PdfColor.fromInt(f.iconFill),
              borderRadius: pw.BorderRadius.circular(c.icon * 0.28),
            ),
          ),
        ),
      ),
      pw.Positioned(
        right: right + c.icon * 0.2,
        top: top + c.icon * 0.2,
        child: _glyph(
          cardIcons[f.icon]?.path ?? cardIcons['tag']!.path,
          f.iconColor,
          24,
          c.icon * 0.6,
        ),
      ),
      pw.Positioned(
        right: right + c.textX,
        top: top,
        child: _fitted(
          f,
          f.label ?? '',
          size: c.labelSize,
          width: c.textW,
          height: c.labelH,
          color: f.labelColor,
          bold: false,
          maxLines: 1,
          align: 'start',
        ),
      ),
      pw.Positioned(
        right: right + c.textX,
        top: top + c.labelH,
        child: _fitted(
          f,
          value.isEmpty ? '—' : value,
          size: f.fontScale * h,
          width: c.textW,
          height: bh * 0.54,
          align: 'start',
        ),
      ),
    ];
  }

  /// نیم‌روڼ رنګ — PDF یې د ګرافیک په حالت کې غواړي، نه په رنګ کې؛
  /// پرته له دې «۱۴٪ سپین» پوره سپین چاپېږي.
  static pw.Widget _alpha(int color, pw.Widget child) {
    final a = (color >>> 24) / 255;
    return a >= 1 ? child : pw.Opacity(opacity: a, child: child);
  }

  static pw.Widget _glyph(String path, int color, double grid, double size) =>
      pw.CustomPaint(
        size: PdfPoint(size, size),
        painter: (canvas, area) {
          canvas
            ..saveContext()
            ..setGraphicState(PdfGraphicState(opacity: (color >>> 24) / 255))
            ..setFillColor(PdfColor.fromInt(color | 0xFF000000));
          writeSvgPathDataToPath(
            path,
            _CanvasPath(canvas, area.x / grid, 0, area.y),
          );
          canvas
            ..fillPath()
            ..restoreContext();
        },
      );

  /// د انځور ځای — د پردې `_SilhouettePainter` سیال.
  static pw.Widget _silhouette(double w, double h) {
    final side = (w < h ? w : h) * 0.92;
    return pw.Container(
      width: w,
      height: h,
      color: PdfColor.fromInt(cardPhotoGround.toARGB32()),
      alignment: pw.Alignment.bottomCenter,
      child: _glyph(cardSilhouette, cardPhotoFigure.toARGB32(), 100, side),
    );
  }
}

/// د SVG لیکه د PDF پر کاغذ — د PDF محور ښکته‌پورته دی، نو `y` اړول کېږي.
class _CanvasPath extends PathProxy {
  final PdfGraphics g;
  final double k;
  final double dx;
  final double top;
  _CanvasPath(this.g, this.k, this.dx, this.top);

  @override
  void close() => g.closePath();

  @override
  void cubicTo(
    double x1,
    double y1,
    double x2,
    double y2,
    double x3,
    double y3,
  ) => g.curveTo(
    dx + x1 * k,
    top - y1 * k,
    dx + x2 * k,
    top - y2 * k,
    dx + x3 * k,
    top - y3 * k,
  );

  @override
  void lineTo(double x, double y) => g.lineTo(dx + x * k, top - y * k);

  @override
  void moveTo(double x, double y) => g.moveTo(dx + x * k, top - y * k);
}

/// هر ډول بڼه (محراب) پرې کوي — ویکټوري څنډه.
class _PathClip extends pw.SingleChildWidget {
  final String path;
  _PathClip(this.path, pw.Widget child) : super(child: child);

  @override
  void paint(pw.Context context) {
    super.paint(context);
    context.canvas.saveContext();
    writeSvgPathDataToPath(
      path,
      _CanvasPath(context.canvas, 1, box!.left, box!.top),
    );
    context.canvas.clipPath();
    paintChild(context);
    context.canvas.restoreContext();
  }
}

/// هماغه قاعده لکه پر پرده — `cardTextDirection`.
pw.TextDirection _direction(String text) =>
    readsRtl([text]) == false ? pw.TextDirection.ltr : pw.TextDirection.rtl;
