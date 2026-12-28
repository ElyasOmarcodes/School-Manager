import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_manager/core/data/afghanistan.dart';
import 'package:school_manager/core/data/madrasa_curriculum.dart';
import 'package:school_manager/core/l10n/catalog.dart';
import 'package:school_manager/core/l10n/strings.dart';
import 'package:school_manager/core/l10n/tr.dart';
import 'package:school_manager/core/utils/calendars.dart';
import 'package:school_manager/core/utils/money_words.dart';

/// **هر متن په څلورو ژبو.** دا ازموینه ټول کوډ لولي: نوی پښتو متن چې
/// `tr` نه لري، یا ژباړه يې نشته، دلته ناکامېږي — نه د کارن په لاس کې.
void main() {
  final code = _Code()..read();

  test('د کوډ هر tr(…) په کتلاګ کې شته', () {
    final missing = [
      for (final e in code.keys.entries)
        if (!catalog.containsKey(e.key)) '${e.value}: ${e.key}',
    ];
    expect(missing, isEmpty, reason: missing.join('\n'));
    expect(code.dynamicKeys, isEmpty, reason: 'د tr لومړی ارزښت باید متن وي');
    expect(code.keys.length, greaterThan(2500));
  });

  test('هېڅ پښتو متن بې له tr نه دی پاتې', () {
    // دا ارزښتونه وروسته له `tr`/`trData`/`placeName` تېرېږي، یا د ژبې
    // خپل توري دي.
    const data = {
      'lib/core/data/afghanistan.dart',
      'lib/core/data/madrasa_curriculum.dart',
      'lib/core/utils/money_words.dart',
      'lib/core/utils/calendars.dart',
      'lib/core/utils/numerals.dart',
      'lib/core/l10n/script.dart',
      'lib/core/l10n/strings.dart',
      'lib/data/db/seed_names.dart',
    };
    // د پخوانیو کینډیو نومونه، یوازې د پېژندنې لپاره.
    const legacy = 'lib/features/id_cards/card_templates.dart';
    final loose = [
      for (final e in code.raw.entries)
        if (!data.contains(e.value) &&
            e.value != legacy &&
            !catalog.containsKey(e.key))
          '${e.value}: ${e.key}',
    ];
    expect(loose, isEmpty, reason: loose.join('\n'));
  });

  group('کتلاګ', () {
    final slot = RegExp(r'\{(\d+)(?:\|[^{}]*)?\}');
    final named = RegExp(r'\{[a-z_]+\}');
    const langs = ['fa', 'en', 'ar'];
    List<String> of((String, String, String) v) => [v.$1, v.$2, v.$3];

    test('هېڅ تشه ژباړه، او بدلېدونکې برخې یو شان', () {
      final bad = <String>[];
      for (final e in catalog.entries) {
        final want = {for (final m in slot.allMatches(e.key)) m[1]};
        final names = {for (final m in named.allMatches(e.key)) m[0]};
        for (final (i, t) in of(e.value).indexed) {
          final has = {for (final m in slot.allMatches(t)) m[1]};
          final hasNames = {for (final m in named.allMatches(t)) m[0]};
          if ((t.trim().isEmpty && e.key.trim().isNotEmpty) ||
              !_same(want, has) ||
              !_same(names, hasNames)) {
            bad.add('${langs[i]}: ${e.key} → $t');
          }
        }
      }
      expect(bad, isEmpty, reason: bad.join('\n'));
    });

    test('هره ژبه یوازې خپل توري لري', () {
      final pashto = RegExp('[ټډړږښځڅڼګېۍ]');
      final persian = RegExp('[پچژگکی۰-۹]');
      final arabicScript = RegExp('[\u0600-\u06ff]');
      final bad = <String>[];
      for (final e in catalog.entries) {
        final (fa, en, ar) = e.value;
        // د لیک د ازموینې یا تورو نومونه («ي/ی») معاف دي.
        if (e.key == 'پښتو') continue;
        if (pashto.hasMatch(fa)) bad.add('fa: $fa');
        if (pashto.hasMatch(ar) || persian.hasMatch(ar)) bad.add('ar: $ar');
        if (arabicScript.hasMatch(en)) bad.add('en: $en');
      }
      expect(bad, isEmpty, reason: bad.join('\n'));
    });

    test('د جملې دننه «نوم» د هماغې تڼۍ ریښتینی نوم دی', () {
      final bad = <String>[];
      for (final e in catalog.entries) {
        for (final m in RegExp('«([^«»{}]+)»').allMatches(e.key)) {
          final inner = catalog[m[1]!];
          // «هو» د ویندوز تڼۍ ده؛ «غ» دلته د «غلط» توری دی، نه د «غیرحاضر».
          if (inner == null || const {'هو', 'غ'}.contains(m[1])) continue;
          for (final (i, t) in of(e.value).indexed) {
            final want = of(inner)[i];
            if (!t.toLowerCase().contains(want.toLowerCase())) {
              bad.add('${langs[i]} | ${m[1]} → $want | $t');
            }
          }
        }
      }
      expect(bad, isEmpty, reason: bad.join('\n'));
    });
  });

  group('د ډیټا نومونه', () {
    test('درجې، فنون او کتابونه ژباړل شوي دي', () {
      final names = {
        for (final l in madrasaCurriculum) ...[
          l.name,
          for (final s in l.subjects) ...[s.name, s.book],
        ],
        for (final s in schoolSubjectSuggestions) s.name,
        ...jalaliMonths,
        ...hijriMonths,
        ...gregorianMonths,
        ...weekdayNames,
      };
      final missing = names.where((n) => !catalog.containsKey(n)).toList();
      expect(missing, isEmpty, reason: missing.join('\n'));
    });

    test('میاشتې د سم کلیز نومونه لري — «قوس» لیندۍ نه ده', () {
      expect(jalaliMonthName(9, AppLocale.en), 'Qaws');
      expect(jalaliMonthName(10, AppLocale.en), 'Jadi');
      expect(jalaliMonthName(9, AppLocale.ps), 'قوس');
      expect(periodLabel('1405-09', AppLocale.en), 'Qaws 1405');
      expect(periodLabel('1405-08', AppLocale.ar), 'العقرب ١٤٠٥');
    });

    test('د ځایونو نومونه په هره ژبه، خو ارزښت هماغه', () {
      expect(placeName('کابل', AppLocale.en), 'Kabul');
      expect(placeName('ننگرهار', AppLocale.ar), 'ننغرهار');
      expect(placeName('هرات', AppLocale.ar), 'هراة');
      expect(placeName('ننګرهار', AppLocale.en), 'Nangarhar');
      expect(placeName('ژړی', AppLocale.en), 'Zhari');
      expect(placeName('ژړی', AppLocale.fa), 'ژری');
      expect(placeName('کلی زموږ', AppLocale.en), 'کلی زموږ');
      final latin = RegExp(r"^[A-Za-z' \-]+$");
      for (final p in afghanistanProvinces) {
        expect(p.en, matches(latin));
        for (final (name, en) in p.places) {
          expect(en, matches(latin), reason: name);
          expect(
            placeName(name, AppLocale.ar),
            isNot(contains(RegExp('[ټډړږښځڅڼګېۍپچژگکی]'))),
          );
        }
      }
    });

    test('پیسې په الفاظو', () {
      expect(
        moneyWords(1250, AppLocale.en),
        'one thousand two hundred and fifty',
      );
      expect(moneyWords(2005, AppLocale.en), 'two thousand and five');
      expect(moneyWords(21, AppLocale.fa), 'بیست و یک');
      expect(moneyWords(1405, AppLocale.fa), 'یک هزار و چهارصد و پنج');
      expect(moneyWords(3500, AppLocale.ar), 'ثلاثة آلاف وخمسمائة');
      expect(moneyWords(11000, AppLocale.ar), 'أحد عشر ألفًا');
      expect(moneyWords(100000, AppLocale.ar), 'مائة ألف');
      expect(moneyWords(125, AppLocale.ar), 'مائة وخمسة وعشرون');
    });
  });

  test('مفرد او جمع', () {
    expect(fillArgs('{0} {0|student|students}', ['1']), '1 student');
    expect(fillArgs('{0} {0|student|students}', ['12']), '12 students');
    expect(fillArgs('{0} {0|طالب|طلاب|طالبًا}', ['٥']), '٥ طلاب');
    expect(fillArgs('{0} {0|طالب|طلاب|طالبًا}', ['٢٥']), '٢٥ طالبًا');
  });
}

