import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:school_manager/core/l10n/strings.dart';
import 'package:school_manager/data/db/database.dart';
import 'package:school_manager/data/repositories/card_repository.dart';
import 'package:school_manager/core/utils/calendars.dart';
import 'package:school_manager/core/utils/numerals.dart';
import 'package:school_manager/core/widgets/form_kit.dart';
import 'package:school_manager/data/repositories/paper_repository.dart';
import 'package:school_manager/data/repositories/report_repository.dart';
import 'package:school_manager/features/auth/recovery_code.dart';
import 'package:school_manager/features/auth/recovery_dialog.dart';
import 'package:school_manager/features/exams/exam_marks_view.dart';
import 'package:school_manager/features/exams/paper_editor.dart';
import 'package:school_manager/features/id_cards/card_canvas.dart';
import 'package:school_manager/features/id_cards/card_layout.dart';
import 'package:school_manager/features/id_cards/card_pdf.dart';
import 'package:school_link/school_link.dart';
import 'package:school_manager/data/repositories/timetable_repository.dart';
import 'package:school_manager/features/link/link_settings.dart';
import 'package:school_manager/features/link/phones_page.dart';
import 'package:school_manager/features/messages/announce_dialog.dart';
import 'package:school_manager/features/attendance/holidays_page.dart';
import 'package:school_manager/features/attendance/sessions_page.dart';
import 'package:school_manager/features/reports/report_pdf.dart';
import 'package:school_manager/features/shell/sidebar.dart';
import 'package:school_manager/features/timetable/timetable_pdf.dart';
import 'package:school_manager/widgets/filter_bar.dart';

import 'package:sqlite3/sqlite3.dart' show sqlite3;
import '../test/support/phone.dart';
import 'walkthrough_test.dart';

// ── کوچنۍ مرستې ─────────────────────────────────────────────

const _digits = {
  '۰': '0',
  '۱': '1',
  '۲': '2',
  '۳': '3',
  '۴': '4',
  '۵': '5',
  '۶': '6',
  '۷': '7',
  '۸': '8',
  '۹': '9',
};

int? _parse(String s) {
  final latin = s.split('').map((c) => _digits[c] ?? c).join();
  final m = RegExp(r'\d[\d,٬]*').firstMatch(latin);
  return m == null ? null : int.tryParse(m[0]!.replaceAll(RegExp('[,٬]'), ''));
}

/// د «۱۸۲ شاګردان» په څېر لیکنې شمېره.
int? countLabel(String suffix) {
  for (final e in find.byType(Text).evaluate()) {
    final t = (e.widget as Text).data;
    if (t != null && t.trim().endsWith(suffix) && _parse(t) != null) {
      return _parse(t);
    }
  }
  return null;
}

Finder quick(String allLabel) =>
    find.byWidgetPredicate((w) => w is QuickFilter && w.label == allLabel);

Future<void> pickFilter(Walker w, String allLabel, String option) async {
  await w.tap(quick(allLabel), wait: 700);
  await w.tap(find.text(option), wait: 1200, last: true);
}

Future<void> resetFilter(Walker w, String allLabel) async {
  await w.tap(quick(allLabel), wait: 700);
  await w.tap(find.byType(PopupMenuItem<Object>), wait: 1200);
}

Future<int> pdfPages(String path) async {
  final r = await Process.run('pdfinfo', [path]);
  final m = RegExp(r'Pages:\s+(\d+)').firstMatch('${r.stdout}');
  return m == null ? 0 : int.parse(m[1]!);
}

String _east(Object n) => Numerals.toEastern('$n');

/// د نن له میاشتې [by] میاشتې لرې — «قوس ۱۴۰۵» (شمسي).
String _month(int by) => periodLabel(
  shiftPeriod(periodOf(DateTime.now(), CalendarSystem.jalali), by),
  AppLocale.fromCode('ps'),
);

/// ټولې برخې، یا یوازې یوه (`a`…`f`) — هره برخه خپله کاپي او خپل
/// ننوتل لري، نو په جلا پروسو کې یوځای ځغلېدلی شي. `e` = لومړی پیل په
/// تش کمپیوټر کې، او څلور ژبې.
Future<void> runSteps(Walker w, String part) async {
  if (part == 'e') return _firstRun(w);
  if (part == 'all' || part == 'a') await _wrongPassword(w);
  await _login(w);
  final parts = {
    'a': [_dashboard, _students, _studentRecords, _reports],
    'b': [_attendance, _classes, _timetable],
    'c': [_exams, _papers, _finance],
    'd': [_people, _cards, _settings, _backup],
    'f': [_phones],
  };
  for (final e in parts.entries) {
    if (part != 'all' && part != e.key) continue;
    for (final f in e.value) {
      await f(w);
    }
  }
  await _logout(w);
}

// ═══════════════════════════════════════════════════════════
//  لومړی پیل: تش کمپیوټر ← معرفي ← ډاشبورډ
// ═══════════════════════════════════════════════════════════
Future<void> _firstRun(Walker w) async {
  final home = Platform.environment['HOME']!;
  final folder = '$home/School Manager';
  late String code;

  await w.step('پیل', 'معرفي پخپله خوځېږي', (r) async {
    w.expect(r, w.has('ښه راغلاست'), 'د معرفي پاڼه');
    w.expect(r, w.has('حاضري په یوه سکین'), 'لومړۍ صحنه');
    await w.waitFor(find.text('کور هر چېرته وي، خبر ورته رسېږي'), ms: 9000);
    await w.settle(4600);
    w.expect(r, w.has('د رخصتۍ غوښتنه'), 'دویمه صحنه روانه ده');
  });

  await w.step('پیل', 'ژبه سمدلاسه بدلېږي — پیل په انګلیسي', (r) async {
    await w.tapText('English', wait: 900);
    w.expect(r, w.has("Let's get started"), 'انګلیسي');
    w.expect(
      r,
      Directionality.of(w.t.element(find.byType(FilledButton).first)) ==
          TextDirection.ltr,
      'له کیڼ لوري',
    );
    w.expect(r, w.has('School Manager'), 'معرفي هم انګلیسي شوه');
    w.expect(
      r,
      !w.has('کور هر چېرته وي، خبر ورته رسېږي'),
      'د صحنې سرلیک په پخوانۍ ژبه نه دی پاتې',
    );
    await w.settle(1200); // د پردې عکس له پروګرامه یو څه وروسته وي.
    await w.shot('intro-en');
    await w.tapText('پښتو', wait: 900);
    w.expect(r, w.has('راځئ پیل يې کړو'), 'بېرته پښتو');
  });

  await w.step('پیل', 'ځای پخپله وړاندې شوی', (r) async {
    await w.tapText('راځئ پیل يې کړو', wait: 900);
    w.expect(r, w.hasPart(folder), 'ډیټابیس: $folder');
    w.expect(r, w.hasPart('$folder/Backup'), 'بیک‌اپ د هغې تر څنګ');
    w.expect(r, !Directory(folder).existsSync(), 'لا هېڅ نه دي جوړ شوي');
  });

  await w.step('پیل', 'د ښوونځي پېژندنه', (r) async {
    await w.tap(w.button('بل'), wait: 900);
    await w.enter(w.field('د ښوونځي یا مدرسې نوم'), 'د رڼا مدرسه');
    await w.tapText('مدرسه', wait: 500);
  });

  await w.step('پیل', 'د مدیر حساب، بیا ډیټابیس جوړېږي', (r) async {
    await w.tap(w.button('بل'), wait: 900);
    await w.enter(w.field('بشپړ نوم'), 'احمد شاه');
    await w.enter(w.field('پاسورډ'), 'maktab-1405');
    await w.enter(w.field('پاسورډ بیا ولیکئ'), 'maktab-1405');
    await w.tap(w.button('پای'), wait: 1500);
    await w.waitFor(find.byType(RecoveryCodeBox), ms: 20000);
    code = w.t
        .widgetList<SelectableText>(find.byType(SelectableText))
        .map((x) => x.data ?? '')
        .firstWhere(RecoveryCode.complete);
    w.dbPath = '$folder/school.db';
    w.expect(r, File(w.dbPath).existsSync(), 'فایل شته');
    w.expect(r, w.count('SELECT COUNT(*) FROM app_users') == 1, 'یو مدیر');
    w.expect(r, w.count('SELECT COUNT(*) FROM grades') > 5, 'درجې چمتو');
    w.expect(
      r,
      w.count(
            'SELECT COUNT(*) FROM schools WHERE recovery_hash IS NOT NULL '
            "AND kind = 'madrasa'",
          ) ==
          1,
      'مدرسه؛ د کوډ یوازې hash',
    );
  });

  await w.step('پیل', 'د کوډ چاپ', (r) async {
    await w.tapText('چاپ', wait: 600);
    w.expect(r, await w.printed('recovery') == 1, 'یوه پاڼه');
  });

  await w.step('ننوتل', 'هېر شوی پاسورډ: له کوډ سره نوی', (r) async {
    await w.tapText('کوډ مې وساته — ننوتلو ته', wait: 1200);
    w.expect(r, w.has('admin'), 'کارن‌نوم دمخه ډک دی');
    w.expect(r, w.has('د رڼا مدرسه'), 'د مدرسې نوم');
    await w.tapText('پاسورډ مو هېر شوی؟', wait: 900);
    final boxes = find.descendant(
      of: find.byType(AppDialog),
      matching: find.byType(TextField),
    );
    await w.enter(boxes.at(0), code.toLowerCase());
    await w.enter(boxes.at(1), 'nawai-9876');
    await w.enter(boxes.at(2), 'nawai-9876');
    await w.save(wait: 1500);
    w.expect(r, w.hasPart('پاسورډ بدل شو'), 'پاسورډ بدل شو');
    await w.enter(w.field('پاسورډ'), 'nawai-9876');
    await w.tap(w.button('ننوتل'), wait: 3000);
    w.expect(r, w.has('ډاشبورډ'), 'ډاشبورډ ته ننوت');
  });

  // ── د همدې پروګرام څلور ژبې، له سایډباره تر ډیټابیسه ─────────
  final firstGrade = w.sql('SELECT name FROM grades ORDER BY id LIMIT 1');
  for (final (l, pages) in const [
    ('English', ['Students', 'Classes', 'Timetable', 'Exams', 'Settings']),
    ('العربية', ['الطلاب', 'الصفوف', 'الجدول الدراسي', 'الامتحانات']),
    ('دری', ['شاگردان', 'صنف‌ها', 'تقسیم اوقات', 'امتحانات']),
  ]) {
    await w.step('ژبه', '$l — پنځه پاڼې بې تېروتنې', (r) async {
      await w.tapIcon(Icons.language_rounded, wait: 700);
      await w.tapText(l, wait: 1500, last: true);
      for (final page in pages) {
        await w.nav(page);
        await w.shot('$l-$page');
      }
      w.expect(
        r,
        w.sql('SELECT name FROM grades ORDER BY id LIMIT 1') != firstGrade,
        'د درجو نومونه هم وژباړل شول',
      );
    });
  }
  await w.step('ژبه', 'بېرته پښتو — نومونه لکه د مخه', (r) async {
    await w.tapIcon(Icons.language_rounded, wait: 700);
    await w.tapText('پښتو', wait: 1500, last: true);
    w.expect(
      r,
      w.sql('SELECT name FROM grades ORDER BY id LIMIT 1') == firstGrade,
      'اصلي نومونه',
    );
  });
}

