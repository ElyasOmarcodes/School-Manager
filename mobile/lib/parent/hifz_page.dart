import 'package:flutter/material.dart';
import 'package:school_link/school_link.dart';

import '../core/calendar.dart';
import '../core/design.dart';
import '../core/model.dart';
import '../core/tr.dart';
import '../shared/kit.dart';

class HifzPage extends StatelessWidget {
  final PhoneLink link;
  final Child child;
  const HifzPage({super.key, required this.link, required this.child});

  static const _teal = Color(0xFF0D9488);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final h = link.hifz(child.id);
    final now = Engine.of(context).now();
    if (h == null) {
      return PageFrame(
        title: tr('حفظ'),
        child: Nothing(Icons.menu_book_rounded, tr('لا څه نه دي ثبت شوي')),
      );
    }
    return PageFrame(
      title: tr('حفظ'),
      list: true,
      child: Pull(
        link: link,
        children: [
          Box(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('{0} له ۳۰ پارو حفظ شوې', [h.done.length]),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
                const SizedBox(height: 12),
                for (var r = 0; r < 3; r++)
                  Row(
                    children: [
                      for (var c = 1; c <= 10; c++)
                        Expanded(child: _para(context, r * 10 + c, h)),
                    ],
                  ),
              ],
            ),
          ),
          if (h.records.isNotEmpty) Heading(tr('ورځنی سبق')),
          if (h.records.isNotEmpty)
            Lines([
              for (final x in h.records)
                Line(
                  lead: IconMark(
                    x.grade == 'missed'
                        ? Icons.close_rounded
                        : Icons.menu_book_rounded,
                    _grade(x.grade).$2,
                  ),
                  title: [
                    _kind(x.kind),
                    if (x.surah != null)
                      tr('سورت {0}', [x.surah])
                    else if (x.para != null)
                      tr('پاره {0}', [x.para]),
                  ].join(' · '),
                  detail: [
                    dayWord(x.on, now),
                    if (x.from != null && x.to != null)
                      tr('مخ {0}–{1}', [x.from, x.to]),
                    if (x.mistakes > 0) tr('{0} غلطۍ', [x.mistakes]),
                  ].join(' · '),
                  trail: Pill(_grade(x.grade).$1, color: _grade(x.grade).$2),
                ),
            ]),
        ],
      ),
    );
  }

  Widget _para(BuildContext context, int n, Hifz h) {
    final done = h.done.contains(n);
    return Container(
      height: 30,
      margin: const EdgeInsets.all(2),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: done ? _teal : _teal.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        num_(n),
        style: TextStyle(
          fontSize: 12,
          height: 1.3,
          fontWeight: FontWeight.w600,
          color: done ? Colors.white : context.pal.muted,
        ),
      ),
    );
  }

  static String _kind(String k) => switch (k) {
    'sabaq' => tr('سبق'),
    'sabqi' => tr('سبقي'),
    'manzil' => tr('منزل'),
    _ => k,
  };

  static (String, Color) _grade(String g) => switch (g) {
    'excellent' => (tr('ممتاز'), M.success),
    'good' => (tr('ښه'), _teal),
    'fair' => (tr('منځنی'), M.warning),
    'weak' => (tr('کمزوری'), M.danger),
    _ => (tr('نه دی ویلی'), M.danger),
  };
}
