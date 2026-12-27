import '../../core/data/madrasa_curriculum.dart';
import '../../core/l10n/strings.dart';
import '../../core/l10n/tr.dart';
import '../../core/utils/calendars.dart';
import '../../core/utils/numerals.dart';
import '../../features/id_cards/card_templates.dart';
import '../repositories/academic_repository.dart';
import '../repositories/cash_repository.dart';
import '../repositories/exam_scheme.dart';
import '../repositories/fee_repository.dart';
import '../repositories/holiday_repository.dart';
import '../repositories/log_repository.dart';
import '../repositories/message_repository.dart';
import '../repositories/staff_repository.dart';
import 'database.dart';

/// **هغه نومونه چې پروګرام يې پخپله ډیټابیس ته اچوي** — د فیس ډولونه،
/// ناستې، رخصتۍ، مضامین، درجې، د پیغامونو کینډۍ…
///
/// دا د ادارې ډیټا ده (بدلېدی شي)، نو د پردې ژباړه پرې کار نه کوي: په SQL،
/// چاپ او موبایل کې هماغه لیکل شوی متن راځي. نو کله چې ژبه بدله شي،
/// پخپله ډیټابیس کې بدلېږي — **یوازې هغه چې لا د پروګرام خپل متن دی**؛
/// د کارن لیکلی نوم هېڅکله نه لمسېږي.
///
/// `schools.names_locale` یاد ساتي چې اوسني نومونه په کومه ژبه دي؛ که د
/// پروګرام له ژبې سره یو وي، هېڅ نه کېږي.
abstract final class SeedNames {
  /// هره ستنه **یوازې خپل** تیار نومونه پېژني. که ټول قاموس کارول شوی
  /// وای، د ګدام د «بسته» واحد (د کارن لیکلی) به په «بند» بدل شوی و —
  /// ځکه چې په دري کې «بسته» د «بند» ژباړه ده.
  static final Map<(String, String), List<String> Function()> _columns = {
    ('grades', 'name'): () => [
      for (final l in madrasaCurriculum) tr(l.name),
      ...schoolGradeNames,
    ],
    ('sections', 'name'): () =>
        ['الف', 'ب', 'ج', 'د', 'هـ', 'و'].map(tr).toList(),
    ('subjects', 'name'): _subjects,
    ('subjects', 'book'): () => [
      for (final l in madrasaCurriculum)
        for (final s in l.subjects) tr(s.book),
    ],
    ('library_books', 'category'): _subjects,
    ('fee_types', 'name'): () => [for (final f in FeeRepository.seed) f.$1],
    ('cash_categories', 'name'): () => [
      for (final c in CashRepository.seed) c.$1,
    ],
    ('attendance_sessions', 'name'): () => [tr('د ورځې حاضري')],
    ('holidays', 'name'): () => [for (final h in HolidayRepository.seed) h.$1],
    ('time_slots', 'name'): () => [
      tr('تفریح'),
      for (var i = 1; i <= 14; i++) slotName(i),
    ],
    ('exams', 'name'): () => const [],
    ('message_templates', 'title'): () => [
      for (final m in builtInTemplates) m.title,
    ],
    ('message_templates', 'body'): () => [
      for (final m in builtInTemplates) m.body,
    ],
    ('staff_members', 'department'): () => staffDepartments,
    ('student_logs', 'category'): () => [
      for (final l in logCategories.values) ...l,
    ],
    ('inventory_items', 'unit'): () => [tr('دانه')],
  };

  static List<String> _subjects() => [
    for (final l in madrasaCurriculum)
      for (final s in l.subjects) tr(s.name),
    for (final s in schoolSubjectSuggestions) tr(s.name),
  ];