bool _same(Set<Object?> a, Set<Object?> b) =>
    a.length == b.length && a.containsAll(b);

/// د `lib/` ټول متنونه: هغه چې په `tr` کې دي، او هغه چې نه دي.
class _Code extends RecursiveAstVisitor<void> {
  final keys = <String, String>{};
  final raw = <String, String>{};
  final dynamicKeys = <String>[];
  late String _file;

  static const _calls = {'tr', 'trIn', 'trSql'};
  static final _letters = RegExp('[\u0620-\u064a\u066e-\u06d3]{3,}');

  void read() {
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File ||
          !f.path.endsWith('.dart') ||
          f.path.endsWith('.g.dart') ||
          f.path.contains('l10n/catalog')) {
        continue;
      }
      _file = f.path;
      parseString(
        content: f.readAsStringSync(),
        throwIfDiagnostics: false,
      ).unit.accept(this);
    }
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final name = node.methodName.name;
    // د `debugPrint` متن د جوړوونکي لپاره دی، نه د کارن.
    if (name == 'debugPrint') return;
    if (name == 'trAs') {
      final [sense, text, ...] = node.argumentList.arguments;
      keys.putIfAbsent(
        '${(sense as StringLiteral).stringValue}¦'
        '${(text as StringLiteral).stringValue}',
        () => _file,
      );
      return;
    }
    if (_calls.contains(name)) {
      final args = node.argumentList.arguments;
      final key = name == 'trIn' ? args[1] : args.first;
      if (key is StringLiteral) {
        if (key.stringValue case final text?) {
          keys.putIfAbsent(text, () => _file);
        } else if (_file != 'lib/core/l10n/tr.dart') {
          dynamicKeys.add('$_file: $key');
        }
        for (final a in args) {
          if (a != key) a.accept(this);
        }
        return;
      }
    }
    super.visitMethodInvocation(node);
  }

  @override
  void visitAssertStatement(AssertStatement node) {}

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (node.constructorName.type.name.lexeme == 'RegExp') return;
    super.visitInstanceCreationExpression(node);
  }

  void _loose(String text) {
    // د SQL شرح (`-- …`) د پردې متن نه ده.
    final clean = text.replaceAll(RegExp(r'--.*'), '');
    if (_letters.hasMatch(clean) && !clean.startsWith('[')) {
      raw.putIfAbsent(clean, () => _file);
    }
  }

  @override
  void visitAdjacentStrings(AdjacentStrings node) {
    if (node.stringValue case final text?) {
      _loose(text);
    } else {
      super.visitAdjacentStrings(node);
    }
  }

  @override
  void visitSimpleStringLiteral(SimpleStringLiteral node) => _loose(node.value);

  @override
  void visitStringInterpolation(StringInterpolation node) {
    for (final e in node.elements) {
      e is InterpolationString ? _loose(e.value) : e.accept(this);
    }
  }
}