Future<void> _wrongPassword(Walker w) async {
  // ═════════════ ننوتل ═════════════
  await w.step('ننوتل', 'غلط پاسورډ رد کېږي', (r) async {
    await w.enter(w.field('کارن نوم'), 'admin');
    await w.enter(w.field('پاسورډ'), 'wrong-pass');
    await w.tapText('ننوتل', wait: 1800);
    w.expect(r, w.has('کارن نوم'), 'د ننوتلو پاڼه پاتې شوه');
    w.expect(r, w.hasPart('سم نه'), 'د تېروتنې پیغام');
  });
}

Future<void> _login(Walker w) async {
  await w.step('ننوتل', 'سم پاسورډ ننباسي', (r) async {
    await w.enter(w.field('کارن نوم'), 'admin');
    await w.enter(w.field('پاسورډ'), 'admin123');
    await w.tapText('ننوتل', wait: 3000);
    w.expect(r, !w.has('کارن نوم'), 'ډاشبورډ ته ننوت');
    w.expect(r, find.text('ډاشبورډ').evaluate().isNotEmpty, 'سایډبار ښکاري');
  });
}

// ═══════════════════════════════════════════════════════════
//  ډاشبورډ
// ═══════════════════════════════════════════════════════════
Future<void> _dashboard(Walker w) async {
  await w.step('ډاشبورډ', 'د «شاګردان» کارت لیست ته وړي، شمېر سم دی', (
    r,
  ) async {
    await w.nav('ډاشبورډ');
    final n = w.count(
      "SELECT COUNT(*) FROM students WHERE status = 'active' "
      'AND deleted_at IS NULL',
    );
    w.expect(r, w.has(_east(n)), 'پر کارت $n شاګردان');
    await w.tap(
      find.byWidgetPredicate((x) => x is Text && x.data == 'شاګردان').last,
      wait: 1500,
    );
    w.expect(r, countLabel('شاګردان') == n, 'په لیست کې هم $n');
  });
  await w.step('ډاشبورډ', 'چټک لټون (Ctrl+K) شاګرد مومي', (r) async {
    await w.nav('ډاشبورډ');
    await w.tapText('شاګرد، پاڼه، کار…', wait: 900);
    await w.enter(find.byType(TextField).last, 'سوالیه');
    await w.settle(700);
    w.expect(r, w.hasPart('د سوالیه پاڼې جوړول'), 'پاڼه وموندل شوه');
    await w.esc();
  });
  await w.step('ډاشبورډ', 'د هرې پاڼې مرسته', (r) async {
    await w.tap(find.byIcon(Icons.help_outline_rounded), wait: 900);
    w.expect(
      r,
      find.byTooltip('بندول').evaluate().isNotEmpty,
      'مرسته پرانیستل شوه',
    );
    await w.esc();
  });
}

// ═══════════════════════════════════════════════════════════
//  شاګردان
// ═══════════════════════════════════════════════════════════
Future<void> _students(Walker w) async {
  // ═════════════ شاګردان ═════════════
  int? all;
  await w.step('شاګردان', 'لیست او شمېر', (r) async {
    await w.nav('شاګردان');
    all = countLabel('شاګردان');
    w.expect(r, (all ?? 0) > 0, 'شمېر: $all');
  });

  await w.step('شاګردان', 'لټون په نوم', (r) async {
    final f = find.byWidgetPredicate(
      (x) => x is TextField && (x.decoration?.hintText ?? '').startsWith('نوم'),
    );
    await w.enter(f, 'احمد');
    await w.settle(900);
    final n = countLabel('شاګردان');
    w.expect(r, n != null && n < (all ?? 0) && n > 0, 'لټون شمېر کم کړ: $n');
    await w.enter(f, '');
    await w.settle(900);
    w.expect(r, countLabel('شاګردان') == all, 'پاکول بېرته ټول راوړل');
  });

  await w.step('شاګردان', 'د درجې فلټر او بېرته «ټول»', (r) async {
    await w.tap(quick('ټولې درجې'), wait: 700);
    await w.tap(find.byType(PopupMenuItem<Object>).at(1), wait: 1300);
    final n = countLabel('شاګردان');
    w.expect(r, n != null && n < (all ?? 0), 'فلټر شمېر کم کړ: $n');
    await resetFilter(w, 'ټولې درجې');
    w.expect(r, countLabel('شاګردان') == all, '«ټول» فلټر پاک کړ');
  });

  await w.step('شاګردان', 'پرمختللي فلټرونه: لوګر ← محمد آغه', (r) async {
    await w.tapText('پرمختللي فلټرونه', wait: 900);
    await w.tap(quick('ټول ولایتونه'), wait: 800);
    final lg = find.byWidgetPredicate(
      (x) => x is Text && (x.data == 'لوګر' || x.data == 'لوگر'),
    );
    await w.tap(lg, wait: 1300, last: true);
    final logar = countLabel('شاګردان');
    w.expect(r, (logar ?? 0) > 0, 'د لوګر شاګردان: $logar');
    await w.tap(quick('ټولې ولسوالۍ'), wait: 800);
    final opt = find.textContaining('محمد');
    await w.tap(opt, wait: 1300, last: true);
    final n = countLabel('شاګردان');
    w.expect(r, (n ?? 0) > 0 && n! <= logar!, 'محمد آغه: $n');
  });

  await w.step('شاګردان', 'د پروفایل فلټر (تکمیل/نیمګړي)', (r) async {
    await resetFilter(w, 'ټول ولایتونه');
    await pickFilter(w, 'ټول پروفایلونه', 'تکمیل شوي پروفایلونه');
    final full = countLabel('شاګردان') ?? 0;
    await resetFilter(w, 'ټول پروفایلونه');
    await w.tap(quick('ټول پروفایلونه'), wait: 700);
    await w.tap(find.byType(PopupMenuItem<Object>).last, wait: 1300);
    final part = countLabel('شاګردان') ?? 0;
    w.expect(r, full + part == all, 'تکمیل $full + نیمګړي $part = $all');
    await resetFilter(w, 'ټول پروفایلونه');
  });

  final first = w.sql(
    'SELECT first_name || CASE WHEN last_name IS NULL THEN '
    "'' ELSE ' ' || last_name END FROM students WHERE deleted_at IS NULL "
    "AND status = 'active' ORDER BY id LIMIT 1",
  );
  await w.step('شاګردان', 'د شاګرد بشپړه دوسیه — هر ټب', (r) async {
    final f = find.byWidgetPredicate(
      (x) => x is TextField && (x.decoration?.hintText ?? '').startsWith('نوم'),
    );
    await w.enter(f, '$first');
    await w.settle(900);
    await w.tap(find.text('$first'), wait: 1800, last: true);
    for (final tab in const [
      'ازموینې',
      'فیس',
      'حفظ',
      'یادښتونه',
      'نور او تاریخچه',
      'پېژندنه او حاضري',
    ]) {
      await w.tap(find.text(tab), wait: 900, last: true);
      if (tab == 'ازموینې') {
        w.expect(r, w.hasPart('کلنۍ ازموینه'), 'د ازموینو پایلې');
      }
    }
    w.expect(r, w.hasPart('ولد '), 'د پلار نوم');
  });

  await w.step('شاګردان', 'د تلیفون لوی عکس — کوچنی شو، «لغوه» يې نه ورکوي', (
    r,
  ) async {
    final phone = File('${w.out.path}/phone.jpg');
    final big = img.Image(width: 4000, height: 3000);
    for (final px in big) {
      px.setRgb(40 + px.x * 180 ~/ 4000, 90 + px.y * 120 ~/ 3000, 170);
    }
    phone.writeAsBytesSync(img.encodeJpg(big, quality: 95));
    const q =
        "SELECT photo_path FROM students WHERE deleted_at IS NULL "
        "AND status = 'active' ORDER BY id LIMIT 1";
    final before = '${w.sql(q)}';
    await w.tapText('سمون', wait: 1200);
    w.picker.next = phone.path;
    await w.tap(find.byIcon(Icons.photo_camera_rounded), wait: 900);
    await w.tapText('له فایل څخه', wait: 6000);
    final after = '${w.sql(q)}';
    w.expect(r, after != before && after.endsWith('.jpg'), 'پته ثبت شوه');
    final saved = img.decodeImage(File(after).readAsBytesSync())!;
    w.expect(
      r,
      saved.width == 1067 && saved.height == 800,
      '۴۰۰۰×۳۰۰۰ ← ${saved.width}×${saved.height}',
    );
    await w.tapText('لغوه', wait: 1200);
    w.expect(r, File('${w.sql(q)}').existsSync(), 'له لغوې وروسته هم شته');
  });

  await w.step('شاګردان', 'نوی شاګرد — د داخلې فورم', (r) async {
    await w.nav('شاګردان', 'شاګردان');
    await w.tapText('نوی شاګرد', wait: 1500);
    w.expect(r, w.hasPart('د پلار نوم'), 'فورم پرانیستل شو');
  });
  await w.step('شاګردان', 'نوې نوم لیکنه', (r) async {
    await w.nav('شاګردان', 'نوې نوم لیکنه');
    w.expect(r, w.hasPart('نوم'), 'پاڼه پرانیستل شوه');
  });
}

