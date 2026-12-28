import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_manager/core/l10n/strings.dart';
import 'package:school_manager/core/l10n/tr.dart';
import 'package:school_manager/data/db/database.dart';

import 'support/demo.dart';
import 'support/pages.dart';

/// **هره پاڼه په دري، انګلیسي او عربي کې** — په رښتیني چوکاټ کې، د ډیمو
/// له ډیټا سره. درې شیان ازمویي:
///
///  ۱. هېڅ overflow (انګلیسي متن اوږد وي) — Flutter ازموینه ماتوي؛
///  ۲. هېڅ پاتې پښتو متن: هره عربي-رسمه کلیمه باید د ډیټابیس ډیټا وي؛
///  ۳. هماغه کلیکونه کار کوي (تڼۍ په ژباړل شوي نوم موندل کېږي).
///
/// `LANGS=en` یوازې یوه ژبه؛ `SHOTS=/dir` د سترګو کتنې لپاره عکسونه.
void main() {
  final env = Platform.environment;
  final only = env['LANGS']?.split(',');
  final shots = env['SHOTS'];
  late Set<String> dataWords;

  setUpAll(prepareDemo);
  tearDownAll(disposeDemo);

  for (final locale in [AppLocale.en, AppLocale.ar, AppLocale.fa]) {
    if (only != null && !only.contains(locale.code)) continue;
    group(locale.code, () {
      setUpAll(() async {
        await translateDemo(locale);
        dataWords = await _wordsOf(openDemoFile());
      });
      tearDownAll(() => appLocale = AppLocale.ps);

      void check(
        String name,
        Future<void> Function(WidgetTester) open,
        Future<void> Function(WidgetTester)? act,
      ) {
        testWidgets(name, (t) async {
          debugDisableShadows = false;
          try {
            await open(t);
            await act?.call(t);
            if (shots != null) {
              await t.runAsync(
                () => _save(
                  t,
                  '$shots/${locale.code}-${name.split(' ').first}.png',
                ),
              );
            }
          } finally {
            debugDisableShadows = true;
          }
          final left = _leftovers(t, locale, dataWords);
          expect(left, isEmpty, reason: left.join('\n'));
        });
      }

      // تیاره بڼه له ژبې خپلواکه ده.
      registerPages((name, route, {brightness = Brightness.light, act}) {
        if (brightness == Brightness.dark) return;
        check('$name — $route', (t) => openRoute(t, route), act);
      });
      registerScreens((name, build, {brightness = Brightness.light, act}) {
        if (brightness == Brightness.dark) return;
        check(name, (t) => openScreen(t, build()), act);
      });
    });
  }
}

final _word = RegExp('[\u0620-\u064a\u066e-\u06d3\u06d5\u06fa-\u06ff\u200c]+');

Iterable<String> _split(String s) =>
    _word.allMatches(s).map((m) => m[0]!.replaceAll('\u200c', ''));

/// د ډیټابیس ټولې کلیمې — نومونه، یادښتونه، د کارن خپل متنونه.
Future<Set<String>> _wordsOf(AppDatabase db) async {
  final out = <String>{..._split('د دارالعلوم نور مدرسه مولوي عبدالرحمن نوري')};
  for (final t in db.allTables) {
    final rows = await db
        .customSelect('SELECT * FROM ${t.actualTableName}')
        .get();
    for (final r in rows) {
      for (final v in r.data.values) {
        if (v is! String) continue;
        out.addAll(_split(v));
        for (final m in RegExp('[۰-۹]+').allMatches(v)) {
          out.add(m[0]!);
        }
      }
    }
  }
  await db.close();
  return out;
}

/// هغه کلیمې چې په دې ژبه کې باید نه وي او ډیټا هم نه ده.
List<String> _leftovers(WidgetTester t, AppLocale locale, Set<String> data) {
  final foreign = switch (locale) {
    AppLocale.en => _word,
    AppLocale.ar => RegExp('[ټډړږښځڅڼګېۍپچژگکی]'),
    _ => RegExp('[ټډړږښځڅڼګېۍ]'),
  };
  final eastern = RegExp('[۰-۹٠-٩]+');
  final out = <String>{};
  for (final e in find.byType(RichText, skipOffstage: true).evaluate()) {
    final text = (e.widget as RichText).text.toPlainText();
    // د ژبو لیست هره ژبه په خپل نوم لیکي؛ «بسم الله» هر ځای عربي دی.
    if (AppLocale.values.any((l) => l.label == text)) continue;
    if (locale == AppLocale.en) {
      for (final m in eastern.allMatches(text)) {
        if (!data.contains(m[0])) out.add('${m[0]} ← $text');
      }
    }
    for (final w in _split(text)) {
      // یو توری = د انځور پر ځای د نوم لومړی توری (ډیټا).
      if (w.length < 2 || data.contains(w)) continue;
      if (foreign.hasMatch(w)) out.add('$w ← $text');
    }
  }
  return out.toList();
}

Future<void> _save(WidgetTester t, String path) async {
  RenderObject? box = t.renderObject(find.byType(MaterialApp));
  while (box != null && !box.isRepaintBoundary) {
    box = box.parent;
  }
  // ignore: invalid_use_of_protected_member
  final layer = box!.layer! as OffsetLayer;
  final image = await layer.toImage(box.paintBounds);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(bytes!.buffer.asUint8List());
}
