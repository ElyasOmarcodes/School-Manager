import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:school_manager_mobile/core/words.dart';

/// هر متن په څلورو ژبو — نوی متن چې ژباړه نه لري، دلته ناکامېږي.
void main() {
  final arabic = RegExp('[\u0600-\u06ff]');
  final literal = RegExp(r"'((?:[^'\\]|\\.)*)'");
  final slot = RegExp(r'\{(\d+)(?:\|[^{}]*)?\}');
  final code = {
    for (final f in Directory('lib').listSync(recursive: true))
      if (f is File &&
          f.path.endsWith('.dart') &&
          !f.path.endsWith('words.dart'))
        f.path: f.readAsStringSync(),
  };

  test('هر tr(…) ژباړه لري، او هېڅ متن بې له tr نه دی پاتې', () {
    // د ژبې خپل نومونه او د لټون توري.
    const own = {'lib/core/tr.dart', 'lib/boss/people_page.dart'};
    final call = RegExp(r"\btr\(\s*((?:'(?:[^'\\]|\\.)*'\s*)+)");
    final missing = <String>[];
    var n = 0;
    for (final e in code.entries) {
      var rest = e.value.replaceAll(RegExp(r'^\s*//.*$', multiLine: true), '');
      rest = rest.replaceAllMapped(call, (m) {
        final key = literal.allMatches(m[1]!).map((x) => x[1]).join();
        n++;
        if (!words.containsKey(key)) missing.add('${e.key}: $key');
        return 'tr(';
      });
      if (own.contains(e.key)) continue;
      for (final m in literal.allMatches(rest)) {
        final t = m[1]!;
        if (arabic.hasMatch(t) &&
            RegExp('[\u0620-\u064a\u066e-\u06d3]').hasMatch(t) &&
            !words.containsKey(t)) {
          missing.add('${e.key}: بې tr: $t');
        }
      }
    }
    expect(missing, isEmpty, reason: missing.join('\n'));
    expect(n, greaterThan(300));
  });

  test('هره ژبه خپل توري، او بدلېدونکې برخې یو شان', () {
    final pashto = RegExp('[ټډړږښځڅڼګېۍ]');
    final persian = RegExp('[پچژگکی۰-۹]');
    final bad = <String>[];
    for (final e in words.entries) {
      final (fa, en, ar) = e.value;
      if (pashto.hasMatch(fa)) bad.add('fa: $fa');
      if (pashto.hasMatch(ar) || persian.hasMatch(ar)) bad.add('ar: $ar');
      if (arabic.hasMatch(en)) bad.add('en: $en');
      final want = {for (final m in slot.allMatches(e.key)) m[1]};
      for (final t in [fa, en, ar]) {
        final has = {for (final m in slot.allMatches(t)) m[1]};
        if (t.trim().isEmpty ||
            has.length != want.length ||
            !has.containsAll(want)) {
          bad.add('{}: ${e.key} → $t');
        }
      }
    }
    expect(bad, isEmpty, reason: bad.join('\n'));
  });

  test('بې ځایه پاتې ژباړه نشته', () {
    final all = code.values.join('\n').replaceAll(RegExp(r"'\s*\n\s*'"), '');
    final unused = [
      for (final k in words.keys)
        if (!all.contains("'$k'")) k,
    ];
    expect(unused, isEmpty, reason: unused.join('\n'));
  });
}