Future<void> _studentRecords(Walker w) async {
  const who = 'د شاګرد نوم، د پلار نوم یا نمبر…';
  await w.step('سلوک', 'نوی یادښت: شاګرد ← کټګوري ← ثبت', (r) async {
    final n = w.count('SELECT COUNT(*) FROM student_logs');
    await w.nav('شاګردان', 'سلوک او یادښتونه');
    await w.tapText('نوی یادښت', wait: 1000);
    // بې شاګرده ثبت نه کېږي.
    await w.save(wait: 700);
    w.expect(r, w.has('شاګرد وټاکئ.'), 'بې شاګرده ثبت نه شو');
    await w.person(who, 'احمد');
    await w.enter(
      w.field('څه پېښ شول؟ (که کټګوري بس وي، تش يې پرېږدئ)'),
      'E2E ستاینه',
    );
    await w.save();
    w.expect(
      r,
      w.count('SELECT COUNT(*) FROM student_logs') == n + 1,
      'په ډیټابیس کې یو زیات شو',
    );
    w.expect(r, w.hasPart('E2E ستاینه'), 'په لیست کې ښکاري');
  });
  await w.step('اسناد', 'نوی سند: پخپله متن، ګڼه، او چاپ', (r) async {
    final n = w.count('SELECT COUNT(*) FROM certificates');
    await w.nav('شاګردان', 'اسناد');
    await w.tapText('نوی سند', wait: 1000);
    await w.person(who, 'احمد');
    await w.settle(600);
    await w.save(wait: 2000);
    w.expect(
      r,
      w.count('SELECT COUNT(*) FROM certificates') == n + 1,
      'سند ثبت شو',
    );
    final pages = await w.printed('certificate');
    w.expect(r, pages == 1, 'د سند PDF: $pages پاڼه');
  });
  await w.step('حفظ', 'د نن سبق ثبتول', (r) async {
    final n = w.count('SELECT COUNT(*) FROM hifz_records');
    await w.nav('حفظ');
    await w.tapText('ثبت', wait: 1000);
    w.expect(r, w.dialogOpen, 'کړکۍ');
    await w.save();
    w.expect(
      r,
      w.count('SELECT COUNT(*) FROM hifz_records') == n + 1,
      'سبق ثبت شو',
    );
  });
  await w.step('کتابتون', 'امانت ورکول او بېرته راوړل', (r) async {
    const open = 'SELECT COUNT(*) FROM library_loans WHERE returned_on IS NULL';
    final n = w.count(open);
    await w.nav('کتابتون');
    await w.tapText('امانت ورکول', wait: 1000);
    await w.enter(
      w.field('د کتاب نوم…'),
      '${w.sql('SELECT title FROM library_books WHERE deleted_at IS NULL ORDER BY copies DESC LIMIT 1')}',
    );
    await w.settle(700);
    await w.tap(
      find.descendant(
        of: find.byWidgetPredicate(
          (x) => x is LabeledField && x.label == 'کتاب',
        ),
        matching: find.byType(InkWell),
      ),
      wait: 600,
    );
    await w.person('شاګرد، استاد یا کارمند…', 'احمد');
    await w.save();
    w.expect(r, w.count(open) == n + 1, 'امانت ثبت شو');
    await w.nav('کتابتون', 'امانتونه');
    w.expect(r, w.hasPart('احمد'), 'په امانتونو کې ښکاري');
  });
  await w.step('لیلیه', 'نوې خونه', (r) async {
    await w.nav('لیلیه');
    await w.tapText('نوې خونه', wait: 1000);
    await w.enter(w.labeled('د خونې نوم یا نمبر'), 'E2E خونه');
    await w.save();
    w.expect(r, w.hasPart('E2E خونه'), 'خونه په لیست کې ده');
    w.expect(
      r,
      w.count("SELECT COUNT(*) FROM hostel_rooms WHERE name = 'E2E خونه'") == 1,
      'په ډیټابیس کې',
    );
  });
  await w.step('ګدام', 'نوی توکی او لومړنی شمېر', (r) async {
    await w.nav('ګدام');
    await w.tapText('نوی توکی', wait: 1000);
    await w.enter(w.labeled('نوم'), 'E2E توکی');
    await w.enter(w.labeled('اوس څو دي؟'), '۱۲');
    await w.save();
    w.expect(r, w.hasPart('E2E توکی'), 'توکی ښکاري');
    w.expect(
      r,
      w.count(
            'SELECT SUM(quantity) FROM inventory_moves m JOIN inventory_items i '
            "ON i.id = m.item_id WHERE i.name = 'E2E توکی'",
          ) ==
          12,
      'شمېر ۱۲ (ختیځې شمېرې ولوستل شوې)',
    );
  });
}

// ═══════════════════════════════════════════════════════════
//  حاضري، کلیز، اجازت
// ═══════════════════════════════════════════════════════════
Future<void> _attendance(Walker w) async {
  await w.step('حاضري', 'ناسته پرانیستل او لیست', (r) async {
    await w.nav('حاضري', 'حاضري اخیستل');
    await w.tap(find.byType(SessionCard), wait: 2200);
    if (w.has('لیست')) await w.tapText('لیست', wait: 1200);
    w.expect(r, w.hasPart('ولد ') || w.hasPart('حاضر'), 'لیست ښکاري');
  });
  await w.step('حاضري', 'د «غیرحاضر» کارت کېکاږل لیست فلټروي', (r) async {
    final n = w.count(
      'SELECT COUNT(*) FROM attendances a JOIN students s '
      "ON s.id = a.student_id WHERE a.session_id = 0 AND a.status = 'absent' "
      "AND s.status = 'active' AND a.date = (SELECT MAX(date) FROM attendances)",
    );
    await w.tap(find.text('غیرحاضر').first, wait: 1000);
    w.expect(r, w.has('${_east(n)} کسان'), 'یوازې $n غیرحاضر');
    await w.tap(find.text('غیرحاضر').first, wait: 1000);
    w.expect(r, !w.has('${_east(n)} کسان'), 'بیا کېکاږل فلټر پاکوي');
  });
  await w.step('حاضري', '«ټول حاضر» — یوازې نه ثبت شوي د ټاکلې درجې', (
    r,
  ) async {
    const today =
        'session_id = 0 AND date = (SELECT MAX(date) FROM attendances)';
    const inGrade =
        'student_id IN (SELECT e.student_id FROM enrollments e '
        'JOIN sections c ON c.id = e.section_id JOIN grades g '
        "ON g.id = c.grade_id WHERE e.is_active = 1 AND g.name = 'ابتدائیه')";
    int count(String where) =>
        w.count('SELECT COUNT(*) FROM attendances WHERE $today AND $where');
    final all = count(inGrade);
    final outside = count('NOT ($inGrade)');
    final absent = count("$inGrade AND status = 'absent'");
    write(
      w.dbPath,
      "DELETE FROM attendances WHERE $today AND $inGrade AND status = 'present'",
    );
    final left = count(inGrade);
    await pickFilter(w, 'ټولې درجې', 'ابتدائیه');
    await w.tapText('ټول حاضر', wait: 1000);
    w.expect(r, w.hasPart(_east(all - left)), 'شمېر يې مخکې وايي');
    await w.tapText('هو، حاضر دي', wait: 2000);
    w.expect(r, count(inGrade) == all, 'ټول $all ثبت شول (وو $left)');
    w.expect(
      r,
      count("$inGrade AND status = 'absent'") == absent,
      'غیرحاضر ($absent) لاس نه خوري',
    );
    w.expect(r, count('NOT ($inGrade)') == outside, 'نورې درجې نه بدلېږي');
    await resetFilter(w, 'ټولې درجې');
  });
  await w.step('حاضري', 'سکینر او کیمره ټبونه', (r) async {
    if (w.has('سکینر')) await w.tapText('سکینر', wait: 1000);
    if (w.has('کیمره')) await w.tapText('کیمره', wait: 1200);
    if (w.has('لیست')) await w.tapText('لیست', wait: 1000);
    w.expect(r, w.hasPart('حاضر'), 'ټبونه بدل شول');
  });
  await w.step('حاضري', 'د حاضریانو تنظیمات', (r) async {
    await w.nav('حاضري', 'د حاضریانو تنظیمات');
    w.expect(r, w.hasPart('حاضري'), 'تنظیمات ښکاري');
  });

  await w.step('کلیز', 'راتلونکې او مخکنۍ میاشت', (r) async {
    await w.nav('حاضري', 'کلیز او رخصتۍ');
    final page = find.byType(HolidaysPage);
    Finder icon(IconData i) =>
        find.descendant(of: page, matching: find.byIcon(i));
    w.expect(r, w.hasPart(_month(0)), 'روانه میاشت: ${_month(0)}');
    await w.tap(icon(Icons.chevron_right_rounded), wait: 900);
    w.expect(r, w.hasPart(_month(1)), 'راتلونکې: ${_month(1)}');
    await w.tap(icon(Icons.chevron_left_rounded), wait: 900);
    await w.tap(icon(Icons.chevron_left_rounded), wait: 900);
    w.expect(r, w.hasPart(_month(-1)), 'مخکنۍ: ${_month(-1)}');
    await w.tap(icon(Icons.chevron_right_rounded), wait: 900);
  });
  await w.step('کلیز', 'نوې پېښه', (r) async {
    await w.tapText('نوې پېښه', wait: 1000);
    await w.enter(w.labeled('د پېښې نوم'), 'E2E غونډه');
    await w.save();
    w.expect(r, w.hasPart('E2E غونډه'), 'پېښه په کلیز کې ښکاري');
  });
  await w.step('رخصتۍ', 'نوې رخصتي جوړول (نن)', (r) async {
    await w.tapText('نوې رخصتي', wait: 1000);
    w.expect(r, w.dialogOpen, 'ډیالوګ پرانیستل شو');
    await w.enter(w.field('د رخصتۍ نوم'), 'E2E رخصتي');
    await w.tap(w.button('ثبت'), wait: 1500);
    w.expect(r, !w.dialogOpen, 'ډیالوګ وتړل شو');
    w.expect(r, w.hasPart('E2E رخصتي'), 'رخصتي په لیست کې ښکاري');
  });
  await w.step('رخصتۍ', 'د رخصتۍ ورځ حاضري بندوي', (r) async {
    await w.nav('حاضري', 'حاضري اخیستل');
    await w.settle(1500);
    w.expect(r, w.hasPart('رخصتي ده'), 'د ناستو په لیست کې بینر');
    await w.tap(find.byType(SessionCard), wait: 2500);
    w.expect(r, w.hasPart('رخصتي ده'), 'د ناستې دننه بینر');
  });
  await w.step('رخصتۍ', 'رخصتي سمول او ړنګول', (r) async {
    await w.nav('حاضري', 'کلیز او رخصتۍ');
    await w.tap(find.textContaining('E2E رخصتي'), wait: 1000, last: true);
    w.expect(r, w.dialogOpen, 'د سمون ډیالوګ');
    await w.enter(w.field('د رخصتۍ نوم'), 'E2E سمه شوې');
    await w.tap(w.button('ثبت'), wait: 1300);
    w.expect(r, w.hasPart('E2E سمه شوې'), 'نوم بدل شو');
    await w.tap(find.textContaining('E2E سمه شوې'), wait: 1000, last: true);
    await w.tap(w.button('ړنګول'), wait: 1000);
    if (w.dialogOpen) {
      await w.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(FilledButton),
        ),
        wait: 1000,
        last: true,
      );
    }
    await w.settle(800);
    w.expect(r, !w.hasPart('E2E سمه شوې'), 'رخصتي ړنګه شوه');
  });

  await w.step('اجازت نامې', 'لیست او د حالت فلټر', (r) async {
    await w.nav('اجازت نامې', 'اجازت نامې');
    w.expect(r, w.hasPart('(۱ ورځ)') || w.hasPart('ورځې)'), 'لیست');
  });
  await w.step('اجازت نامې', 'نوې اجازت نامه — فورم', (r) async {
    await w.nav('اجازت نامې', 'د اجازت نامې جوړول');
    w.expect(r, w.hasPart('د اجازې ډول') || w.hasPart('ناروغي'), 'فورم ښکاري');
  });
  await w.step('پیغامونه', 'پاڼه', (r) async {
    await w.nav('پیغامونه');
    w.expect(r, w.hasPart('د اپ له لارې') || w.hasPart('SMS'), 'کانالونه');
    // یو شاګرد په دوو ناستو کې غیرحاضر = یو ځل، نه دوه.
    final n = w.count(
      'SELECT COUNT(*) FROM attendances WHERE session_id = 0 '
      "AND status = 'absent' AND date = (SELECT MAX(date) FROM attendances)",
    );
    w.expect(
      r,
      w.hasPart('${_east(n)} کورونه ټاکل شوي'),
      'کورونه = $n غیرحاضر',
    );
  });
}

