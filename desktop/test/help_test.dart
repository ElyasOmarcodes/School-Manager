import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// **لارښود باید رښتیا ووايي.** هر نوم چې د پاڼې لارښود يې په «…» کې
/// یادوي، باید د **هماغې پاڼې** په کوډ کې د یوې تڼۍ یا سرلیک متن وي.
/// پخوا يې د «ټول حاضر» تڼۍ یادوله چې هېڅ نه وه.
void main() {
  // د لیکنې مفهومونه، نه تڼۍ.
  const concepts = {'ناستو'};

  // پاڼه ← د کوډ پوښۍ. اوږد مسیر لومړی.
  const folders = {
    '/messages/phones': 'link',
    '/students/logs': 'logs',
    '/students/certificates': 'certificates',
    '/classes/years': 'years',
    '/id-cards': 'id_cards',
    '/exams/papers': 'exams',
  };

  test('د لارښود هر «نوم» په هماغه پاڼه کې شته', () {
    String read(File f) => f
        .readAsLinesSync()
        .where((l) => !l.trimLeft().startsWith('//'))
        .join('\n')
        .replaceAll(RegExp(r"'\s*\n\s*'"), '');
    String dir(String name) => Directory('lib/features/$name')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .map(read)
        .join('\n');
    // هغه متنونه چې هر ځای راځي: ژباړې، منو، د فلټر کرښه.
    final shared = [
      'lib/core/l10n/strings.dart',
      'lib/features/shell/nav_items.dart',
      'lib/widgets/filter_bar.dart',
    ].map((p) => read(File(p))).join('\n');

    final missing = <String>[];
    var checked = 0;
    String? route;
    final help = read(File('lib/features/shell/help_content.dart'));
    for (final line in help.split('\n')) {
      route = RegExp(r"^\s*'(/[^']*)'").firstMatch(line)?[1] ?? route;
      if (route == null) continue;
      final folder =
          folders.entries
              .where((e) => route!.startsWith(e.key))
              .firstOrNull
              ?.value ??
          route.split('/')[1];
      final page = shared + dir(folder);
      for (final m in RegExp('«([^»]+)»').allMatches(line)) {
        if (concepts.contains(m[1])) continue;
        checked++;
        if (!page.contains(m[1]!)) missing.add('$route: «${m[1]}»');
      }
    }
    expect(checked, greaterThan(40));
    expect(missing, isEmpty);
  });
}
