@Tags(['screenshots'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_manager_mobile/app.dart';
import 'package:school_manager_mobile/core/tr.dart';

import 'support/screens.dart';

/// د هرې پاڼې پښتو عکس، او درې نمونې په نورو ژبو او تیاره بڼه.
///   flutter test test/screens_test.dart --update-goldens
void main() {
  setUpAll(loadFonts);

  Future<void> shoot(
    WidgetTester t,
    Shot s,
    String file, {
    AppLang lang = AppLang.ps,
    Brightness light = Brightness.light,
  }) async {
    final e = await openShot(t, s, lang: lang, light: light);
    await expectLater(
      find.byType(SchoolApp),
      matchesGoldenFile('screenshots/$file.png'),
    );
    await closeShot(t, e);
  }

  for (final s in shots) {
    testWidgets(s.name, (t) => shoot(t, s, s.name));
  }
  const samples = ['join', 'parent-home-fees', 'parent-days', 'boss-today'];
  for (final s in shots.where((s) => samples.contains(s.name))) {
    for (final l in [AppLang.fa, AppLang.en, AppLang.ar]) {
      testWidgets(
        '${s.name} ${l.name}',
        (t) => shoot(t, s, '${s.name}-${l.name}', lang: l),
      );
    }
    testWidgets(
      '${s.name} تیاره',
      (t) => shoot(t, s, '${s.name}-dark', light: Brightness.dark),
    );
  }
}