// ═══════════════════════════════════════════════════════════
//  ټولګي، کالونه، مضامین، مهالویش
// ═══════════════════════════════════════════════════════════
Future<void> _classes(Walker w) async {
  await w.step('ټولګي', 'نوې درجه جوړول', (r) async {
    await w.nav('ټولګي', 'ټولګي');
    await w.tapText('نوې درجه', wait: 1000);
    w.expect(r, w.dialogOpen, 'ډیالوګ');
    await w.enter(w.field('د درجه نوم'), 'E2E درجه');
    await w.tap(w.button('ثبت'), wait: 1600);
    w.expect(r, !w.dialogOpen, 'وتړل شو');
    w.expect(r, w.hasPart('E2E درجه'), 'نوې درجه ښکاري');
  });
  await w.step('درسي کالونه', 'د ارتقا پاڼه', (r) async {
    await w.nav('ټولګي', 'درسي کالونه او ارتقا');
    w.expect(r, w.has('روان درسي کال'), 'روان کال');
    await w.tapText('کال تړل او ارتقا', wait: 1500);
    w.expect(r, w.has('پرېکړه') || w.hasPart('د ارتقا'), 'د ارتقا جدول');
    w.expect(
      r,
      w.count('SELECT COUNT(*) FROM academic_years WHERE is_current = 1') == 1,
      'یوازې کتل کال نه بدلوي',
    );
  });
  // ═════════════ مضامین ═════════════
  int? books;
  await w.step('مضامین', 'لیست او شمېر', (r) async {
    await w.nav('مضامین');
    books = countLabel('کتابونه');
    w.expect(r, (books ?? 0) > 0, 'کتابونه: $books');
  });

  await w.step('مضامین', 'نوی کتاب زیاتول', (r) async {
    await w.tap(w.button('زیاتول'), wait: 1000);
    w.expect(r, w.dialogOpen, 'ډیالوګ');
    await w.enter(w.field('د کتاب نوم'), 'E2E کتاب');
    await w.tap(w.button('ثبت'), wait: 1500);
    w.expect(r, !w.dialogOpen, 'وتړل شو');
    w.expect(r, countLabel('کتابونه') == (books ?? 0) + 1, 'شمېر یو زیات شو');
  });
}

Future<void> _timetable(Walker w) async {
  // ═════════════ مهالویش ═════════════
  await w.step('مهالویش', 'جدول او ټکرونه', (r) async {
    await w.nav('مهالویش');
    await w.settle(1200);
    w.expect(r, w.hasPart('ټکر'), 'د ټکر نښه ښکاري');
  });

  await w.step('مهالویش', 'ځیرک ترتیب — وړاندیزونه', (r) async {
    await w.tapText('ځیرک ترتیب', wait: 4000);
    w.expect(r, w.dialogOpen, 'د وړاندیزونو ډیالوګ');
    w.expect(r, w.has('دا ترتیب پلی کړه'), 'د پلي کولو تڼۍ');
  });

  await w.step('مهالویش', 'وړاندیز پلی کول', (r) async {
    await w.tapText('ځیرک ترتیب', wait: 4000);
    await w.tap(w.button('دا ترتیب پلی کړه'), wait: 2500);
    w.expect(r, !w.dialogOpen, 'ډیالوګ وتړل شو');
    w.expect(
      r,
      w.hasPart('ټکر نشته') || w.hasPart('۰ ټکر') || !w.hasPart('ټکرونه'),
      'ټکرونه صفر',
    );
  });

  await w.step('مهالویش', 'د رنګ حالت په تنظیماتو کې', (r) async {
    await w.nav('مهالویش', 'د مهالویش تنظیمات');
    for (final m in const ['استاد', 'فن', 'سختوالی']) {
      final f = find.text(m);
      if (f.evaluate().isNotEmpty) await w.tap(f, wait: 700, last: true);
    }
    w.expect(r, w.hasPart('سخت') && w.hasPart('اسان'), 'د رنګ لارښود');
  });

  await w.step('مهالویش', 'پخپله ساتل (autosave)', (r) async {
    final plus = find.byIcon(Icons.add_rounded);
    await w.tap(plus, wait: 300);
    await w.settle(1800);
    w.expect(r, w.hasPart('وساتل') || w.hasPart('ساتل'), 'د ساتلو حالت ښکاري');
    final minus = find.byIcon(Icons.remove_rounded);
    await w.tap(minus, wait: 300);
    await w.settle(1800);
  });

  await w.step('عوضي استاد', 'پاڼه او د نن حالت', (r) async {
    await w.nav('مهالویش', 'عوضي استاد');
    w.expect(
      r,
      w.hasPart('استادان نشته') ||
          w.hasPart('ټول استادان حاضر') ||
          w.hasPart('رخصتي'),
      'د نن حالت ښکاري',
    );
  });
}

// ═══════════════════════════════════════════════════════════
//  ازموینې: ۴۰ + ۶۰، لار، نمرې، پایلې، طرحه
// ═══════════════════════════════════════════════════════════
Future<void> _exams(Walker w) async {
  const mid = 'څلورنیم‌میاشتنۍ';
  const board =
      'SELECT m.obtained FROM marks m JOIN exam_subjects es '
      'ON es.id = m.exam_subject_id JOIN exams x ON x.id = es.exam_id '
      "WHERE m.student_id = ? AND x.exam_type = 'midterm' "
      'ORDER BY es.sort_order, es.id LIMIT 1';
  int? student;
  Finder mark(int id) => find.byKey(ValueKey('mark-$id'));

  await w.step('ازموینې', 'د کال نمره: ۴۰ + ۶۰ = ۱۰۰', (r) async {
    await w.nav('ازموینې', 'ازموینې');
    w.expect(r, w.has(mid) && w.has('کلنۍ'), 'دواړه رسمي ازموینې');
    w.expect(r, w.hasPart('۴۰') && w.hasPart('۶۰'), 'نمرې يې');
  });
  await w.step('ازموینې', 'ازموینه ‹ ټولګی ‹ مضمون', (r) async {
    await w.tapText(mid, wait: 1500);
    await w.tapText('ابتدائیه — ب', wait: 1500);
    await w.tapText('وګوره', wait: 1500);
    w.expect(
      r,
      find.byType(ExamMarksView).evaluate().isNotEmpty,
      'د نمرو پاڼه',
    );
    for (final e in w.t.widgetList<TextField>(find.byType(TextField))) {
      if (e.key case final ValueKey<String> k
          when k.value.startsWith('mark-')) {
        student ??= int.parse(k.value.substring(5));
      }
    }
    w.expect(r, student != null, 'د نمرو خانې');
  });
  await w.step('ازموینې', 'نمره پخپله ثبتېږي (۳۷ له ۴۰)', (r) async {
    await w.enter(mark(student!), '۳۷');
    await w.settle(1500);
    w.expect(r, w.sql(board, [student]) == 37.0, 'په ډیټابیس کې ۳۷');
    w.expect(r, w.has('۹۳٪'), 'سلنه ۹۳٪');
  });
  await w.step('ازموینې', 'تر ۴۰ پورته نمره نه ثبتېږي', (r) async {
    await w.enter(mark(student!), '۹۵');
    await w.settle(1500);
    w.expect(r, w.has('تر ۴۰ پورې'), 'خبرداری');
    w.expect(r, w.sql(board, [student]) == 37.0, 'زړه نمره پر ځای ده');
    await w.enter(mark(student!), '۳۷');
    await w.settle(1200);
  });
  await w.step('ازموینې', 'د ازموینې «ناکام» کارت ← یوازې ناکام', (r) async {
    await w.nav('ازموینې', 'ازموینې');
    await w.tapText(mid, wait: 1500);
    await w.tapText('ناکام', wait: 1500);
    final n = countLabel('شاګردان') ?? 0;
    w.expect(r, n > 0 && n < 182, 'ناکام: $n');
  });
  await w.step('پایلې', 'دوه ازموینې یوځای، بیا یوازې یوه', (r) async {
    await w.nav('ازموینې', 'پایلې');
    await w.settle(1200);
    w.expect(r, w.has('۴۰ + ۶۰ = ۱۰۰'), 'یوځای: ۴۰ + ۶۰ = ۱۰۰');
    final all = countLabel('شاګردان');
    await w.tap(
      find.byWidgetPredicate(
        (x) =>
            x is FilterChip &&
            x.label is Text &&
            ((x.label as Text).data ?? '').startsWith('کلنۍ'),
      ),
      wait: 1500,
    );
    w.expect(r, w.has('یوازې دا ازموینه'), 'یوازې څلورنیم‌میاشتنۍ');
    w.expect(r, countLabel('شاګردان') == all, 'شاګردان: $all');
  });
  await w.step('پایلې', 'لومړي نمرې او چاپ', (r) async {
    await w.tap(find.textContaining('لومړي نمرې'), wait: 1200);
    w.expect(r, w.hasPart('لومړي درې'), 'د هرې درجې لومړي درې');
  });
  await w.step('ازموینې', 'نوې میاشتنۍ ازموینه', (r) async {
    final n = w.count('SELECT COUNT(*) FROM exams');
    await w.nav('ازموینې', 'ازموینې');
    await w.tap(w.button('نوې ازموینه'), wait: 1300);
    await w.tap(
      find.descendant(
        of: find.byType(AppDialog),
        matching: find.text('میاشتنۍ'),
      ),
      wait: 800,
    );
    final month = _month(0).split(' ').first;
    w.expect(r, w.hasPart('د $month'), 'نوم پخپله: د $month میاشتنۍ');
    await w.save(wait: 2000);
    w.expect(r, w.count('SELECT COUNT(*) FROM exams') == n + 1, 'جوړه شوه');
    w.expect(
      r,
      w.count('SELECT weight_percent FROM exams ORDER BY id DESC LIMIT 1') == 0,
      'په کال کې نه شمېرل کېږي',
    );
  });
  await w.step('ازموینې', 'د نمرو طرحه', (r) async {
    await w.nav('ازموینې', 'د نمرو طرحه');
    w.expect(r, w.hasPart('= ۱۰۰'), '۴۰ + ۶۰ = ۱۰۰');
  });
}

