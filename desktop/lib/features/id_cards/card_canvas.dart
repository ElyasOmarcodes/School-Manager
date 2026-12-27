import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/utils/photo_image.dart';
import '../../core/l10n/script.dart';
import '../../core/l10n/strings.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/numerals.dart';
import 'card_art.dart';
import 'card_glyphs.dart';
import 'card_layout.dart';
import '../../core/l10n/tr.dart';

/// هغه ارزښتونه چې پر یوه کارت لیکل کېږي.
///
/// **ولې یو ګډ ټولګی د درې واړو ډلو لپاره؟** ځکه چې د کارت ډیزاین
/// د کس ډول نه پېژني — یوازې ساحې پېژني. که د شاګرد، استاد او
/// کارمند لپاره درې بېل ټولګي وو، هره کینډۍ به درې ځله لیکل کېده.
class CardValues {
  final String schoolName;
  final String fullName;
  final String fatherName;
  final String idNo;
  final String className;
  final String jobTitle;
  final String yearLabel;
  final String? phone;
  final String? photoPath;
  final String? logoPath;
  final DateTime? expiresOn;
  final String qrPayload;

  // ── د شا مخ او د معلوماتو جدول ─────────────────────────
  final String schoolAddress;
  final String? schoolPhone;

  /// د صادرېدو نېټه — د چاپ ورځ. (کارت د چاپ پر مهال زېږېږي.)
  final DateTime? issuedOn;
  final DateTime? birthDate;
  final String? bloodGroup;

  const CardValues({
    required this.schoolName,
    required this.fullName,
    required this.idNo,
    this.fatherName = '',
    this.className = '',
    this.jobTitle = '',
    this.yearLabel = '',
    this.phone,
    this.photoPath,
    this.logoPath,
    this.expiresOn,
    this.qrPayload = '',
    this.schoolAddress = '',
    this.schoolPhone,
    this.issuedOn,
    this.birthDate,
    this.bloodGroup,
  });

  /// **کارت باطل شوی؟** د دروازې ساتونکي لپاره یوه ساده پوښتنه.
  bool expiredAt(DateTime now) => expiresOn != null && now.isAfter(expiresOn!);

  /// د یوې ساحې متن.
  ///
  /// [labelled]: که ساحه خپله نښه ولري («تلیفون: …»)، ارزښت پرته له
  /// مختاړي راځي — «ولد احمد» به د «د پلار نوم:» تر څنګ دوه ځله ووايي.
  String textFor(
    CardFieldKind kind,
    AppLocale locale, {
    String? staticText,
    bool labelled = false,
  }) => switch (kind) {
    CardFieldKind.schoolName => schoolName,
    CardFieldKind.fullName => fullName,
    CardFieldKind.fatherName =>
      fatherName.isEmpty
          ? ''
          : (labelled ? fatherName : tr('ولد {0}', [fatherName])),
    // `serial`: «+۹۳ ۷۰۰ ۱۲۳» او «۱۴۰۵-۰۰۱۲» په RTL کرښه کې نه اوړي.
    CardFieldKind.idNo => locale.serial(idNo),
    CardFieldKind.className => className,
    CardFieldKind.jobTitle => jobTitle,
    CardFieldKind.year => locale.num(yearLabel),
    CardFieldKind.phone =>
      phone == null || phone!.isEmpty ? '' : locale.serial(phone!),
    CardFieldKind.expiry =>
      expiresOn == null
          ? ''
          : (labelled
                ? locale.num(calendarDate(expiresOn!))
                : tr('تر {0} پورې', [locale.num(calendarDate(expiresOn!))])),
    CardFieldKind.address => schoolAddress,
    CardFieldKind.schoolPhone =>
      schoolPhone == null || schoolPhone!.isEmpty
          ? ''
          : locale.serial(schoolPhone!),
    CardFieldKind.issued =>
      issuedOn == null ? '' : locale.num(calendarDate(issuedOn!)),
    CardFieldKind.birthDate =>
      birthDate == null ? '' : locale.num(calendarDate(birthDate!)),
    // **«O+» نه «+O».** په RTL کرښه کې د پای «+» کیڼ خوا ته اوړي؛
    // یوه نالیدونکې LTR نښه (U+200E) يې په خپل ځای ساتي.
    CardFieldKind.bloodGroup =>
      (bloodGroup == null || bloodGroup!.isEmpty) ? '' : '${bloodGroup!}\u200E',
    CardFieldKind.text || CardFieldKind.signature => staticText ?? '',
    _ => '',
  };
}

