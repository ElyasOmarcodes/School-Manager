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
import '../../core/l10n/tr.dart';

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

  /// یو کار (لکه «فیس اخیستل») — نه یوه پاڼه.
  final bool isAction;
  const PaletteRoute({
    required this.route,
    required this.icon,
    required this.color,
    required this.title,
    required this.hint,
    this.isAction = false,
  });
}

class PalettePerson extends PaletteHit {
  final PersonHit person;
  const PalettePerson(this.person);
}

/// د هرې پاڼې نور نومونه — کارن هغه لیکي چې په ژبه يې راځي، نه هغه
/// چې پر منو لیکل شوي.
Map<String, String> get _synonyms => {
  '/students/enroll': tr('داخله نوی شاګرد ثبت راجستر'),
  '/students/certificates': tr('سند تصدیق سه پارچه تبدیلي فراغت شهادتنامه'),
  '/students/logs': tr('جزا مکافات انضباط اخلاق ناروغي سرغړونه ستاینه'),
  '/classes/years': tr('ارتقا کال نوی کال تړل فراغت پاس صنف'),
  '/attendance': tr('غیرحاضر حاضر سکین غیابت'),
  '/attendance/holidays': tr('رخصتي اختر تقویم غونډه پېښه'),
  '/timetable': tr('تقسیم اوقات جدول درسونه'),
  '/timetable/substitutes': tr('عوضي غیرحاضر استاد'),
  '/exams': tr('نمرې پایلې کارنامه امتحان'),
  '/exams/papers': tr('سوالونه پوښتنې پارچه امتحان'),
  '/hifz': tr('قرآن سبق سبقي منزل پاره حافظ'),
  '/fees': tr('پیسې بل رسید پور پوروړي'),
  '/payroll': tr('تنخوا معاش بونس'),
  '/cash': tr('لګښت مصرف عاید مرسته زکات صدقه حساب بیلانس خزانه'),
  '/library': tr('کتاب'),
  '/library/loans': tr('امانت کتاب بېرته'),
  '/hostel': tr('خونه اطاق بستر شپه'),
  '/inventory': tr('جنس شیان سامان ګدام شمېر'),
  '/users/audit': tr('تاریخچه لاګ چا کړي'),
  '/messages/phones': tr('اپ موبایل والدین کور qr نښلول وای فای انټرنټ اړیکه'),
  '/settings/database': tr('بیک اپ بیکاپ backup روغتیا'),
  '/settings/school': tr('لوګو نوم پته'),
  '/settings/modules': tr('پټول برخې'),
  '/id-cards': tr('کارت چاپ qr'),
};

/// **کارونه، نه پاڼې.** کارن په «فیس اخیستل» فکر کوي، نه په «د فیس
/// ماډل». (لار، نښه، نوم، تفصیل، نور نومونه)
List<(String, IconData, String, String, String)> get _actions => [
  (
    '/attendance',
    Icons.how_to_reg_rounded,
    tr('د نن حاضري اخیستل'),
    tr('ناسته پرانیزئ او شاګردان نښه کړئ'),
    tr('حاضر غیرحاضر سکین'),
  ),
  (
    '/students/enroll',
    Icons.person_add_alt_1_rounded,
    tr('نوی شاګرد داخلول'),
    tr('د داخلې فورمه'),
    tr('نوم لیکنه راجستر ثبت'),
  ),
  (
    '/fees',
    Icons.payments_rounded,
    tr('فیس اخیستل'),
    tr('د شاګرد نوم ومومئ او «تادیه» کېکاږئ'),
    tr('پیسې بل رسید تادیه'),
  ),
  (
    '/fees/debtors',
    Icons.money_off_rounded,
    tr('د فیس پوروړي'),
    tr('چا فیس نه دی ورکړی'),
    tr('پور پاتې باقي'),
  ),
  (
    '/cash',
    Icons.receipt_long_rounded,
    tr('لګښت یا عاید ثبتول'),
    tr('د صندوق نوی ثبت'),
    tr('مصرف مرسته زکات خرڅ'),
  ),
  (
    '/payroll',
    Icons.account_balance_wallet_rounded,
    tr('معاش ورکول'),
    tr('د میاشتې د معاشاتو لیست'),
    tr('تنخوا'),
  ),
  (
    '/exams',
    Icons.edit_note_rounded,
    tr('نمرې لیکل'),
    tr('ازموینه پرانیزئ او نمرې ولیکئ'),
    tr('پایلې کارنامه'),
  ),
  (
    '/students/certificates',
    Icons.workspace_premium_rounded,
    tr('سند یا تصدیق ورکول'),
    tr('تصدیق‌پاڼه، سه‌پارچه، د فراغت سند'),
    tr('شهادتنامه تبدیلي'),
  ),
  (
    '/library/loans',
    Icons.menu_book_rounded,
    tr('کتاب په امانت ورکول'),
    tr('یا امانت بېرته اخیستل'),
    tr('کتابتون'),
  ),
  (
    '/settings/database',
    Icons.backup_rounded,
    tr('بیک‌اپ اخیستل'),
    tr('د ټولې ډیټا خوندي کاپي'),
    tr('backup ساتل خوندي'),
  ),
];