// ═══════════════════════════════════════════════════════════
//  سوالیه پاڼې
// ═══════════════════════════════════════════════════════════
Future<void> _papers(Walker w) async {
  Finder text() =>
      find.byWidgetPredicate((x) => x is TextField && x.key is ObjectKey);
  PaperDoc doc() => PaperDoc.parse(
    '${w.sql('SELECT questions_json FROM question_papers ORDER BY id DESC LIMIT 1')}',
  );

  await w.step('سوالیه پاڼه', 'لومړی ډول؛ تشریحي بې کرښو', (r) async {
    await w.nav('ازموینې', 'د سوالیه پاڼې جوړول');
    await w.tapText('نوې پاڼه', wait: 1300);
    w.expect(r, w.hasPart('لومړۍ پوښتنه'), 'لومړی ډول پوښتي');
    await w.tapText('تشریحي', wait: 1000, last: true);
    await w.enter(text(), 'کلمه تعریف کړئ.');
    await w.settle(1500);
    w.expect(r, doc().questions.single.lines == 0, 'کرښې ۰، پخپله ثبت شوه');
  });
  await w.step('سوالیه پاڼه', 'خانه خالي: پر کلمه کېکاږنه', (r) async {
    await w.tapText('خانه خالي', wait: 1000, last: true);
    await w.enter(text(), 'الحمد لله رب العالمین');
    await w.settle(300);
    await w.tapText('لله', wait: 1600);
    w.expect(r, w.has('الحمد ________ رب العالمین'), 'کرښه د جملې په منځ کې');
    w.expect(r, doc().questions.last.answerText == 'لله', 'سم ځواب «لله»');
  });
  await w.step('سوالیه پاڼه', 'څلور ځوابه او صحیح/غلط', (r) async {
    await w.tapText('څلور ځوابه', wait: 1000, last: true);
    await w.enter(text(), 'کوم یو فعل دی؟');
    for (final (x, v) in const [
      ('الف', 'زید'),
      ('ب', 'ضرب'),
      ('ج', 'في'),
      ('د', 'المسجد'),
    ]) {
      await w.enter(w.field('ځواب $x'), v);
    }
    await w.tapText('ب', wait: 600);
    await w.tapText('صحیح / غلط', wait: 1000, last: true);
    await w.enter(text(), 'فاعل تل مرفوع وي.');
    await w.tap(find.byKey(const ValueKey('tf-tick')), wait: 1500);
    final d = doc();
    w.expect(r, d.questions.length == 4, '۴ پوښتنې');
    w.expect(r, d.questions[2].answerText == 'ضرب', 'د څلور ځوابه سم ځواب');
    w.expect(r, d.questions[3].style == MarkStyle.tick, 'دوه خانې');
  });
  await w.step('سوالیه پاڼه', 'کتنه (ریښتیني انځورونه) او چاپ', (r) async {
    await w.tapText('برابرې يې کړه', wait: 800);
    await w.tapText('کتنه او چاپ', wait: 1500);
    await w.waitFor(
      find.descendant(
        of: find.byType(AppDialog),
        matching: find.byType(RawImage),
      ),
      ms: 15000,
    );
    await w.settle(800);
    w.expect(r, w.has('ځوابیه ورقه'), 'ځوابیه ورقه وړاندې شوه');
    await w.shot('paper-preview');
    await w.tapText('د ځوابونو کیلي', wait: 3500);
    await w.save(wait: 1500);
    final pages = await w.printed('paper');
    w.expect(r, pages == 3, 'PDF: سوالیه + ځوابیه + کیلي = $pages');
  });
  await w.step('سوالیه پاڼه', 'لیست ته بېرته', (r) async {
    await w.tap(find.byIcon(Icons.arrow_back_rounded), wait: 1200);
    w.expect(r, find.byType(PaperEditor).evaluate().isEmpty, 'لیست');
    w.expect(r, countLabel('پاڼې') == 3, '۳ پاڼې');
  });
}

// ═══════════════════════════════════════════════════════════
//  مالي
// ═══════════════════════════════════════════════════════════
Future<void> _finance(Walker w) async {
  await w.step('فیس', 'تادیه ← رسید او د صندوق کرښه', (r) async {
    final n = w.count('SELECT COUNT(*) FROM fee_payments');
    await w.nav('فیس');
    w.expect(r, w.has('د ورکړې وړ'), 'لنډیز');
    await w.tapText('تادیه', wait: 1200);
    await w.enter(w.labeled('څومره يې راوړي؟'), '۱۰۰');
    await w.save(wait: 1800);
    w.expect(
      r,
      w.count('SELECT COUNT(*) FROM fee_payments') == n + 1,
      'تادیه ثبت شوه',
    );
    w.expect(
      r,
      w.count('SELECT amount FROM fee_payments ORDER BY id DESC LIMIT 1') ==
          100,
      '۱۰۰ افغانۍ',
    );
    w.expect(r, w.hasPart('رسید'), 'د رسید نمبر');
  });
  await w.step('فیس', 'د میاشتې بلونه — دوه ځله نه جوړېږي', (r) async {
    await w.tapText('د میاشتې بلونه جوړ کړه', wait: 1300);
    w.expect(r, w.dialogOpen, 'کړکۍ');
    await w.save(wait: 2500);
    final a = w.count('SELECT COUNT(*) FROM fee_invoices');
    await w.settle(4500);
    await w.tapText('د میاشتې بلونه جوړ کړه', wait: 1300);
    await w.save(wait: 2500);
    w.expect(
      r,
      w.count('SELECT COUNT(*) FROM fee_invoices') == a,
      'دویم ځل هېڅ زیات نه شول ($a)',
    );
  });
  await w.step('معاشات', 'لیست او د میاشتې جوړول', (r) async {
    await w.nav('معاشات');
    w.expect(r, w.has('کارکوونکي'), 'لنډیز');
    await w.tapText('د میاشتې لیست جوړ کړه', wait: 1300);
    w.expect(r, w.dialogOpen, 'کړکۍ');
  });
  await w.step('صندوق', 'عاید: ډول، اندازه، موجودي زیاتېږي', (r) async {
    const sum =
        "SELECT SUM(CASE direction WHEN 'in' THEN amount ELSE -amount END) "
        'FROM cash_entries WHERE deleted_at IS NULL';
    final before = w.count(sum);
    await w.nav('صندوق');
    await w.tapText('عاید', wait: 1200);
    await w.save(wait: 600);
    w.expect(r, w.has('ډول يې وټاکئ.'), 'بې ډوله ثبت نه کېږي');
    await w.tap(
      find.descendant(
        of: find.byWidgetPredicate((x) => x is ChipChoice<int>),
        matching: find.byType(GestureDetector),
      ),
      wait: 500,
    );
    await w.enter(w.labeled('اندازه'), '۲۵۰۰');
    await w.save();
    w.expect(r, w.count(sum) == before + 2500, 'موجودي ۲۵۰۰ زیاته شوه');
  });
  await w.step('صندوق', 'د میاشتې کتاب چاپول', (r) async {
    await w.tapText('چاپ', wait: 1500);
    final pages = await w.printed('cash');
    w.expect(r, pages >= 1, 'PDF: $pages پاڼې');
  });
}

// ═══════════════════════════════════════════════════════════
//  استادان او کارمندان
// ═══════════════════════════════════════════════════════════
Future<void> _people(Walker w) async {
  await w.step('استادان', 'لیست، فلټر او بېرته «ټول»', (r) async {
    await w.nav('استادان');
    final before = countLabel('استادان') ?? 0;
    await w.tapText('پرمختللي فلټرونه', wait: 900);
    await pickFilter(w, 'ټول جنس', 'ښځینه');
    final f = countLabel('استادان') ?? 0;
    await pickFilter(w, 'ټول جنس', 'نارینه');
    final m = countLabel('استادان') ?? 0;
    w.expect(r, f + m == before, 'ښځینه $f + نارینه $m = $before');
    await resetFilter(w, 'ټول جنس');
    w.expect(r, countLabel('استادان') == before, '«ټول» فلټر پاک کړ');
  });
  await w.step('استادان', 'نوی استاد ثبتول', (r) async {
    final n = w.count('SELECT COUNT(*) FROM teachers');
    await w.tap(w.button('نوی استاد'), wait: 1300);
    await w.enter(w.labeled('بشپړ نوم'), 'E2E استاد');
    await w.save(wait: 1800);
    w.expect(r, w.count('SELECT COUNT(*) FROM teachers') == n + 1, 'ثبت شو');
    w.expect(r, w.hasPart('E2E استاد'), 'په لیست کې');
  });
  await w.step('استادان', 'د استاد پروفایل', (r) async {
    await w.nav('استادان');
    final name =
        '${w.sql('SELECT full_name FROM teachers ORDER BY id LIMIT 1')}';
    await w.enter(find.byType(TextField), name);
    await w.settle(900);
    await w.tap(find.text(name), wait: 1600, last: true);
    w.expect(r, w.hasPart(name), 'پروفایل: $name');
  });
  await w.step('کارمندان', 'نوی کارمند ثبتول', (r) async {
    final n = w.count('SELECT COUNT(*) FROM staff_members');
    await w.nav('کارمندان');
    await w.tap(w.button('نوی کارمند'), wait: 1300);
    await w.enter(w.labeled('بشپړ نوم'), 'E2E کارمند');
    // بې دندې ثبت نه کېږي — سبب يې لیکل کېږي.
    await w.save(wait: 700);
    w.expect(r, w.hasPart('دنده ولیکئ'), 'بې دندې خبرداری');
    await w.enter(w.labeled('دنده'), 'آشپز');
    await w.save(wait: 1800);
    w.expect(
      r,
      w.count('SELECT COUNT(*) FROM staff_members') == n + 1,
      'ثبت شو',
    );
  });
  await w.step('کاروونکي', 'لیست او نوی کاروونکی', (r) async {
    await w.nav('کاروونکي', 'کاروونکي');
    await w.tap(w.button('نوی کاروونکی'), wait: 1300);
    w.expect(r, w.dialogOpen, 'ډیالوګ');
  });
  await w.step('کاروونکي', 'د فعالیت تاریخچه وروستی کار ښیي', (r) async {
    await w.nav('کاروونکي', 'د فعالیت تاریخچه');
    w.expect(r, w.hasPart('E2E کارمند'), 'د نوي کارمند ثبت پکې ښکاري');
  });
}

