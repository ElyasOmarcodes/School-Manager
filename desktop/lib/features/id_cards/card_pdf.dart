import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/l10n/strings.dart';
import 'card_canvas.dart';
import 'card_layout.dart';

/// **د آی‌ډي کارتونو چاپ — له ډیزاینه.**
///
/// **ولې د پردې د عکس اخیستل نه؟** ځکه چې د پردې رینډر د پکسلونو
/// دی — چاپ يې خځلن کوي. دلته PDF ویکټور دی، نو QR په هره کچه
/// روښانه چاپېږي او سکینر يې اسانه لولي.
///
/// **او ولې د کارت اندازه دلته پورته کېږي؟** ځکه چې د ډیزاینر یوه
/// کوچنۍ اندازه (چې په یوه پاڼه کې زیات کارتونه ځای شي) به یو
/// بې‌ګټې کارت جوړ کړ: په هېڅ کارت‌ساتونکي کې به نه ځایېده او QR
/// به يې د سکینر لپاره ډېر کوچنی و. نو **چاپ تل لږ تر لږه CR80
/// دی** — نسبت ساتل کېږي، نو ډیزاین نه ماتېږي.
class CardPdf {
  const CardPdf._();

  static Future<pw.Font> _font(String weight) async {
    final data = await rootBundle.load(
      'assets/fonts/Vazirmatn-Pdf-$weight.ttf',
    );
    return pw.Font.ttf(data);
  }

  static Future<Uint8List> build({
    required List<CardValues> cards,
    required CardLayout layout,
    required AppLocale locale,
    double widthMm = cr80WidthMm,
    double heightMm = cr80HeightMm,
  }) async {
    final regular = await _font('Regular');
    final bold = await _font('Bold');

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
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
    );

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
                      child: _card(slice[i], side, locale, cardW, cardH),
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

  static pw.Widget _card(
    CardValues v,
    CardLayout layout,
    AppLocale locale,
    double w,
    double h,
  ) {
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
            if (_read(layout.backgroundImage) case final bytes?)
              pw.Positioned(
                top: 0,
                right: 0,
                child: pw.Opacity(
                  opacity: layout.backgroundOpacity.clamp(0.0, 1.0),
                  child: pw.SizedBox(
                    width: w,
                    height: h,
                    child: pw.Image(
                      pw.MemoryImage(bytes),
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
              if (f.visible) ..._field(f, v, locale, w, h),
          ],
        ),
      ),
    );
  }

  /// د رنګه کرښې — پرده او چاپ باید یو شان يې کېږدي.
  static pw.Widget _band(CardLayout layout, double w, double h) {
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

  static pw.TextStyle _style(CardField f, double h) => pw.TextStyle(
    fontSize: f.fontScale * h,
    fontWeight: f.bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    color: PdfColor.fromInt(f.color),
    lineSpacing: f.fontScale * h * 0.25,
  );

  static double _radius(CardField f, double bw, double bh, double fallback) {
    if (f.radius < 0) return fallback;
    final side = bw < bh ? bw : bh;
    return f.radius.clamp(0.0, 0.5) * side;
  }

  static List<pw.Widget> _field(
    CardField f,
    CardValues v,
    AppLocale locale,
    double w,
    double h,
  ) {
    final boxW = fieldWidth(f, w);
    final boxH = f.kind.isBox ? fieldHeight(f, h) : null;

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
        final bytes = _read(path);
        final r = _radius(f, boxW, boxH!, isPhoto ? 0.05 * h : 0);
        final bw = f.borderColor != null ? f.borderWidth * h : 0.0;
        final inner = bytes == null
            ? (isPhoto
                  ? pw.Container(color: const PdfColor.fromInt(0xFFE9ECF2))
                  : pw.SizedBox.shrink())
            : pw.Image(
                pw.MemoryImage(bytes),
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
              f.text ?? 'لاسلیک',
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
        if (f.fill == null) {
          child = pw.Text(
            text,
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
              child: pw.Text(text, maxLines: 1, style: _style(f, h)),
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