bool cardFileExists(String? path) =>
    path != null && path.isNotEmpty && File(path).existsSync();

/// د کارت د لیک کورنۍ.
String cardFontFamily(CardField f) =>
    f.font == 'naskh' ? 'NotoNaskhArabic' : 'Vazirmatn';

/// د کارت چوکاټ RTL دی، خو انګلیسي متن پکې له کیڼه لوستل کېږي.
TextDirection cardTextDirection(String text) =>
    readsRtl([text]) == false ? TextDirection.ltr : TextDirection.rtl;

/// **د متن هغه اندازه چې په خپله خانه کې بشپړه ځایېږي.**
///
/// که متن لنډ وي، د ډیزاین اندازه؛ که اوږد وي، ورو کوچنۍ کېږي — نو
/// هېڅ نوم په «…» نه پرې کېږي او پر بل شي نه ورځي. پرده او چاپ دواړه
/// همدا یوه شمېره کاروي.
double fitCardText(
  CardField f,
  String text, {
  required double size,
  required double width,
  required double height,
  int? maxLines,
}) {
  final lines = maxLines ?? f.maxLines;
  var fs = size;
  for (var i = 0; i < 24; i++) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: cardFontFamily(f),
          fontFamilyFallback: const ['Vazirmatn', 'NotoNaskhArabic'],
          fontWeight: f.bold ? FontWeight.w700 : FontWeight.w500,
          fontSize: fs,
          letterSpacing: 0,
        ),
      ),
      textDirection: cardTextDirection(text),
      maxLines: lines,
    )..layout(maxWidth: lines == 1 ? double.infinity : width);
    final over = lines == 1
        ? tp.width > width
        : tp.didExceedMaxLines || tp.height > height * 1.02;
    final ratio = lines == 1 ? width / tp.width : 0.96;
    tp.dispose();
    if (!over) break;
    fs *= ratio.clamp(0.3, 0.995);
  }
  return fs;
}

/// **یو کارت رسموي — له ډیزاینه، نه له ټینګ کوډه.**
///
/// هماغه ویجیټ د لیست، مخکتنې او ډیزاینر لپاره کارېږي. که هر یوه
/// خپل رسمول لرل، یو بدلون به يې درې ځایه غوښت — او یو ځای به تل
/// هېر شو، نو مخکتنه به له چاپه توپیر لاره.
class CardCanvas extends StatelessWidget {
  final CardLayout layout;
  final CardValues values;
  final AppLocale locale;
  final double width;

  /// د کارت نسبت — له کینډۍ راځي (پلنوالی ÷ لوړوالی).
  final double aspect;

  /// کومه ساحه ټاکل شوې — یوازې په ډیزاینر کې.
  final int? selectedIndex;

  /// که ریښتینی وي، د هرې ساحې څنډه ښکاري (د ډیزاینر لپاره).
  final bool showGuides;

  const CardCanvas({
    super.key,
    required this.layout,
    required this.values,
    required this.locale,
    this.width = 340,
    this.aspect = cr80WidthMm / cr80HeightMm,
    this.selectedIndex,
    this.showGuides = false,
  });

