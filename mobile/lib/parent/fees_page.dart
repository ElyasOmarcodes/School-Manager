import 'package:flutter/material.dart';
import 'package:school_link/school_link.dart';

import '../core/calendar.dart';
import '../core/design.dart';
import '../core/model.dart';
import '../core/tr.dart';
import '../shared/kit.dart';

class FeesPage extends StatelessWidget {
  final PhoneLink link;
  final Child child;
  const FeesPage({super.key, required this.link, required this.child});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final now = Engine.of(context).now();
    final bills = link.bills(child.id);
    final pays = link.pays(child.id);
    final open = bills.where((b) => b.left > 0).toList()
      ..sort((a, b) => a.due.compareTo(b.due));
    final due = open.fold(0, (s, b) => s + b.left);
    final done = bills.where((b) => b.left == 0).toList();
    return PageFrame(
      title: tr('فیس'),
      list: true,
      child: Pull(
        link: link,
        children: [
          Box(
            child: Row(
              children: [
                IconMark(
                  due > 0 ? Icons.payments_rounded : Icons.verified_rounded,
                  due > 0 ? M.warning : M.success,
                  size: 52,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        due > 0
                            ? tr('{0} افغانۍ', [money(due)])
                            : tr('هېڅ پور نشته'),
                        style: TextStyle(
                          fontSize: 22,
                          height: 1.4,
                          fontWeight: FontWeight.w700,
                          color: p.ink,
                        ),
                      ),
                      Text(
                        due > 0
                            ? tr('د {0} پاتې فیس', [child.name])
                            : child.name,
                        style: TextStyle(fontSize: 13, color: p.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (open.isNotEmpty) ...[
            Heading(tr('پاتې بلونه')),
            Lines([for (final b in open) _bill(context, b, now)]),
          ],
          if (pays.isNotEmpty) ...[
            Heading(tr('تادیات')),
            Lines([
              for (final x in pays.take(20))
                Line(
                  lead: const IconMark(Icons.receipt_long_rounded, M.success),
                  title: tr('{0} افغانۍ', [money(x.amount)]),
                  detail: '${x.name} · ${dateLong(x.on)}',
                  trail: x.no.isEmpty
                      ? null
                      : Text(
                          ltr(num_(x.no)),
                          style: TextStyle(fontSize: 12, color: p.muted),
                        ),
                ),
            ]),
          ],
          if (done.isNotEmpty) ...[
            Heading(tr('ورکړل شوي بلونه')),
            Lines([for (final b in done.take(12)) _bill(context, b, now)]),
          ],
          if (bills.isEmpty)
            Nothing(Icons.payments_rounded, tr('لا هېڅ بل نشته')),
        ],
      ),
    );
  }

  Widget _bill(BuildContext context, Bill b, DateTime now) {
    final late = b.left > 0 && dayOf(b.due).isBefore(dayOf(now));
    final color = b.left == 0
        ? M.success
        : late
        ? M.danger
        : M.warning;
    return Line(
      lead: IconMark(
        b.left == 0
            ? Icons.check_rounded
            : late
            ? Icons.priority_high_rounded
            : Icons.schedule_rounded,
        color,
      ),
      title: '${b.name} · ${periodWord(b.period)}',
      detail: [
        if (b.left == 0)
          b.status == 'waived' ? tr('معاف شوی') : tr('ورکړل شوی')
        else if (late)
          tr('وخت يې تېر دی: {0}', [dateShort(b.due)])
        else
          tr('تر {0}', [dateShort(b.due)]),
        if (b.discount > 0) tr('تخفیف {0}', [money(b.discount)]),
        if (b.left > 0 && b.paid > 0) tr('{0} ورکړل شوي', [money(b.paid)]),
      ].join(' · '),
      trail: Text(
        money(b.left > 0 ? b.left : b.amount - b.discount),
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: b.left > 0 ? context.pal.ink : context.pal.muted,
        ),
      ),
    );
  }
}