Future<void> _cards(Walker w) async {
  // ═════════════ کارتونه ═════════════
  const designs = {
    null: ('سند', 'د زده‌کوونکي پېژندپاڼه', 'د حاضرۍ لپاره دا کوډ سکین کړئ'),
    'استادان': (
      'بانکنوټ',
      'د استاد پېژندپاڼه',
      'د حاضرۍ لپاره دا کوډ سکین کړئ',
    ),
    'کارمندان': ('پاسپورټ', 'د کارکوونکي پېژندپاڼه', 'د کارت د کارونې شرطونه'),
  };
  for (final e in designs.entries) {
    final (name, frontText, backText) = e.value;
    final label = e.key ?? 'شاګردان';
    await w.step('آی‌ډي کارتونه', '$label — نوی مسلکي ډیزاین (مخ)', (r) async {
      await w.nav('آی‌ډي کارتونه', e.key);
      await w.settle(1500);
      w.expect(r, w.hasPart(name), 'فعاله کینډۍ: $name');
      // زړې ساده کینډۍ باید لرې شوې وي (د پروګرام د پیل مهاجرت).
      for (final old in const ['پورتنۍ کرښه', 'ګرادیانت', 'انځور مخکې']) {
        w.expect(r, !w.has(old), 'زړه کینډۍ «$old» نشته');
      }
      w.expect(r, w.hasPart(frontText), 'د مخ متن: $frontText');
      w.expect(r, w.has('مخ') && w.has('شا'), 'د مخ/شا ټاکنه شته');
    });
    await w.step('آی‌ډي کارتونه', '$label — شا مخ', (r) async {
      await w.tapText('شا', wait: 1500, last: true);
      w.expect(r, w.hasPart(backText), 'د شا متن: $backText');
      w.expect(r, !w.hasPart(frontText), 'مخ پټ شو');
    });
    await w.step('آی‌ډي کارتونه', '$label — بېرته مخ', (r) async {
      await w.tapText('مخ', wait: 1200, last: true);
      w.expect(r, w.hasPart(frontText), 'مخ بېرته ښکاري');
    }, screenshot: false);
  }
  await w.step('آی‌ډي کارتونه', 'د لیست بڼه', (r) async {
    await w.nav('آی‌ډي کارتونه', 'شاګردان');
    await w.tapText('لیست', wait: 1200, last: true);
    w.expect(r, !w.has('شا'), 'په لیست بڼه کې د مخ/شا ټاکنه نشته');
    await w.tapText('کارتونه', wait: 1200, last: true);
    w.expect(r, w.has('شا'), 'بېرته کارتونه');
  });
  await w.step('آی‌ډي کارتونه', 'ډیزاینر — مخ او شا', (r) async {
    await w.tap(w.button('نوی ډیزاین'), wait: 2000);
    w.expect(r, w.has('شا مخ لرې کړه'), 'دوه مخیز ډیزاین');
    await w.tapText('شا', wait: 1200, last: true);
    w.expect(r, w.hasPart('د مدیر لاسلیک او مهر'), 'د شا ساحې د سمون وړ');
  });
  await w.step('آی‌ډي کارتونه', 'ډیزاینر — شا لرې کول او انډو', (r) async {
    await w.tapText('شا مخ لرې کړه', wait: 1200);
    w.expect(r, w.has('شا مخ زیات کړه'), 'شا لرې شو');
    await w.tapIcon(Icons.undo_rounded, wait: 1200);
    w.expect(r, w.has('شا مخ لرې کړه'), 'انډو شا بېرته راووست');
  });
  await w.step(
    'آی‌ډي کارتونه',
    'د کارتونو PDF — دوه مخیز، له ریښتینو انځورونو',
    (r) async {
      final db = AppDatabase.atPath(w.dbPath);
      try {
        final repo = CardRepository(db);
        final active = await repo.active('student');
        w.expect(r, active != null && active.isBuiltIn, 'فعاله تلواله کینډۍ');
        final layout = CardLayout.decode(active!.layoutJson);
        w.expect(r, layout.hasBack, 'دوه مخیز');
        final school = await db.select(db.schools).getSingle();
        final holders = await repo.holders(
          audience: 'student',
          now: DateTime.now(),
        );
        final values = [
          for (final h in holders.take(9))
            CardValues(
              schoolName: school.name,
              fullName: h.fullName,
              fatherName: h.fatherName,
              idNo: h.idNo,
              className: h.subtitle,
              yearLabel: '1405',
              phone: h.phone,
              photoPath: h.photoPath,
              logoPath: school.logoPath,
              expiresOn: h.expiresOn ?? DateTime(2026, 12, 21),
              schoolAddress: school.address ?? '',
              schoolPhone: school.phone,
              issuedOn: DateTime.now(),
              bloodGroup: h.bloodGroup,
              qrPayload: 'SM1.${h.idNo}.1.e2e',
            ),
        ];
        final bytes = await CardPdf.build(
          cards: values,
          layout: layout,
          locale: AppLocale.fromCode('ps'),
          widthMm: active.widthMm,
          heightMm: active.heightMm,
        );
        final f = File('${w.out.path}/cards.pdf')..writeAsBytesSync(bytes);
        final pages = await pdfPages(f.path);
        w.expect(r, pages == 2, 'PDF: ۹ کارتونه = مخ + شا = $pages پاڼې');
        final info = await Process.run('pdfinfo', [f.path]);
        w.expect(r, '${info.stdout}'.contains('A4'), 'A4 پاڼه');
        await Process.run('pdftoppm', [
          '-png',
          '-r',
          '150',
          '-f',
          '1',
          '-l',
          '2',
          f.path,
          '${w.out.path}/cards-pdf',
        ]);
      } finally {
        await db.close();
      }
    },
    screenshot: false,
  );
}

Future<void> _reports(Walker w) async {
  // ═════════════ رپوټونه ═════════════
  await w.step('رپوټونه', 'د شاګردانو راپور: ورځنی/اونیز/میاشتنی', (r) async {
    await w.nav('رپوټونه');
    for (final x in const ['ورځنی', 'اونیز', 'میاشتنی']) {
      await w.tapText(x, wait: 1200);
    }
    await w.tap(find.byTooltip('پخوانۍ دوره'), wait: 1300);
    w.expect(r, w.hasPart(_month(-1)), 'تېره میاشت: ${_month(-1)}');
    w.expect(
      r,
      !w.hasPart('2026-') && !w.hasPart('۲۰۲۶-'),
      'نېټې میلادي ISO نه دي',
    );
  });
  await w.step('رپوټونه', 'انفرادي راپور', (r) async {
    await w.tapText('انفرادي', wait: 1300);
    w.expect(r, true, 'انفرادي');
    await w.tapText('ډله‌ییز', wait: 1000);
  });
  for (final sub in const ['د استادانو راپور', 'د کارمندانو راپور']) {
    await w.step('رپوټونه', sub, (r) async {
      await w.nav('رپوټونه', sub);
      w.expect(r, true, 'پاڼه');
    });
  }
  await w.step('رپوټونه', 'عمومي راپورونه — ټول ډولونه', (r) async {
    await w.nav('رپوټونه', 'عمومي راپورونه');
    for (final k in ReportKind.values) {
      final f = find.text(k.label);
      if (f.evaluate().isNotEmpty) await w.tap(f, wait: 1300);
    }
    await w.tapText(ReportKind.attendance.label, wait: 1300);
    w.expect(r, w.hasPart('عقرب') || w.hasPart('۱۴۰'), 'میاشت په شمسي کلیز');
  });
}

