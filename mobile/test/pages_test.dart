import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_manager_mobile/core/tr.dart';

import 'support/screens.dart';

/// هره پاڼه × هره ژبه × (عادي تلیفون، کوچنی زوړ تلیفون له لوی لیک سره):
/// هېڅ overflow، هېڅ پاتې پښتو متن، سم لوری.
void main() {
  setUpAll(loadFonts);
  for (final lang in AppLang.values) {
    group(lang.name, () {
      for (final s in shots) {
        testWidgets(s.name, (t) async {
          for (final (size, text) in [
            (const Size(390, 844), 1.0),
            (const Size(320, 568), 1.35),
          ]) {
            final e = await openShot(t, s, lang: lang, size: size, text: text);
            expect(t.takeException(), isNull, reason: '$size');
            if (lang != AppLang.ps) {
              expect(leftInPashto(t, lang), isEmpty);
            }
            expect(
              Directionality.of(t.element(find.byType(Scaffold).last)),
              lang.direction,
            );
            await closeShot(t, e);
          }
        });
      }
    });
  }
}
