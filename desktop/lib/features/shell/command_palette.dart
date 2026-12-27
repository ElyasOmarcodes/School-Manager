import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/numerals.dart';
import '../../data/db/database.dart';
import '../../data/repositories/people_search.dart';
import '../../widgets/data_table_view.dart';
import 'nav_items.dart';

/// د چټک لټون یوه پایله.
sealed class PaletteHit {
  const PaletteHit();
}

class PaletteRoute extends PaletteHit {
  final String route;
  final IconData icon;
  final Color color;
  final String title;
  final String hint;
  const PaletteRoute({
    required this.route,
    required this.icon,
    required this.color,
    required this.title,
    required this.hint,
  });
}

class PalettePerson extends PaletteHit {
  final PersonHit person;
  const PalettePerson(this.person);
}

/// د هرې پاڼې نور نومونه — کارن هغه لیکي چې په ژبه يې راځي، نه هغه
/// چې پر منو لیکل شوي.
const Map<String, String> _synonyms = {
  '/students/enroll': 'داخله نوی شاګرد ثبت راجستر',
  '/students/certificates': 'سند تصدیق سه پارچه تبدیلي فراغت شهادتنامه',
  '/students/logs': 'جزا مکافات انضباط اخلاق ناروغي سرغړونه ستاینه',
  '/classes/years': 'ارتقا کال نوی کال تړل فراغت پاس صنف',
  '/attendance': 'غیرحاضر حاضر سکین غیابت',
  '/attendance/holidays': 'رخصتي اختر تقویم غونډه پېښه',
  '/timetable': 'تقسیم اوقات جدول درسونه',
  '/timetable/substitutes': 'عوضي غیرحاضر استاد',
  '/exams': 'نمرې پایلې کارنامه امتحان',
  '/exams/papers': 'سوالونه پوښتنې پارچه امتحان',
  '/hifz': 'قرآن سبق سبقي منزل پاره حافظ',
  '/fees': 'پیسې بل رسید پور پوروړي',
  '/payroll': 'تنخوا معاش بونس',
  '/cash': 'لګښت مصرف عاید مرسته زکات صدقه حساب بیلانس خزانه',
  '/library': 'کتاب',
  '/library/loans': 'امانت کتاب بېرته',
  '/hostel': 'خونه اطاق بستر شپه',
  '/inventory': 'جنس شیان سامان ګدام شمېر',
  '/users/audit': 'تاریخچه لاګ چا کړي',
  '/settings/database': 'بیک اپ بیکاپ backup روغتیا',
  '/settings/school': 'لوګو نوم پته',
  '/settings/modules': 'پټول برخې',
  '/id-cards': 'کارت چاپ qr',
};

List<PaletteRoute> paletteRoutes(List<NavGroup> nav, S s) => [
  for (final g in nav)
    for (final i in g.items) ...[
      if (i.children.isEmpty)
        PaletteRoute(
          route: i.route,
          icon: i.icon,
          color: i.color,
          title: i.label(s),
          hint: i.hint,
        ),
      for (final c in i.children)
        PaletteRoute(
          route: c.route,
          icon: c.icon,
          color: i.color,
          title: c.route == i.route
              ? i.label(s)
              : '${i.label(s)} › ${c.label(s)}',
          hint: c.hint,
        ),
    ],
];

/// د لټون پرتله — د ي/ی، ك/ک، ې او فاصلو له توپیره پرته.
String _norm(String t) => t
    .toLowerCase()
    .replaceAll(RegExp('[يېۍئى]'), 'ی')
    .replaceAll('ك', 'ک')
    .replaceAll('ګ', 'گ')
    .replaceAll(RegExp('[\\s\u200c‌-]+'), ' ')
    .trim();

List<PaletteRoute> matchRoutes(List<PaletteRoute> all, String query) {
  final q = _norm(query);
  if (q.isEmpty) return all;
  int rank(PaletteRoute r) {
    final t = _norm(r.title);
    if (t.startsWith(q) || t.contains('› $q')) return 0;
    if (t.contains(q)) return 1;
    if (_norm(_synonyms[r.route] ?? '').contains(q)) return 2;
    if (_norm(r.hint).contains(q)) return 3;
    return 9;
  }

  final scored = [
    for (final r in all) (r, rank(r)),
  ].where((x) => x.$2 < 9).toList()..sort((a, b) => a.$2.compareTo(b.$2));
  return [for (final x in scored) x.$1];
}

/// **Ctrl+K — هر څه د یوه لیکل په لار.**
///
/// کارن د «شاګرد احمد» یا «معاش» لیکي او Enter وهي. دا هغه لار ده چې
/// یو نوی کارن هېڅکله نه ورکېږي: که پوه نه شي چې یو شی چېرته دی،
/// نوم يې لیکي.
Future<PaletteHit?> showCommandPalette(
  BuildContext context, {
  required List<NavGroup> nav,
  required AppDatabase? db,
  required bool canSeeStudents,
  required bool canSeeStaff,
}) => showDialog<PaletteHit>(
  context: context,
  barrierColor: Colors.black.withValues(alpha: 0.35),
  builder: (_) => _Palette(
    nav: nav,
    db: db,
    kinds: {
      if (canSeeStudents) 'student',
      if (canSeeStaff) ...{'teacher', 'staff'},
    },
  ),
);