Future<void> _settings(Walker w) async {
  // ═════════════ تنظیمات ═════════════
  await w.step('تنظیمات', 'تیاره بڼه', (r) async {
    await w.nav('تنظیمات');
    await w.tapText('تیاره', wait: 1500);
    w.expect(r, true, 'تیاره');
  });
  await w.step('تنظیمات', 'تیاره بڼه — ډاشبورډ', (r) async {
    await w.nav('ډاشبورډ');
    await w.settle(800);
    w.expect(r, true, 'ډاشبورډ په تیاره کې');
  });
  await w.step('تنظیمات', 'تیاره بڼه — مهالویش', (r) async {
    await w.nav('مهالویش');
    await w.settle(1000);
    w.expect(r, true, 'مهالویش په تیاره کې');
  });
  await w.step('تنظیمات', 'روښانه بڼې ته بېرته', (r) async {
    await w.nav('تنظیمات');
    await w.tapText('روښانه', wait: 1500);
    w.expect(r, true, 'روښانه');
  });
  await w.step('تنظیمات', 'هجري قمري کلیز', (r) async {
    await w.tapText('هجري قمري', wait: 1200);
    await w.nav('حاضري', 'کلیز او رخصتۍ');
    w.expect(
      r,
      w.hasPart('۱۴۴') ||
          w.hasPart('جمادی') ||
          w.hasPart('رجب') ||
          w.hasPart('شعبان') ||
          w.hasPart('الثانی') ||
          w.hasPart('الاول'),
      'قمري میاشت ښکاري',
    );
  });
  await w.step('تنظیمات', 'میلادي کلیز', (r) async {
    await w.nav('تنظیمات');
    await w.tapText('میلادي', wait: 1200);
    await w.nav('حاضري', 'کلیز او رخصتۍ');
    w.expect(
      r,
      w.hasPart('۲۰۲۶') || w.hasPart('نومبر') || w.hasPart('نوامبر'),
      'میلادي کال',
    );
  });
  await w.step('تنظیمات', 'بېرته هجري شمسي', (r) async {
    await w.nav('تنظیمات');
    await w.tapText('هجري شمسي', wait: 1200);
    await w.nav('حاضري', 'کلیز او رخصتۍ');
    w.expect(r, w.hasPart('عقرب') || w.hasPart('۱۴۰۵'), 'شمسي میاشت');
  });
  await w.step('تنظیمات', 'English ژبه', (r) async {
    await w.nav('تنظیمات');
    await w.tapText('English', wait: 1800);
    await w.sidebarTop();
    w.expect(r, w.has('Dashboard'), 'سایډبار انګلیسي شو');
  });
  await w.step('تنظیمات', 'English — شاګردان', (r) async {
    await w.nav('Students');
    w.expect(r, true, 'Students');
  });
  await w.step('تنظیمات', 'دري ژبه', (r) async {
    await w.nav('Settings');
    await w.tapText('دری', wait: 1800);
    await w.sidebarTop();
    w.expect(r, w.has('داشبورد'), 'سایډبار دري شو');
  });
  await w.step('تنظیمات', 'بېرته پښتو', (r) async {
    await w.nav('تنظیمات');
    await w.tapText('پښتو', wait: 1800);
    await w.sidebarTop();
    w.expect(r, w.has('ډاشبورډ'), 'سایډبار پښتو شو');
  });
  for (final sub in const ['ښوونځی', 'ډیټابیس']) {
    await w.step('تنظیمات', sub, (r) async {
      await w.nav('تنظیمات', sub);
      w.expect(r, true, 'پاڼه');
    });
  }

  // ═════════════ سایډبار ═════════════
  Finder collapseBtn() => find.byKey(const ValueKey('sidebar-collapse'));
  await w.step('سایډبار', 'ټولول او فرعي لیست ښکته خلاصېږي', (r) async {
    await w.tap(collapseBtn(), wait: 1000, last: true);
    w.expect(r, !w.has('ډاشبورډ'), 'سایډبار ټول شو');
    await w.tap(find.byIcon(Icons.insights_rounded), wait: 1000);
    w.expect(
      r,
      find
          .descendant(of: find.byType(Sidebar), matching: find.byType(Tooltip))
          .evaluate()
          .isNotEmpty,
      'فرعي نښې ښکاري',
    );
  });
  await w.step('سایډبار', 'بېرته پراخول', (r) async {
    await w.tap(collapseBtn(), wait: 1000, last: true);
    await w.sidebarTop();
    w.expect(r, w.has('ډاشبورډ'), 'سایډبار پراخ شو');
  });

  // ═════════════ PDF ═════════════
  await w.step('PDF', 'د مهالویش PDF — پاڼې او پلنوالی', (r) async {
    final db = AppDatabase.atPath(w.dbPath);
    try {
      final tt = TimetableRepository(db);
      final daily = await tt.dailyGrid();
      final bytes = await buildDailyTimetablePdf(
        grid: daily,
        schoolName: 'ازموینه',
        locale: AppLocale.fromCode('ps'),
      );
      final f = File('${w.out.path}/timetable.pdf')..writeAsBytesSync(bytes);
      final pages = await pdfPages(f.path);
      w.expect(r, pages >= 1, 'PDF جوړ شو ($pages مخه، ${bytes.length} بایټه)');
      await Process.run('pdftoppm', [
        '-png',
        '-r',
        '70',
        '-f',
        '1',
        '-l',
        '1',
        f.path,
        '${w.out.path}/timetable-pdf',
      ]);
    } finally {
      await db.close();
    }
  }, screenshot: false);

  await w.step('PDF', 'د حاضرۍ رپوټ PDF', (r) async {
    final db = AppDatabase.atPath(w.dbPath);
    try {
      final table = await ReportRepository(
        db,
      ).attendance(month: DateTime(2026, 5, 1));
      final bytes = await buildReportPdf(table: table, schoolName: 'ازموینه');
      final f = File('${w.out.path}/report.pdf')..writeAsBytesSync(bytes);
      final pages = await pdfPages(f.path);
      w.expect(r, pages >= 1, 'PDF ($pages مخه، ${table.rows.length} کرښې)');
      await Process.run('pdftoppm', [
        '-png',
        '-r',
        '70',
        '-f',
        '1',
        '-l',
        '1',
        f.path,
        '${w.out.path}/report-pdf',
      ]);
    } finally {
      await db.close();
    }
  }, screenshot: false);
}

// ═══════════════════════════════════════════════════════════
//  بیک‌اپ — اخیستل، بېرته راوستل، بل ډیټابیس
// ═══════════════════════════════════════════════════════════
/// د پروګرام تر شا نېغ لیکل — د یوې ازموینې حالت جوړوي.
void write(String db, String sql) {
  final d = sqlite3.open(db);
  try {
    d.execute(sql);
  } finally {
    d.dispose();
  }
}

Future<void> _backup(Walker w) async {
  final usb = Directory('${w.out.path}/usb')..createSync();
  // یو شاګرد له ریښتیني انځوره سره — چې بیک‌اپ يې هم وړي.
  final photo = File('${w.out.path}/photos/students/e2e.png')
    ..createSync(recursive: true)
    ..writeAsBytesSync(
      File('test/fixtures/sample_photo.png').readAsBytesSync(),
    );
  const name = 'SELECT first_name FROM students ORDER BY id LIMIT 1';
  final original = '${w.sql(name)}';
  List<String> files(String dir, String prefix) => [
    for (final f in Directory(dir).listSync())
      if (f.path.split('/').last.startsWith(prefix) && f.path.endsWith('.db'))
        f.path,
  ];

  await w.step('بیک‌اپ', 'مخکې: د کورونو اړیکه چالانه', (r) async {
    await w.nav('پیغامونه', 'والدین او موبایل');
    await w.tapText('چالان يې کړه', wait: 2500);
    w.expect(r, (await w.store.load()).serverOn, 'سرور چالان');
  });

  await w.step('بیک‌اپ', 'ځای ټاکل او اخیستل — له انځورونو سره', (r) async {
    await w.nav('تنظیمات', 'ډیټابیس');
    w.picker.next = usb.path;
    await w.tapText('ځای وټاکه', wait: 1200);
    await w.tapText('اوس واخله', wait: 3000);
    w.expect(r, w.has('بېرته راوړه'), 'بیک‌اپ په لیست کې');
    w.expect(r, w.hasPart('۱۴۰۵/'), 'نېټه په ټاکل شوي کلیز');
    w.expect(r, files(usb.path, 'school-backup-').length == 1, 'فایل شته');
    w.expect(
      r,
      File('${usb.path}/photos/students/e2e.png').existsSync(),
      'انځور هم کاپي شو',
    );
  });

  await w.step('بیک‌اپ', 'د بېرته راوستلو پوښتنه — او «نه، پرېږده»', (r) async {
    write(
      w.dbPath,
      "UPDATE students SET first_name = 'بدل شوی' "
      'WHERE id = (SELECT MIN(id) FROM students)',
    );
    photo.deleteSync();
    await w.tapText('بېرته راوړه', wait: 1200);
    w.expect(r, w.has('دا بیک‌اپ بېرته راوړو؟'), 'پوښتنه');
    w.expect(r, w.hasPart('(اوس '), 'د شاګردانو شمېر پرتله کوي');
  });
  await w.step('بیک‌اپ', 'لغوه هېڅ نه بدلوي', (r) async {
    await w.tapText('بېرته راوړه', wait: 1200);
    await w.tapText('نه، پرېږده', wait: 900);
    w.expect(r, !w.dialogOpen, 'پوښتنه وتړل شوه');
    w.expect(r, w.sql(name) == 'بدل شوی', 'ډیټا هماغه ده');
  });

  await w.step('بیک‌اپ', 'بېرته راوستل ← د ننوتلو پاڼه، زړه ډیټا', (r) async {
    await w.tapText('بېرته راوړه', wait: 1200);
    await w.tapText('هو، بېرته يې راوړه', wait: 4000);
    w.expect(r, w.has('کارن نوم'), 'بیا ننوتل غواړي');
    w.expect(r, w.hasPart('بېرته راوستل شو'), 'پیغام');
    w.expect(r, w.sql(name) == original, 'زوړ نوم راغی: $original');
    w.expect(r, photo.existsSync(), 'ورک انځور راغی');
    final safety = files(w.out.path, 'school-before-restore-');
    w.expect(r, safety.length == 1, 'د مخکنۍ ډیټا خوندي کاپي');
    final d = sqlite3.open(safety.first);
    w.expect(
      r,
      d.select(name).first.values.first == 'بدل شوی',
      'خوندي کاپي وروستی بدلون لري',
    );
    d.dispose();
    final ping = await Process.run('curl', [
      '-sS',
      '--noproxy',
      '*',
      'http://127.0.0.1:8787/v1/ping',
    ]);
    w.expect(r, ping.exitCode == 0, 'سرور بېرته چالان دی');
  });
  await _login(w);
  await w.step('بیک‌اپ', 'په تاریخچه کې ثبت دی', (r) async {
    await w.nav('کاروونکي', 'د فعالیت تاریخچه');
    w.expect(r, w.hasPart('له بیک‌اپه بېرته راوړ'), 'چا او کله');
  });

  await w.step('بیک‌اپ', 'غلط فایل نه منل کېږي', (r) async {
    final bad = File('${w.out.path}/bad.db')..writeAsStringSync('سلام' * 400);
    await w.nav('تنظیمات', 'ډیټابیس');
    w.picker.next = bad.path;
    await w.tapText('بل ډیټابیس پرانیزه', wait: 1200);
    w.expect(r, w.hasPart('روغ ډیټابیس نه دی'), 'ښکاره پیغام');
    w.expect(r, !w.dialogOpen, 'پوښتنه نه کوي');
  });
  await w.step('بیک‌اپ', 'روغ ښکاري خو نه پرانیستل کېږي ← زوړ پاتې', (r) async {
    // د سکیما نسخه دروغ وایي — migration به پر موجودو جدولونو مات شي.
    final bad = '${w.out.path}/broken.db';
    File(files(usb.path, 'school-backup-').first).copySync(bad);
    write(bad, "UPDATE students SET first_name = 'خراب'");
    write(bad, 'PRAGMA user_version = 11');
    w.picker.next = bad;
    await w.settle(4000);
    await w.tapText('له بل فایله بېرته راوړه', wait: 1200);
    await w.tapText('هو، بېرته يې راوړه', wait: 5000);
    w.expect(r, w.has('کارن نوم'), 'پروګرام روان دی');
    w.expect(r, w.hasPart('پرانیستل نه شو'), 'علت وايي');
    w.expect(r, w.sql(name) == original, 'مخکنۍ ډیټا پر ځای ده');
  });
  await _login(w);
  await w.step('بیک‌اپ', 'بېرته ډیټابیس پاڼه', (r) async {
    await w.nav('تنظیمات', 'ډیټابیس');
    w.expect(r, w.has('بل ډیټابیس پرانیزه'), 'پاڼه');
  });
  await w.step('بیک‌اپ', 'بل ډیټابیس پرانیستل', (r) async {
    final other = Directory('${w.out.path}/other')..createSync();
    final path = '${other.path}/school.db';
    File(files(usb.path, 'school-backup-').first).copySync(path);
    write(path, "UPDATE schools SET name = 'دویمه مدرسه'");
    w.picker.next = path;
    await w.settle(4000);
    await w.tapText('بل ډیټابیس پرانیزه', wait: 1200);
    w.expect(r, w.hasPart('دویمه مدرسه'), 'مخکې ښیي چې د چا دی');
    await w.tapText('هو، پرانیزه', wait: 4000);
    w.expect(r, w.has('کارن نوم'), 'د ننوتلو پاڼه');
    w.expect(r, w.has('دویمه مدرسه'), 'نوی ښوونځی');
    w.expect(
      r,
      (await w.store.load()).databasePath == path,
      'بل ځل هم همدا پرانیزي',
    );
    w.dbPath = path;
  });
  await _login(w);
}

