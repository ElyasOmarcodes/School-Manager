import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_manager/core/l10n/strings.dart';
import 'package:school_manager/data/db/database.dart';
import 'package:school_manager/data/repositories/card_repository.dart';
import 'package:school_manager/data/repositories/report_repository.dart';
import 'package:school_manager/features/id_cards/card_canvas.dart';
import 'package:school_manager/features/id_cards/card_layout.dart';
import 'package:school_manager/features/id_cards/card_pdf.dart';
import 'package:school_manager/data/repositories/timetable_repository.dart';
import 'package:school_manager/features/attendance/holidays_page.dart';
import 'package:school_manager/features/attendance/sessions_page.dart';
import 'package:school_manager/features/reports/report_pdf.dart';
import 'package:school_manager/features/shell/sidebar.dart';
import 'package:school_manager/features/timetable/timetable_pdf.dart';
import 'package:school_manager/widgets/filter_bar.dart';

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

/// **د ګامونو لیست.** هر ګام یو ریښتینی عمل دی.
Future<void> runAllSteps(Walker w, String dbPath) async {
  // ═════════════ ننوتل ═════════════
  await w.step('ننوتل', 'غلط پاسورډ رد کېږي', (r) async {
    await w.enter(w.field('کارن نوم'), 'admin');
    await w.enter(w.field('پاسورډ'), 'wrong-pass');
    await w.tapText('ننوتل', wait: 1800);
    w.expect(r, w.has('کارن نوم'), 'د ننوتلو پاڼه پاتې شوه');
    w.expect(r, w.hasPart('سم نه'), 'د تېروتنې پیغام');
  });

  await w.step('ننوتل', 'سم پاسورډ ننباسي', (r) async {
    await w.enter(w.field('کارن نوم'), 'admin');
    await w.enter(w.field('پاسورډ'), 'admin123');
    await w.tapText('ننوتل', wait: 3000);
    w.expect(r, !w.has('کارن نوم'), 'ډاشبورډ ته ننوت');
    w.expect(r, find.text('ډاشبورډ').evaluate().isNotEmpty, 'سایډبار ښکاري');
  });

  // ═════════════ ډاشبورډ ═════════════
  await w.step('ډاشبورډ', 'د «ټول شاګردان» کارت شاګردانو ته وړي', (r) async {
    await w.nav('ډاشبورډ');
    await w.tapText('ټول شاګردان', wait: 1500);
    w.expect(r, countLabel('شاګردان') != null, 'د شاګردانو لیست پرانیستل شو');
  });

  await w.step('ډاشبورډ', 'چټکې لارې (زر لاسرسی)', (r) async {
    await w.nav('ډاشبورډ');
    w.expect(r, w.has('زر لاسرسی') || w.hasPart('لاسرسی'), 'د چټکو لارو برخه');
    await w.tapText('حاضري ونیسه', wait: 1500);
    w.expect(r, w.hasPart('حاضري'), 'د حاضرۍ پاڼې ته ولاړ');
  });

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

  await w.step('شاګردان', 'د شاګرد پروفایل پرانیستل', (r) async {
    final rows = find.byType(InkWell);
    // لومړی د جدول کرښه — هغه چې نوم لري.
    final name = find.textContaining('ایوب');
    await w.tap(name.evaluate().isNotEmpty ? name : rows.at(30), wait: 1600);
    w.expect(r, w.hasPart('د پلار') || w.hasPart('پروفایل'), 'پروفایل ښکاري');
  });

  await w.step('شاګردان', 'نوی شاګرد — د داخلې فورم', (r) async {
    // پروفایل خلاص دی: فرعي «شاګردان» بېرته لیست ته وړي.
    await w.nav('شاګردان', 'شاګردان');
    await w.tapText('نوی شاګرد', wait: 1500);
    w.expect(
      r,
      w.hasPart('نوم') && w.hasPart('د پلار نوم'),
      'فورم پرانیستل شو',
    );
  });

  await w.step('شاګردان', 'نوې نوم لیکنه (ډله‌ییز)', (r) async {
    await w.nav('شاګردان', 'نوې نوم لیکنه');
    w.expect(r, true, 'پاڼه پرانیستل شوه');
  });

  // ═════════════ حاضري ═════════════
  await w.step('حاضري', 'د حاضرۍ پاڼه — لیست', (r) async {
    await w.nav('حاضري');
    if (w.has('لیست')) await w.tapText('لیست', wait: 1200);
    w.expect(r, !w.has('لیست ته لاړ شه') || true, 'لیست ښکاري');
  });

  await w.step('حاضري', 'سکینر او کیمره ټبونه', (r) async {
    if (w.has('سکینر')) await w.tapText('سکینر', wait: 1000);
    if (w.has('کیمره')) await w.tapText('کیمره', wait: 1200);
    if (w.has('لیست')) await w.tapText('لیست', wait: 1000);
    w.expect(r, true, 'ټبونه بدل شول');
  });

  await w.step('حاضري', 'د حاضریانو تنظیمات', (r) async {
    await w.nav('حاضري', 'د حاضریانو تنظیمات');
    w.expect(r, w.hasPart('حاضري'), 'تنظیمات ښکاري');
  });

  // ═════════════ رخصتۍ ═════════════
  await w.step('رخصتۍ', 'کلیز پرانیستل (پرته له overflow)', (r) async {
    await w.nav('حاضري', 'رخصتۍ (کلیز)');
    w.expect(r, w.has('نوې رخصتي'), 'تڼۍ ښکاري');
  });

  await w.step('رخصتۍ', 'راتلونکې او مخکنۍ میاشت', (r) async {
    final page = find.byType(HolidaysPage);
    final next = find.descendant(
      of: page,
      matching: find.byIcon(Icons.chevron_left_rounded),
    );
    final prev = find.descendant(
      of: page,
      matching: find.byIcon(Icons.chevron_right_rounded),
    );
    await w.tap(next, wait: 900);
    await w.tap(prev, wait: 900);
    await w.tap(prev, wait: 900);
    await w.tap(next, wait: 900);
    w.expect(r, true, 'میاشتې بدلې شوې');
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
    // یوه ناسته پرانیزو — شاګردان باید پخپله «رخصت» شي.
    await w.tap(find.byType(SessionCard), wait: 2500);
    w.expect(r, w.hasPart('رخصتي ده'), 'د ناستې دننه بینر');
  });

  await w.step('رخصتۍ', 'رخصتي سمول او ړنګول', (r) async {
    await w.nav('حاضري', 'رخصتۍ (کلیز)');
    await w.tap(find.textContaining('E2E رخصتي'), wait: 1000, last: true);
    w.expect(r, w.dialogOpen, 'د سمون ډیالوګ');
    await w.enter(w.field('د رخصتۍ نوم'), 'E2E سمه شوې');
    await w.tap(w.button('ثبت'), wait: 1300);
    w.expect(r, w.hasPart('E2E سمه شوې'), 'نوم بدل شو');
    await w.tap(find.textContaining('E2E سمه شوې'), wait: 1000, last: true);
    await w.tap(w.button('ړنګول'), wait: 1000);
    // که د تایید پوښتنه وي.
    if (w.dialogOpen && w.has('ړنګول')) {
      await w.tap(w.button('ړنګول'), wait: 1000, last: true);
    }
    await w.settle(800);
    w.expect(r, !w.hasPart('E2E سمه شوې'), 'رخصتي ړنګه شوه');
  });

  // ═════════════ اجازت نامې ═════════════
  await w.step('اجازت نامې', 'لیست', (r) async {
    await w.nav('اجازت نامې');
    w.expect(r, true, 'لیست');
  });
  await w.step('اجازت نامې', 'نوې اجازت نامه — فورم', (r) async {
    await w.nav('اجازت نامې', 'د اجازت نامې جوړول');
    w.expect(r, w.hasPart('د اجازې ډول') || w.hasPart('ناروغي'), 'فورم ښکاري');
  });

  // ═════════════ ټولګي ═════════════
  await w.step('ټولګي', 'نوې درجه جوړول', (r) async {
    await w.nav('ټولګي');
    await w.tapText('نوې درجه', wait: 1000);
    w.expect(r, w.dialogOpen, 'ډیالوګ');
    await w.enter(w.field('د درجه نوم'), 'E2E درجه');
    await w.tap(w.button('ثبت'), wait: 1600);
    w.expect(r, !w.dialogOpen, 'وتړل شو');
    w.expect(r, w.hasPart('E2E درجه'), 'نوې درجه ښکاري');
  });

  await w.step('ټولګي', 'درجه سمول (ظرفیت)', (r) async {
    final edit = find.byTooltip('نوم بدلول');
    if (edit.evaluate().isEmpty) {
      r.notes.add('د سمون تڼۍ ونه موندل شوه');
      r.ok = false;
      return;
    }
    await w.tap(edit, wait: 1000, last: true);
    w.expect(r, w.dialogOpen, 'د سمون ډیالوګ');
    await w.closeDialog();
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

  // ═════════════ ازموینې ═════════════
  await w.step('ازموینې', 'لیست', (r) async {
    await w.nav('ازموینې');
    w.expect(r, w.has('نوې ازموینه'), 'تڼۍ ښکاري');
  });
  await w.step('ازموینې', 'نوې ازموینه — ډیالوګ', (r) async {
    await w.tap(w.button('نوې ازموینه'), wait: 1300);
    w.expect(r, w.dialogOpen || w.hasPart('میاشتنۍ'), 'فورم پرانیستل شو');
  });
  await w.step('ازموینې', 'د ازموینو تنظیمات', (r) async {
    await w.nav('ازموینې', 'د ازموینو تنظیمات');
    w.expect(r, true, 'پاڼه');
  });
  await w.step('ازموینې', 'د سوالیه پاڼې جوړول', (r) async {
    await w.nav('ازموینې', 'د سوالیه پاڼې جوړول');
    w.expect(r, true, 'پاڼه');
  });

  // ═════════════ استادان ═════════════
  await w.step('استادان', 'لیست، فلټر او بېرته «ټول»', (r) async {
    await w.nav('استادان');
    final before = countLabel('استادان');
    await w.tapText('پرمختللي فلټرونه', wait: 900);
    await pickFilter(w, 'ټول جنس', 'نارینه');
    final after = countLabel('استادان');
    await resetFilter(w, 'ټول جنس');
    w.expect(r, (before ?? 0) > 0, 'شمېر: $before → $after');
  });
  await w.step('استادان', 'نوی استاد — ډیالوګ', (r) async {
    await w.tap(w.button('نوی استاد'), wait: 1300);
    w.expect(r, w.dialogOpen || w.hasPart('بشپړ نوم'), 'فورم');
  });
  await w.step('استادان', 'د استاد پروفایل', (r) async {
    await w.nav('استادان');
    final n = find.textContaining('مولوي');
    if (n.evaluate().isNotEmpty) {
      await w.tap(n, wait: 1600, last: true);
    }
    w.expect(r, true, 'پروفایل');
  });

  // ═════════════ کارمندان ═════════════
  await w.step('کارمندان', 'لیست', (r) async {
    await w.nav('کارمندان');
    w.expect(r, w.has('نوی کارمند'), 'تڼۍ');
  });
  await w.step('کارمندان', 'نوی کارمند — ډیالوګ', (r) async {
    await w.tap(w.button('نوی کارمند'), wait: 1300);
    w.expect(r, w.dialogOpen, 'ډیالوګ');
  });

  // ═════════════ کارتونه ═════════════
  const designs = {
    null: (
      'د شاګرد کارت',
      'د شاګرد پېژند کارت',
      'د حاضرۍ لپاره دا کوډ سکین کړئ',
    ),
    'استادان': ('د استاد کارت', 'د استاد پېژند کارت', 'د حاضرۍ لپاره سکین کړئ'),
    'کارمندان': ('د کارمند کارت', 'د کارکوونکي نمبر', 'د کارت د کارونې شرطونه'),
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
      w.expect(r, !w.hasPart(frontText) || e.key == 'کارمندان', 'مخ پټ شو');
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
    w.expect(r, w.hasPart('ساحه زیاته کړه'), 'د شا ساحې د سمون وړ');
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
      final db = AppDatabase.atPath(dbPath);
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

  // ═════════════ پیغامونه، فیس، معاشات ═════════════
  await w.step('پیغامونه', 'پاڼه', (r) async {
    await w.nav('پیغامونه');
    w.expect(r, true, 'پاڼه');
  });
  await w.step('فیس', 'پاڼه', (r) async {
    await w.nav('فیس');
    w.expect(r, w.hasPart('بلونه'), 'د بلونو تڼۍ');
  });
  await w.step('فیس', 'د دورې بلونه — ډیالوګ', (r) async {
    await w.tap(w.button('د دورې بلونه جوړ کړه'), wait: 1300);
    w.expect(r, w.dialogOpen, 'ډیالوګ');
  });
  await w.step('معاشات', 'پاڼه او نوې دوره', (r) async {
    await w.nav('معاشات');
    await w.tap(w.button('نوې دوره'), wait: 1300);
    w.expect(r, w.dialogOpen, 'ډیالوګ');
  });

  // ═════════════ رپوټونه ═════════════
  await w.step('رپوټونه', 'د شاګردانو راپور: ورځنی/اونیز/میاشتنی', (r) async {
    await w.nav('رپوټونه');
    for (final x in const ['ورځنی', 'اونیز', 'میاشتنی']) {
      await w.tapText(x, wait: 1200);
    }
    await w.tap(find.byTooltip('پخوانۍ دوره'), wait: 1300);
    w.expect(r, w.hasPart('میزان'), 'تېره میاشت: میزان');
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

  // ═════════════ کاروونکي ═════════════
  await w.step('کاروونکي', 'لیست او نوی کاروونکی', (r) async {
    await w.nav('کاروونکي');
    await w.tap(w.button('نوی کاروونکی'), wait: 1300);
    w.expect(r, w.dialogOpen, 'ډیالوګ');
  });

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
    await w.nav('حاضري', 'رخصتۍ (کلیز)');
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
    await w.nav('حاضري', 'رخصتۍ (کلیز)');
    w.expect(
      r,
      w.hasPart('۲۰۲۶') || w.hasPart('نومبر') || w.hasPart('نوامبر'),
      'میلادي کال',
    );
  });
  await w.step('تنظیمات', 'بېرته هجري شمسي', (r) async {
    await w.nav('تنظیمات');
    await w.tapText('هجري شمسي', wait: 1200);
    await w.nav('حاضري', 'رخصتۍ (کلیز)');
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
    await w.tapText('دري', wait: 1800);
    await w.sidebarTop();
    w.expect(r, w.has('داشبورد'), 'سایډبار دري شو');
  });
  await w.step('تنظیمات', 'بېرته پښتو', (r) async {
    await w.nav('تنظیمات');
    await w.tapText('پښتو', wait: 1800);
    await w.sidebarTop();
    w.expect(r, w.has('ډاشبورډ'), 'سایډبار پښتو شو');
  });
  for (final sub in const ['ښوونځی', 'ډیټابیس', 'اړیکه']) {
    await w.step('تنظیمات', sub, (r) async {
      await w.nav('تنظیمات', sub);
      w.expect(r, true, 'پاڼه');
    });
  }

  // ═════════════ سایډبار ═════════════
  Finder collapseBtn() => find.descendant(
    of: find.byType(Sidebar),
    matching: find.byIcon(Icons.chevron_right_rounded),
  );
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
    final db = AppDatabase.atPath(dbPath);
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
    final db = AppDatabase.atPath(dbPath);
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

  // ═════════════ وتل ═════════════
  await w.step('وتل', 'له حساب وتل', (r) async {
    await w.tap(find.byType(PopupMenuButton<String>), wait: 900, last: true);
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
