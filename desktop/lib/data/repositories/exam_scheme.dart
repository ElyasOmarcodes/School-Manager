import 'dart:convert';
import '../../core/l10n/tr.dart';

/// **د ازموینو طرحه — اداره څو ډوله ازموینې لري او هره څو نمرې ده.**
///
/// د افغانستان په تعلیمي نصاب کې د کال نمره له ۱۰۰ څخه ده: څلورنیم‌میاشتنۍ
/// ۴۰ + کلنۍ ۶۰. میاشتنۍ او کوچنۍ ازموینې د ادارې خپله خوښه ده او تلواله
/// په کلنۍ نمره کې نه شمېرل کېږي. هر ډول بدلېدی او زیاتېدی شي.
class ExamKind {
  /// هغه کلی چې په `exams.exam_type` کې ساتل کېږي — هېڅکله نه بدلېږي،
  /// که څه هم نوم بدل شي.
  final String key;
  final String _name;

  /// تلواله نومونه په روانه ژبه ښکاري؛ د ادارې خپل نوم همداسې پاتې کېږي.
  String get name => trData(_name);

  /// د هر مضمون بشپړه نمره.
  final int fullMark;

  /// د کال په نمره کې شمېرل کېږي؟
  final bool counts;

  const ExamKind({
    required this.key,
    required String name,
    required this.fullMark,
    this.counts = false,
  }) : _name = name;

  /// د کال په ۱۰۰ کې ونډه — `exams.weight_percent`.
  int get weight => counts ? fullMark : 0;

  /// تلوالې څلور ډولونه نه ړنګېږي (زړې ازموینې پرې تکیه دي).
  bool get isBuiltIn => ExamScheme.standard.kinds.any((k) => k.key == key);

  ExamKind copyWith({String? name, int? fullMark, bool? counts}) => ExamKind(
    key: key,
    name: name ?? this.name,
    fullMark: fullMark ?? this.fullMark,
    counts: counts ?? this.counts,
  );
}

class ExamScheme {
  final List<ExamKind> kinds;

  /// د بریا حد، په سلنه: ۴۰٪ — نو په ۴۰ کې ۱۶ او په ۶۰ کې ۲۴.
  final int passPercent;

  /// «ممتاز» له کومې سلنې پیلېږي؟
  final int topPercent;

  const ExamScheme({
    required this.kinds,
    this.passPercent = 40,
    this.topPercent = 90,
  });

  static const standard = ExamScheme(
    kinds: [
      ExamKind(
        key: 'midterm',
        name: 'څلورنیم‌میاشتنۍ',
        fullMark: 40,
        counts: true,
      ),
      ExamKind(key: 'final', name: 'کلنۍ', fullMark: 60, counts: true),
      ExamKind(key: 'monthly', name: 'میاشتنۍ', fullMark: 20),
      ExamKind(key: 'quiz', name: 'کوچنۍ', fullMark: 10),
    ],
  );

  List<ExamKind> get counted => [
    for (final k in kinds)
      if (k.counts) k,
  ];

  /// د کال بشپړه نمره — باید ۱۰۰ وي، خو اداره واکمنه ده.
  int get yearTotal => counted.fold(0, (a, k) => a + k.fullMark);

  int passMarkFor(int full) => (full * passPercent / 100).round();

  /// یو زوړ یا ړنګ شوی ډول هم نوم لري — پاڼه پرې نه ماتېږي.
  ExamKind kindOf(String key) => kinds.firstWhere(
    (k) => k.key == key,
    orElse: () => ExamScheme.standard.kinds.firstWhere(
      (k) => k.key == key,
      orElse: () => ExamKind(key: '?', name: tr('بله'), fullMark: 100),
    ),
  );

  String nextKey() {
    var i = 1;
    while (kinds.any((k) => k.key == 'c$i')) {
      i++;
    }
    return 'c$i';
  }

  ExamScheme copyWith({
    List<ExamKind>? kinds,
    int? passPercent,
    int? topPercent,
  }) => ExamScheme(
    kinds: kinds ?? this.kinds,
    passPercent: passPercent ?? this.passPercent,
    topPercent: topPercent ?? this.topPercent,
  );

  String toJson() => jsonEncode({
    'pass': passPercent,
    'top': topPercent,
    'kinds': [
      for (final k in kinds)
        {'k': k.key, 'n': k.name, 'f': k.fullMark, if (k.counts) 'c': 1},
    ],
  });

  /// تش، زوړ یا خراب JSON = معیاري طرحه؛ پاڼه باید هېڅکله ونه لوېږي.
  static ExamScheme parse(String? json) {
    if (json == null || json.isEmpty) return standard;
    try {
      final m = jsonDecode(json) as Map<String, dynamic>;
      final kinds = [
        for (final k in (m['kinds'] as List).cast<Map<String, dynamic>>())
          if ((k['k'] as String?)?.isNotEmpty ?? false)
            ExamKind(
              key: k['k'] as String,
              name: (k['n'] as String?)?.trim().isNotEmpty ?? false
                  ? (k['n'] as String).trim()
                  : standard.kindOf(k['k'] as String).name,
              fullMark: ((k['f'] as num?)?.toInt() ?? 100).clamp(1, 1000),
              counts: k['c'] == 1,
            ),
      ];
      if (kinds.isEmpty) return standard;
      return ExamScheme(
        kinds: kinds,
        passPercent: ((m['pass'] as num?)?.toInt() ?? 40).clamp(1, 100),
        topPercent: ((m['top'] as num?)?.toInt() ?? 90).clamp(1, 100),
      );
    } on Object {
      return standard;
    }
  }
}