  static Future<void> sync(AppDatabase db, AppLocale to) async {
    final school = await db
        .customSelect('SELECT id, names_locale AS l FROM schools LIMIT 1')
        .getSingleOrNull();
    if (school == null) return;
    final from = AppLocale.fromCode(school.read<String>('l'));
    if (from == to) return;

    await db.transaction(() async {
      for (final MapEntry(key: (table, column), value: seeds)
          in _columns.entries) {
        final names = _Names(from, to, seeds);
        final rows = await db
            .customSelect(
              'SELECT DISTINCT $column AS v FROM $table '
              "WHERE $column IS NOT NULL AND $column <> ''",
            )
            .get();
        for (final r in rows) {
          final old = r.read<String>('v');
          final fresh = names.of(old);
          if (fresh == null || fresh == old) continue;
          // `OR IGNORE`: که اداره دمخه په نوې ژبه هماغه نوم لیکلی وي.
          await db.customStatement(
            'UPDATE OR IGNORE $table SET $column = ? WHERE $column = ?',
            [fresh, old],
          );
        }
      }
      // تیارې کینډۍ د خپل نوم له مخې پېژندل کېږي؛ دننه متن يې
      // `ensureDefaultTemplates` تازه کوي.
      final cards = await db
          .customSelect(
            'SELECT id, name FROM card_templates WHERE is_built_in = 1',
          )
          .get();
      final names = _Names(
        from,
        to,
        () => [
          for (final a in ['student', 'teacher', 'staff'])
            for (final t in builtInCardTemplates(a)) t.name,
        ],
      );
      for (final c in cards) {
        final fresh = names.of(c.read<String>('name'));
        if (fresh == null) continue;
        await db.customStatement(
          'UPDATE card_templates SET name = ? WHERE id = ?',
          [fresh, c.read<int>('id')],
        );
      }
      await db.customStatement('UPDATE schools SET names_locale = ?', [
        to.code,
      ]);
    });
    db.markTablesUpdated(db.allTables);
  }
}

class _Names {
  final AppLocale from, to;
  final List<String> Function() seeds;
  _Names(this.from, this.to, this.seeds);

  /// هماغه لیست یو ځل په زړه ژبه، یو ځل په نوې — جوړه جوړه.
  late final Map<String, String> _words = () {
    final old = _in(from, seeds), fresh = _in(to, seeds);
    final out = <String, String>{};
    for (final (i, name) in old.indexed) {
      out.putIfAbsent(name, () => fresh[i]);
    }
    return out;
  }();

  static T _in<T>(AppLocale l, T Function() read) {
    final was = appLocale;
    appLocale = l;
    try {
      return read();
    } finally {
      appLocale = was;
    }
  }

  String? of(String text) => _words[text] ?? _exam(text);

  // «کلنۍ ازموینه ۱۴۰۵» → «Annual exam 1405» — نوم يې پروګرام جوړ کړی.
  static const _patterns = [
    'د {0} میاشتنۍ ازموینه',
    '{0} ازموینه — {1}',
    '{0} ازموینه{1}',
  ];

  String? _exam(String text) {
    for (final key in _patterns) {
      final shape = RegExp.escape(trIn(from, key))
          .replaceAll(r'\{0\}\{1\}', '(.+?)((?: [0-9۰-۹٠-٩]+)?)')
          .replaceAll(r'\{0\}', '(.+?)')
          .replaceAll(r'\{1\}', r'(.*)');
      final m = RegExp('^$shape\$').firstMatch(text);
      if (m == null) continue;
      final args = <String>[];
      for (var i = 1; i <= m.groupCount; i++) {
        final part = _phrase(m[i]!);
        if (part == null) break;
        args.add(part);
      }
      if (args.length == m.groupCount) return trIn(to, key, args);
    }
    return null;
  }

  /// د ازموینو د ډولونو نومونه — د «نمرو طرحې» تلوالې.
  late final Map<String, String> _kinds = () {
    List<String> names() => [for (final k in ExamScheme.standard.kinds) k.name];
    return Map.fromIterables(_in(from, names), _in(to, names));
  }();

  /// «کلنۍ»، «عقرب ۱۴۰۵» یا « ۱۴۰۵»؛ که پکې بله کلیمه وي، `null` — دا د
  /// ادارې خپل نوم دی.
  String? _phrase(String text) {
    if (_kinds[text] case final whole?) return whole;
    final out = <String>[];
    for (final w in text.split(' ')) {
      final latin = Numerals.toLatin(w);
      if (w.isEmpty) {
        out.add(w);
      } else if (int.tryParse(latin) != null) {
        out.add(to.num(latin));
      } else if (_months[w] case final month?) {
        out.add(month);
      } else {
        return null;
      }
    }
    return out.join(' ');
  }

  late final Map<String, String> _months = {
    for (final s in CalendarSystem.values)
      for (final (i, name) in monthNames(s, from).indexed)
        name: monthNames(s, to)[i],
  };
}

/// د درسي ساعت نوم: «۱ ساعت»، «Period 1»، «الحصة 1».
String slotName(int i, [AppLocale? locale]) {
  final l = locale ?? appLocale;
  return l == AppLocale.ps ? '$i ساعت' : trIn(l, 'ساعت {0}', [i]);
}