  @override
  Widget build(BuildContext context) {
    final height = width / aspect;

    // **کارت تل RTL دی** — حتی که پروګرام په انګلیسي وي. د کارت
    // متن پښتو دی او ساحې له ښي خوا ایښودل شوې.
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        width: width,
        height: height,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Color(layout.background),
          borderRadius: BorderRadius.circular(layout.cornerRadius * height),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.13),
              blurRadius: 0.09 * height,
              offset: Offset(0, 0.03 * height),
            ),
          ],
        ),
        child: Stack(
          children: [
            ..._background(width, height),
            ..._band(width, height),
            if (layout.art != null)
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    isComplex: true,
                    painter: CardArtPainter(
                      layout,
                      emblem: !cardFileExists(values.logoPath),
                      micro: values.schoolName,
                    ),
                  ),
                ),
              ),
            if (layout.shapes.isNotEmpty)
              Positioned.fill(
                child: CustomPaint(painter: CardShapesPainter(layout.shapes)),
              ),
            for (var i = 0; i < layout.fields.length; i++)
              if (layout.fields[i].visible)
                ..._positioned(context, layout.fields[i], i, width, height),
          ],
        ),
      ),
    );
  }

  /// د شالید انځور او د هغه پرده.
  List<Widget> _background(double w, double h) {
    final path = layout.backgroundImage;
    final file = path == null || path.isEmpty ? null : File(path);
    final hasImage = file != null && file.existsSync();

    return [
      if (hasImage)
        Positioned.fill(
          child: Opacity(
            opacity: layout.backgroundOpacity.clamp(0.0, 1.0),
            child: Image(
              image: sizedPhoto(file, size: 400),
              fit: switch (layout.backgroundFit) {
                'contain' => BoxFit.contain,
                'fill' => BoxFit.fill,
                _ => BoxFit.cover,
              },
              // ورک انځور یو تش کارت پرېږدي، نه یوه سره پاڼه.
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        ),
      if (layout.overlayOpacity > 0)
        Positioned.fill(
          child: ColoredBox(
            color: Color(
              layout.overlayColor,
            ).withValues(alpha: layout.overlayOpacity.clamp(0.0, 1.0)),
          ),
        ),
    ];
  }

  /// د رنګه کرښې — پاس، ښکته، یا د ښي څنډې.
  List<Widget> _band(double w, double h) {
    if (layout.bandHeight <= 0 || layout.bandSide == BandSide.none) {
      return const [];
    }
    final gradient = LinearGradient(
      colors: [
        Color(layout.bandColor),
        Color(
          layout.bandColor2 ?? layout.bandColor,
        ).withValues(alpha: layout.bandColor2 == null ? 0.82 : 1.0),
      ],
      begin: Alignment.centerRight,
      end: Alignment.centerLeft,
    );
    final box = DecoratedBox(decoration: BoxDecoration(gradient: gradient));

    return [
      switch (layout.bandSide) {
        BandSide.bottom => Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          height: layout.bandHeight * h,
          child: box,
        ),
        // **څنډه د کارت له ښي خوا** — RTL کې هغه لومړی لیدل کېږي.
        BandSide.side => Positioned(
          top: 0,
          bottom: 0,
          right: 0,
          width: layout.bandHeight * w,
          child: box,
        ),
        _ => Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: layout.bandHeight * h,
          child: box,
        ),
      },
    ];
  }

  Widget _guide(Widget child, bool selected) => showGuides
      ? Container(
          decoration: BoxDecoration(
            border: Border.all(
              color: selected
                  ? const Color(0xFF4C5FD5)
                  : const Color(0x334C5FD5),
              width: selected ? 1.6 : 0.8,
            ),
          ),
          child: child,
        )
      : child;

  List<Widget> _positioned(
    BuildContext context,
    CardField f,
    int index,
    double w,
    double h,
  ) {
    final selected = selectedIndex == index;
    final boxW = fieldWidth(f, w);

    // **د معلوماتو خانه** — انځوریزه نښه، وړه لیکنه، او لاندې يې ارزښت.
    if (f.icon != null && f.h > 0) {
      return [
        Positioned(
          right: f.x * w,
          top: f.y * h,
          width: boxW,
          height: f.h * h,
          child: _guide(_cell(f, boxW, f.h * h, h), selected),
        ),
      ];
    }

    // **«نښه: ارزښت» کرښه دوه ځایه ایښودل کېږي** — نښه ښي خوا، ارزښت
    // ورپسې. هماغه حساب په چاپ کې هم دی، نو ستنې سره برابرې پاتې کېږي.
    if ((f.label ?? '').isNotEmpty && !f.kind.isBox) {
      final value = values.textFor(
        f.kind,
        locale,
        staticText: f.text,
        labelled: true,
      );
      final lw = (f.labelW * w).clamp(0.0, boxW);
      final style = _style(f, h);
      return [
        Positioned(
          right: f.x * w,
          top: f.y * h,
          width: boxW,
          child: _guide(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: lw,
                  child: Text(
                    f.label!,
                    textDirection: cardTextDirection(f.label!),
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style.copyWith(
                      color: Color(f.labelColor),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    value.isEmpty ? '—' : value,
                    textDirection: cardTextDirection(value),
                    textAlign: TextAlign.right,
                    maxLines: f.maxLines,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  ),
                ),
              ],
            ),
            selected,
          ),
        ),
      ];
    }

    // ── ځای د ښي خوا څخه — کارت RTL دی، نو `x = 0` ښي څنډه ده.
    return [
      Positioned(
        right: f.x * w,
        top: f.y * h,
        width: boxW,
        height: f.kind.isBox ? fieldHeight(f, h) : (f.fits ? f.h * h : null),
        child: _guide(_content(f, w, h), selected),
      ),
    ];
  }

  /// یوه متن کرښه په ټاکلې خانه کې — عمودي منځ، او که اوږده وي کوچنۍ.
  Widget _fitted(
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
    final fs = fitCardText(
      g,
      text,
      size: size,
      width: width,
      height: height,
      maxLines: maxLines,
    );
    final lines = maxLines ?? f.maxLines;
    return SizedBox(
      width: width,
      height: height,
      child: OverflowBox(
        maxHeight: double.infinity,
        minWidth: width,
        // د اندازې لنډون (rounding) باید وروستی توری بلې کرښې ته ونه لېږدوي.
        maxWidth: width + (lines == 1 ? 2 : 0),
        child: Text(
          text,
          maxLines: lines,
          softWrap: lines > 1,
          overflow: TextOverflow.visible,
          textScaler: TextScaler.noScaling,
          textAlign: switch (align ?? f.align) {
            'center' => TextAlign.center,
            'end' => TextAlign.left,
            _ => TextAlign.right,
          },
          textDirection: cardTextDirection(text),
          style: TextStyle(
            fontFamily: cardFontFamily(f),
            fontFamilyFallback: const ['Vazirmatn', 'NotoNaskhArabic'],
            fontWeight: g.bold ? FontWeight.w700 : FontWeight.w500,
            fontSize: fs,
            letterSpacing: 0,
            color: Color(color ?? f.color),
          ),
        ),
      ),
    );
  }

  /// خانه‌لرونکی متن؛ که [CardField.fill] وي، پر یوه ګولۍ چې د متن سره
  /// سمه پلنېږي.
  Widget _fitBox(CardField f, String text, double bw, double bh, double h) {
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
    return Align(
      alignment: switch (f.align) {
        'center' => Alignment.center,
        'end' => AlignmentDirectional.centerEnd,
        _ => AlignmentDirectional.centerStart,
      },
      child: Container(
        height: bh,
        padding: EdgeInsets.symmetric(horizontal: pad),
        decoration: BoxDecoration(
          color: f.fill2 == null ? Color(f.fill!) : null,
          gradient: f.fill2 == null
              ? null
              : LinearGradient(
                  begin: Alignment.centerRight,
                  end: Alignment.centerLeft,
                  colors: [Color(f.fill!), Color(f.fill2!)],
                ),
          borderRadius: BorderRadius.circular(
            f.radius < 0 ? bh / 2 : f.radius * bh,
          ),
          border: f.borderColor == null
              ? null
              : Border.all(
                  color: Color(f.borderColor!),
                  width: f.borderWidth * h,
                ),
        ),
        // پلنوالی له متنه، خو لوړوالی د ګولۍ — متن پکې کټ مټ منځ ته راځي.
        child: FittedBox(
          fit: BoxFit.none,
          child: Text(
            text,
            textDirection: cardTextDirection(text),
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.visible,
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              fontFamily: cardFontFamily(f),
              fontFamilyFallback: const ['Vazirmatn', 'NotoNaskhArabic'],
              fontWeight: f.bold ? FontWeight.w700 : FontWeight.w500,
              fontSize: fs,
              letterSpacing: 0,
              color: Color(f.color),
            ),
          ),
        ),
      ),
    );
  }

  Widget _cell(CardField f, double bw, double bh, double h) {
    final c = cellGeometry(f, bw, bh, h);
    final value = values.textFor(
      f.kind,
      locale,
      staticText: f.text,
      labelled: true,
    );
    return Stack(
      children: [
        Positioned(
          right: 0,
          top: 0,
          width: c.icon,
          height: c.icon,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Color(f.iconFill),
              borderRadius: BorderRadius.circular(c.icon * 0.28),
            ),
            child: Padding(
              padding: EdgeInsets.all(c.icon * 0.2),
              child: CustomPaint(
                painter: _GlyphPainter(
                  cardIcons[f.icon]?.path ?? cardIcons['tag']!.path,
                  Color(f.iconColor),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: c.textX,
          top: 0,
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
        Positioned(
          right: c.textX,
          top: c.labelH,
          child: _fitted(
            f,
            value.isEmpty ? '—' : value,
            size: f.fontScale * h,
            width: c.textW,
            height: bh * 0.54,
            align: 'start',
          ),
        ),
      ],
    );
  }

  TextStyle _style(CardField f, double h) => TextStyle(
    fontSize: f.fontScale * h,
    fontWeight: f.bold ? FontWeight.w800 : FontWeight.w500,
    color: Color(f.color),
    height: 1.25,
  );

  /// د بکس ګردوالی — د لنډې غاړې په نسبت.
  static double boxRadius(CardField f, double bw, double bh, double fallback) {
    if (f.radius < 0) return fallback;
    final side = bw < bh ? bw : bh;
    return f.radius.clamp(0.0, 0.5) * side;
  }

  Widget _content(CardField f, double w, double h) {
    final bw = fieldWidth(f, w);
    final bh = f.kind.isBox ? fieldHeight(f, h) : 0.0;
    switch (f.kind) {
      case CardFieldKind.box:
        return DecoratedBox(
          decoration: BoxDecoration(
            color: Color(f.color),
            borderRadius: BorderRadius.circular(boxRadius(f, bw, bh, 0)),
          ),
        );

      case CardFieldKind.qr:
        // تش payload یعنې کلید نشته — یو خالي چوکاټ ښیو، نه یو
        // QR چې سکینر يې رد کړي او هېڅوک پوه نه شي ولې.
        if (values.qrPayload.isEmpty) {
          return DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(0.015 * h),
              border: Border.all(color: const Color(0x33000000)),
            ),
            child: const Center(
              child: Icon(Icons.qr_code_2_rounded, color: Color(0x44000000)),
            ),
          );
        }
        // **QR تل مربع دی.** که د خانې بڼه مربع نه وي، سپینه شالید
        // به تر QR بهر غځېدلې وه — یو سپین څلورضلعی چې ډیزاین
        // خرابوي او هېڅ کار نه کوي.
        return Center(
          child: AspectRatio(
            aspectRatio: 1,
            child: Container(
              padding: EdgeInsets.all(0.02 * h),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(
                  boxRadius(f, bw, bh, 0.015 * h),
                ),
              ),
              child: QrImageView(
                data: values.qrPayload,
                version: QrVersions.auto,
                padding: EdgeInsets.zero,
                backgroundColor: Colors.white,
                eyeStyle: QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: Color(f.color),
                ),
                dataModuleStyle: QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.square,
                  color: Color(f.color),
                ),
              ),
            ),
          ),
        );

      case CardFieldKind.photo:
        return _Image(
          path: values.photoPath,
          fallback: Icons.person_rounded,
          radius: boxRadius(f, bw, bh, 0.05 * h),
          borderColor: f.borderColor,
          borderWidth: f.borderWidth * h,
          arch: f.shape == 'arch',
        );

      case CardFieldKind.logo:
        return _Image(
          path: values.logoPath,
          fallback: Icons.account_balance_rounded,
          radius: boxRadius(f, bw, bh, 0),
          fit: BoxFit.contain,
          tint: f.color,
          transparent: true,
          // **څه چې ښکاري، هغه چاپېږي.** که لوګو نه وي، چاپ تش ځای
          // پرېږدي — نو پرده هم. نښه یوازې په ډیزاینر کې ښکاري.
          placeholder: showGuides && layout.art == null,
          borderColor: f.borderColor,
          borderWidth: f.borderWidth * h,
        );

      case CardFieldKind.signature:
        // **د لاسلیک ځای** — یوه کرښه او لاندې يې نوم. چاپ شوی کارت
        // په قلم لاسلیک کېږي؛ ډیزاین یوازې ځای ورته پرېږدي.
        final style = _style(f, h);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(height: 0.035 * h),
            Container(height: 0.0035 * h, color: Color(f.color)),
            SizedBox(height: 0.006 * h),
            Text(
              f.text ?? tr('لاسلیک'),
              textDirection: cardTextDirection(f.text ?? tr('لاسلیک')),
              textAlign: TextAlign.center,
              maxLines: 1,
              style: style,
            ),
          ],
        );

      default:
        final text = values.textFor(f.kind, locale, staticText: f.text);
        if (text.isEmpty) return const SizedBox.shrink();
        final align = switch (f.align) {
          'center' => TextAlign.center,
          'end' => TextAlign.left,
          _ => TextAlign.right,
        };
        if (f.fits) return _fitBox(f, text, bw, f.h * h, h);
        final label = Text(
          text,
          textDirection: cardTextDirection(text),
          maxLines: f.maxLines,
          overflow: TextOverflow.ellipsis,
          textAlign: align,
          style: _style(f, h),
        );
        if (f.fill == null) return label;
        // **ګولۍ (pill)** — متن پر یوه ګرده رنګه شالید.
        return Align(
          alignment: switch (f.align) {
            'center' => Alignment.center,
            'end' => AlignmentDirectional.centerEnd,
            _ => AlignmentDirectional.centerStart,
          },
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: f.fontScale * h * 0.9,
              vertical: f.fontScale * h * 0.28,
            ),
            decoration: BoxDecoration(
              color: Color(f.fill!),
              borderRadius: BorderRadius.circular(f.fontScale * h),
            ),
            child: Text(
              text,
              textDirection: cardTextDirection(text),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _style(f, h),
            ),
          ),
        );
    }
  }
}