class _Palette extends StatefulWidget {
  final List<NavGroup> nav;
  final AppDatabase? db;
  final Set<String> kinds;
  const _Palette({required this.nav, required this.db, required this.kinds});

  @override
  State<_Palette> createState() => _PaletteState();
}

class _PaletteState extends State<_Palette> {
  final _c = TextEditingController();
  final _scroll = ScrollController();
  List<PersonHit> _people = const [];
  int _at = 0;
  Timer? _t;

  @override
  void dispose() {
    _t?.cancel();
    _c.dispose();
    _scroll.dispose();
    super.dispose();
  }

  List<PaletteHit> _hits(S s) {
    final routes = matchRoutes(paletteRoutes(widget.nav, s), _c.text);
    final empty = _c.text.trim().isEmpty;
    return [
      for (final p in _people) PalettePerson(p),
      ...routes.take(empty ? 40 : 12),
    ];
  }

  void _changed(String q) {
    setState(() => _at = 0);
    _t?.cancel();
    final db = widget.db;
    if (db == null || q.trim().length < 2 || widget.kinds.isEmpty) {
      setState(() => _people = const []);
      return;
    }
    _t = Timer(const Duration(milliseconds: 140), () async {
      final r = await PeopleSearch(
        db,
      ).find(q, kinds: widget.kinds, limit: 5, activeOnly: false);
      if (mounted) setState(() => _people = r);
    });
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final hits = _hits(S.of(context));
    if (e.logicalKey == LogicalKeyboardKey.arrowDown) {
      _move(1, hits.length);
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.arrowUp) {
      _move(-1, hits.length);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _move(int by, int n) {
    if (n == 0) return;
    setState(() => _at = (_at + by).clamp(0, n - 1));
    if (_scroll.hasClients) {
      _scroll.jumpTo(
        (_at * 52.0 - 160).clamp(0, _scroll.position.maxScrollExtent),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = S.of(context);
    final l = s.locale;
    final hits = _hits(s);

    return Align(
      alignment: const Alignment(0, -0.55),
      child: Material(
        color: p.surface,
        elevation: 24,
        shadowColor: Colors.black.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: 620,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Focus(
                onKeyEvent: _key,
                child: TextField(
                  controller: _c,
                  autofocus: true,
                  onChanged: _changed,
                  onSubmitted: (_) {
                    if (hits.isNotEmpty) {
                      Navigator.of(context).pop(hits[_at]);
                    }
                  },
                  style: TextStyle(fontSize: 16, color: p.ink),
                  decoration: const InputDecoration(
                    hintText: 'د شاګرد، استاد، پاڼې یا کار نوم ولیکئ…',
                    prefixIcon: Icon(Icons.search_rounded, size: 21),
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 19,
                    ),
                  ),
                ),
              ),
              Divider(height: 1, color: p.line),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420),
                child: hits.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(34),
                        child: Text(
                          'هېڅ ونه موندل شول.',
                          style: TextStyle(color: p.muted),
                        ),
                      )
                    : ListView.builder(
                        controller: _scroll,
                        shrinkWrap: true,
                        padding: const EdgeInsets.all(8),
                        itemCount: hits.length,
                        itemExtent: 52,
                        itemBuilder: (context, i) => _row(hits[i], i, p, l),
                      ),
              ),
              Divider(height: 1, color: p.line),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 9,
                ),
                child: Row(
                  children: [
                    _k('↑↓', p),
                    Text(
                      '  ټاکل',
                      style: TextStyle(fontSize: 11.5, color: p.muted),
                    ),
                    const SizedBox(width: 16),
                    _k('Enter', p),
                    Text(
                      '  پرانیستل',
                      style: TextStyle(fontSize: 11.5, color: p.muted),
                    ),
                    const SizedBox(width: 16),
                    _k('Esc', p),
                    Text(
                      '  بندول',
                      style: TextStyle(fontSize: 11.5, color: p.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _k(String t, AppPalette p) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: p.surfaceAlt,
      borderRadius: BorderRadius.circular(5),
      border: Border.all(color: p.line),
    ),
    child: Text(t, style: TextStyle(fontSize: 10.5, color: p.inkSoft)),
  );

  Widget _row(PaletteHit h, int i, AppPalette p, AppLocale l) {
    final on = i == _at;
    final (Widget lead, String title, String sub, String tag) = switch (h) {
      PaletteRoute() => (
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: h.color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(h.icon, size: 16, color: h.color),
        ),
        h.title,
        h.hint,
        'پاڼه',
      ),
      PalettePerson(person: final x) => (
        AvatarCell(name: x.name, photoPath: x.photoPath),
        x.name,
        '${x.detail} · ${l.num(x.code)}',
        switch (x.kind) {
          'student' => 'شاګرد',
          'teacher' => 'استاد',
          _ => 'کارمند',
        },
      ),
    };
    return InkWell(
      onTap: () => Navigator.of(context).pop(h),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: on ? AppColors.primary.withValues(alpha: 0.09) : null,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            lead,
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: p.ink,
                    ),
                  ),
                  if (sub.isNotEmpty)
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: p.muted),
                    ),
                ],
              ),
            ),
            Text(tag, style: TextStyle(fontSize: 11, color: p.faint)),
          ],
        ),
      ),
    );
  }
}