/// هغه کارونه چې دا کارن يې کولی شي — یعنې پاڼه يې په خپل منو کې لري.
List<PaletteRoute> paletteActions(List<NavGroup> nav) {
  final color = <String, Color>{
    for (final g in nav)
      for (final i in g.items) ...{
        i.route: i.color,
        for (final c in i.children) c.route: i.color,
      },
  };
  String page(String r) => r == '/fees/debtors' ? '/fees' : r;
  return [
    for (final (route, icon, title, hint, _) in _actions)
      if (color.containsKey(page(route)))
        PaletteRoute(
          route: route,
          icon: icon,
          color: color[page(route)]!,
          title: title,
          hint: hint,
          isAction: true,
        ),
  ];
}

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
    final other = r.isAction
        ? _actions.firstWhere((a) => a.$3 == r.title).$5
        : _synonyms[r.route] ?? '';
    if (_norm(other).contains(q)) return 2;
    if (_norm(r.hint).contains(q)) return 3;
    return 9;
  }

  final scored = [
    for (final r in all) (r, rank(r)),
  ].where((x) => x.$2 < 9).toList();
  // د Dart ترتیب «ثابت» نه دی — نو په برابرو کې اصلي ځای پرېکړه کوي،
  // که نه، هر ځل به لیست بل ډول و.
  final at = {for (final (i, x) in scored.indexed) x.$1: i};
  scored.sort((a, b) {
    final c = a.$2.compareTo(b.$2);
    return c != 0 ? c : at[a.$1]!.compareTo(at[b.$1]!);
  });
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
    final routes = matchRoutes([
      ...paletteActions(widget.nav),
      ...paletteRoutes(widget.nav, s),
    ], _c.text);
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
                  decoration: InputDecoration(
                    hintText: tr('د شاګرد، استاد، پاڼې یا کار نوم ولیکئ…'),
                    prefixIcon: const Icon(Icons.search_rounded, size: 21),
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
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
                          tr('هېڅ ونه موندل شول.'),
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
                    // نښې، نه توري — Vazirmatn د غشو توري نه لري.
                    _key2(p),
                    Text(
                      tr('  ټاکل'),
                      style: TextStyle(fontSize: 11.5, color: p.muted),
                    ),
                    const SizedBox(width: 16),
                    _k('Enter', p),
                    Text(
                      tr('  پرانیستل'),
                      style: TextStyle(fontSize: 11.5, color: p.muted),
                    ),
                    const SizedBox(width: 16),
                    _k('Esc', p),
                    Text(
                      tr('  بندول'),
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

  Widget _key2(AppPalette p) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
    decoration: BoxDecoration(
      color: p.surfaceAlt,
      borderRadius: BorderRadius.circular(5),
      border: Border.all(color: p.line),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.arrow_upward_rounded, size: 11, color: p.inkSoft),
        Icon(Icons.arrow_downward_rounded, size: 11, color: p.inkSoft),
      ],
    ),
  );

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
        h.isAction ? tr('کار') : tr('پاڼه'),
      ),
      PalettePerson(person: final x) => (
        AvatarCell(name: x.name, photoPath: x.photoPath),
        x.name,
        '${x.detail} · ${l.serial(x.code)}',
        switch (x.kind) {
          'student' => tr('شاګرد'),
          'teacher' => tr('استاد'),
          _ => tr('کارمند'),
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