/// د SVG یوه نښه (۲۴×۲۴) په خپله خانه کې.
class _GlyphPainter extends CustomPainter {
  final String path;
  final Color color;
  const _GlyphPainter(this.path, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    canvas.drawPath(svgPath(path), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.path != path || old.color != color;
}

/// **د بڼو رسمول** — څپې، منحني سرلیکونه، دایرې.
class CardShapesPainter extends CustomPainter {
  final List<CardShape> shapes;
  const CardShapesPainter(this.shapes);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    for (final s in shapes) {
      final paint = Paint()..isAntiAlias = true;
      if (s.color2 != null) {
        paint.shader = ui.Gradient.linear(
          Offset(s.gx1 * w, s.gy1 * h),
          Offset(s.gx2 * w, s.gy2 * h),
          [
            Color(s.color).withValues(alpha: Color(s.color).a * s.opacity),
            Color(s.color2!).withValues(alpha: Color(s.color2!).a * s.opacity),
          ],
        );
      } else {
        paint.color = Color(
          s.color,
        ).withValues(alpha: Color(s.color).a * s.opacity);
      }
      if (s.stroke > 0) {
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = s.stroke * h;
      }

      if (s.kind == 'ellipse') {
        canvas.drawOval(
          Rect.fromLTWH(s.x * w, s.y * h, s.w * w, s.h * h),
          paint,
        );
        continue;
      }
      if (s.points.length < 4) continue;
      final path = Path()..moveTo(s.points[0] * w, s.points[1] * h);
      for (var k = 2; k + 1 < s.points.length; k += 2) {
        path.lineTo(s.points[k] * w, s.points[k + 1] * h);
      }
      if (s.stroke <= 0) path.close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(CardShapesPainter old) => old.shapes != shapes;
}

class _Image extends StatelessWidget {
  final String? path;
  final IconData fallback;
  final double radius;
  final BoxFit fit;
  final int? tint;
  final bool transparent;
  final int? borderColor;
  final double borderWidth;
  final bool placeholder;

  const _Image({
    required this.path,
    required this.fallback,
    required this.radius,
    this.fit = BoxFit.cover,
    this.tint,
    this.transparent = false,
    this.borderColor,
    this.borderWidth = 0,
    this.placeholder = true,
    this.arch = false,
  });

  /// محرابي بڼه.
  final bool arch;

  @override
  Widget build(BuildContext context) {
    final p = path;
    // **له ډیسکه ورک انځور یوه نښه ښیي، نه یوه ماته پاڼه.** د
    // شاګرد انځور ښايي یوه USB کې و چې اوس نه شته.
    final file = p == null || p.isEmpty ? null : File(p);
    final ok = file != null && file.existsSync();
    if (!ok && !placeholder) return const SizedBox.shrink();
    if (!transparent) {
      // **انځور** — محرابي یا ګرد؛ که نه وي، یو نرم سېلویټ.
      final child = ok
          ? Image(
              image: sizedPhoto(file, size: 260),
              fit: fit,
              width: double.infinity,
              height: double.infinity,
              frameBuilder: _until(
                const CustomPaint(
                  size: Size.infinite,
                  painter: _SilhouettePainter(),
                ),
              ),
              errorBuilder: (_, _, _) =>
                  const CustomPaint(painter: _SilhouettePainter()),
            )
          : const CustomPaint(painter: _SilhouettePainter());
      if (arch) {
        return ClipPath(
          clipper: const _ArchClipper(),
          child: SizedBox.expand(child: child),
        );
      }
      return Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          border: borderColor != null && borderWidth > 0
              ? Border.all(color: Color(borderColor!), width: borderWidth)
              : null,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(
            (radius - borderWidth).clamp(0.0, double.infinity),
          ),
          child: SizedBox.expand(child: child),
        ),
      );
    }
    final iconColor = tint == null
        ? const Color(0x55000000)
        : Color(tint!).withValues(alpha: 0.85);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: borderColor != null && borderWidth > 0
            ? Border.all(color: Color(borderColor!), width: borderWidth)
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(
          (radius - borderWidth).clamp(0.0, double.infinity),
        ),
        child: Container(
          color: transparent ? null : const Color(0xFFE9ECF2),
          child: ok
              ? Image(
                  image: sizedPhoto(file, size: 200),
                  fit: fit,
                  width: double.infinity,
                  height: double.infinity,
                  // تش سپین ګرد نه — تر لوستلو پورې یوه نښه.
                  frameBuilder: _until(
                    Center(child: Icon(fallback, color: iconColor)),
                  ),
                  errorBuilder: (_, _, _) =>
                      Center(child: Icon(fallback, color: iconColor)),
                )
              : LayoutBuilder(
                  builder: (context, c) => Center(
                    child: Icon(
                      fallback,
                      size: c.maxHeight * (transparent ? 0.8 : 0.55),
                      color: transparent ? iconColor : const Color(0xFFB5BCC9),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// تر هغه چې انځور له ډیسکه لوستل کېږي، [placeholder] ښیي.
ImageFrameBuilder _until(Widget placeholder) =>
    (_, child, frame, sync) => sync || frame != null ? child : placeholder;

class _ArchClipper extends CustomClipper<Path> {
  const _ArchClipper();

  @override
  Path getClip(Size size) => archPath(Offset.zero & size);

  @override
  bool shouldReclip(_ArchClipper old) => false;
}

/// د انځور ځای — هماغه بڼه چې په چاپ کې هم ده.
class _SilhouettePainter extends CustomPainter {
  const _SilhouettePainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = cardPhotoGround);
    final side = size.shortestSide * 0.92;
    canvas.save();
    canvas.translate((size.width - side) / 2, size.height - side);
    canvas.scale(side / 100);
    canvas.drawPath(svgPath(cardSilhouette), Paint()..color = cardPhotoFigure);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SilhouettePainter old) => false;
}

const cardPhotoGround = Color(0xFFE6EBF3);
const cardPhotoFigure = Color(0xFFB3BECF);