// ═══════════════════════════════════════════════════════════
//  والدین او موبایل: ریښتینی پوست‌بکس، د اپ ریښتینی انجن
// ═══════════════════════════════════════════════════════════
Future<void> _phones(Walker w) async {
  const area = 'موبایل';
  final post = await Process.start(
    'node',
    ['${Directory.current.path}/../relay/server.mjs'],
    environment: {'PORT': '0', 'DB': '${w.out.path}/postbox.db'},
  );
  final said = await post.stdout.transform(utf8.decoder).first;
  final address = 'http://127.0.0.1:${said.trim().split(':').last}';
  late PhoneLink phone;

  /// څو ځله ګوري، تر څو چې [ok] شي — لکه اپ چې پخپله کوي.
  Future<bool> until(bool Function() ok, {int seconds = 30}) async {
    for (var i = 0; i < seconds; i++) {
      try {
        // له کوره: د ښوونځي Wi‑Fi نشته، یوازې انټرنټ.
        await phone.sync(tryLan: false);
      } on LinkFailure {
        // بیا هڅه.
      }
      if (ok()) return true;
      await w.settle(1000);
    }
    return false;
  }

  await w.step(area, 'بنده اړیکه پخپله وايي چې څه وکړو؛ یو کلیک', (r) async {
    await w.nav('پیغامونه', 'والدین او موبایل');
    w.expect(r, w.has('اړیکه بنده ده'), 'حالت');
    await w.tapText('چالان يې کړه', wait: 2500);
    w.expect(r, w.has('یوازې د ښوونځي په Wi‑Fi کې کار کوي'), 'یوازې Wi‑Fi');
    w.expect(
      r,
      (await w.store.load()).serverOn,
      'پروګرام یاد ساتي: بل ځل پخپله چالانېږي',
    );
  });
  await w.step(area, 'د پوست‌بکس غلطه او سمه پته', (r) async {
    await w.tap(find.byTooltip('د اړیکې تنظیمات'), wait: 900);
    final field = find.descendant(
      of: find.byType(LinkSettingsDialog),
      matching: find.byType(TextField),
    );
    await w.enter(field, 'http://127.0.0.1:9');
    await w.tapText('وازمویه او وساته', wait: 2500);
    w.expect(r, w.hasPart('انټرنټ نشته'), 'غلطه پته نه ساتل کېږي');
    await w.enter(field, address);
    await w.tapText('وازمویه او وساته', wait: 2500);
    w.expect(r, w.hasPart('پوست‌بکس ځواب ورکوي'), 'سمه پته');
    await w.tapText('وتړه');
    await w.waitFor(find.text('هر څه کار کوي'), ms: 15000);
    w.expect(r, w.has('هر څه کار کوي'), 'نقشه شنه شوه');
  });
  await w.step(area, 'بلنه: لینک کاپي ← تلیفون له لرې نښلي', (r) async {
    await w.tapText('لا نه دي بلل شوي', wait: 1200);
    await w.tapText('بلنه', wait: 2500);
    final code = w.sql(
      'SELECT code FROM link_invites ORDER BY created_at DESC LIMIT 1',
    );
    w.expect(r, w.has(InviteCode.pretty('$code')), 'کوډ ښکاري: $code');
    await w.tapText('یوازې لینک', wait: 600);
    final link = (await Clipboard.getData('text/plain'))?.text ?? '';
    w.expect(r, link.startsWith(address), 'لینک د پوست‌بکس دی: $link');
    phone = await joinPhone(link, device: 'E2E تلیفون');
    await w.waitFor(find.textContaining('ونښلول شو'), ms: 20000);
    w.expect(r, w.hasPart('«E2E تلیفون» ونښلول شو'), 'کړکۍ پخپله خبره شوه');
    w.expect(
      r,
      await until(() => phone.part('head').isNotEmpty),
      'معلومات ورسېدل',
    );
    final kids = phone.part('head')['children'] as List;
    w.expect(
      r,
      kids.length ==
          w.count(
            'SELECT COUNT(*) FROM student_guardians g JOIN link_boxes b '
            'ON b.guardian_id = g.guardian_id '
            "JOIN students s ON s.id = g.student_id AND s.status = 'active' "
            'WHERE b.id = ?',
            [phone.box],
          ),
      'یوازې خپل ماشومان: ${kids.length}',
    );
    await w.tapText('وتړه', wait: 900);
  });
  await w.step(area, 'اعلان ← د کور تلیفون', (r) async {
    await w.nav('پیغامونه', 'پیغامونه');
    await w.tapText('نوی اعلان', wait: 900);
    await w.enter(
      find.descendant(
        of: find.byType(AnnounceDialog),
        matching: find.byType(TextField),
      ),
      'سبا د واورې له امله رخصتي ده.',
    );
    await w.tapText('ولېږه', wait: 2000);
    w.expect(r, !w.dialogOpen, 'ولېږل شو');
    w.expect(
      r,
      await until(
        () => phone.items('msg').any((m) => '${m['body']}'.contains('د واورې')),
      ),
      'اعلان تلیفون ته ورسېد',
    );
  });
  await w.step(area, 'له کوره د رخصتۍ غوښتنه ← پروګرام ← ځواب', (r) async {
    final child = (phone.part('head')['children'] as List).first as Map;
    final day = DateTime.now().add(const Duration(days: 1));
    final on = day.toIso8601String().split('T').first;
    phone.ask('leave.new', {
      'child': child['id'],
      'type': 'sick',
      'text': 'له تلیفونه: تبه لري',
      'from': on,
      'to': on,
    });
    w.expect(
      r,
      await until(() => phone.queue.isEmpty, seconds: 90),
      'ښوونځي ومنله',
    );
    w.expect(
      r,
      w.count(
            'SELECT COUNT(*) FROM leave_requests '
            "WHERE requested_via = 'parent_app' AND reason_text LIKE 'له تلیفونه%'",
          ) ==
          1,
      'په ډیټابیس کې یو ځل ثبت',
    );
    await w.nav('اجازت نامې');
    w.expect(r, w.hasPart('${child['name']}'), 'مدیر يې ویني');
    w.expect(
      r,
      await until(
        () => phone.items('leave').any((l) => l['status'] == 'pending'),
      ),
      'کور: په تمه',
    );
  });
  await w.step(area, 'انټرنټ لاړ ← په Wi‑Fi کې هم کار کوي', (r) async {
    post.kill();
    await post.exitCode;
    await w.nav('پیغامونه', 'والدین او موبایل');
    var offline = false;
    try {
      await phone.sync(tryLan: false);
    } on LinkFailure catch (e) {
      offline = e.problem == LinkProblem.offline;
    }
    w.expect(
      r,
      offline && !phone.revoked && phone.items('msg').isNotEmpty,
      'له کوره وروستي معلومات پاتې دي',
    );
    phone.lan = [Uri.parse('http://127.0.0.1:8787')];
    final s = await phone.sync();
    w.expect(r, s.lan, 'نېغ له کمپیوټر سره');
  });
  await w.step(area, 'د بلنې پاڼې: چاپ', (r) async {
    await w.tapText('لا نه دي بلل شوي', wait: 1200);
    w.printer.last = null;
    await w.tapText('د بلنې پاڼې', wait: 900);
    await w.tapText('چاپ يې کړه', wait: 2500);
    final homes = w.count(
      'SELECT COUNT(DISTINCT box_id) FROM link_invites WHERE uses = 0',
    );
    final pages = await w.printed('invites');
    w.expect(r, pages > 1, '$pages پاڼې، $homes ژوندۍ بلنې');
  });
  await w.step(area, 'تلیفون لرې کول ← نور هېڅ نه اخلي', (r) async {
    await w.tapText('نښلول شوي کورونه', wait: 1200);
    final name =
        ((phone.part('head')['children'] as List).first as Map)['name'];
    await w.enter(
      find.descendant(
        of: find.byType(PhonesPage),
        matching: find.byType(TextField),
      ),
      '$name',
    );
    await w.settle(900);
    await w.tapText('تلیفونونه', wait: 1200);
    w.expect(r, w.has('E2E تلیفون'), 'په لیست کې');
    await w.tapIcon(Icons.phonelink_erase_rounded);
    await w.tapText('لرې يې کړه', wait: 1500, last: true);
    var off = false;
    try {
      await phone.sync();
    } on LinkFailure catch (e) {
      off = e.problem == LinkProblem.revoked;
    }
    w.expect(r, off && phone.revoked, 'تلیفون پوه شو');
    await w.closeDialog();
  });
}

Future<void> _logout(Walker w) async {
  await w.step('وتل', 'له حساب وتل', (r) async {
    // د پروفایل مینو — د سر په کرښه کې، نه د جدول د کرښو ⋮.
    await w.tap(
      find.ancestor(
        of: find.byType(CircleAvatar).hitTestable(),
        matching: find.byType(PopupMenuButton<String>),
      ),
      wait: 900,
    );
    await w.tap(find.byIcon(Icons.logout_rounded), wait: 1800);
    if (w.dialogOpen) {
      await w.tap(
        find.byWidgetPredicate((x) => x is FilledButton).last,
        wait: 1800,
      );
    }
    w.expect(r, w.has('کارن نوم'), 'بېرته د ننوتلو پاڼه');
  });
}
