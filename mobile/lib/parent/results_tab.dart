import 'package:flutter/material.dart';
import 'package:school_link/school_link.dart';

import '../core/calendar.dart';
import '../core/design.dart';
import '../core/model.dart';
import '../core/tr.dart';
import '../shared/kit.dart';

class ResultsTab extends StatelessWidget {
  final PhoneLink link;
  final Child child;
  const ResultsTab({super.key, required this.link, required this.child});

  @override
  Widget build(BuildContext context) {
    final all = link.results(child.id);
    final year = all.where((r) => r.type == 'year').toList();
    final rest = all.where((r) => r.type != 'year').toList()
      ..sort((a, b) => b.on.compareTo(a.on));
    return Pull(
      link: link,
      children: [
        if (all.isEmpty)
          Nothing(
            Icons.workspace_premium_rounded,
            tr('لا نمرې نشته'),
            text: tr('کله چې ښوونځی د ازموینې نمرې ثبت کړي، دلته به يې وینئ.'),
          ),
        if (year.isNotEmpty) Heading(tr('د ټول کال پایله')),
        for (final r in year) _card(context, r),
        if (rest.isNotEmpty) Heading(tr('ازموینې')),
        for (final r in rest) _card(context, r),
      ],
    );
  }

  Widget _card(BuildContext context, ExamResult r) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: ResultCard(
      result: r,
      onTap: () => push(context, ResultPage(result: r, child: child)),
    ),
  );
}

(String, Color) outcomeOf(ExamResult r) => switch (r.outcome) {
  'passed' => (tr('کامیاب'), M.success),
  'failed' => (tr('ناکام'), M.danger),
  'partial' => (tr('نمرې لا بشپړې نه دي'), M.warning),
  _ => (tr('نمرې نشته'), const Color(0xFF8A90A6)),
};

class ResultCard extends StatelessWidget {
  final ExamResult result;
  final VoidCallback onTap;
  const ResultCard({super.key, required this.result, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final r = result;
    final (word, color) = outcomeOf(r);
    return Box(
      onTap: onTap,
      child: Row(
        children: [
          Ring(r.percent / 100, color: color, text: percent(r.percent.round())),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15.5,
                    height: 1.5,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
                Text(
                  [
                    tr('{0} له {1}', [decimal(r.got), decimal(r.full)]),
                    if (r.rank != null && r.of != null)
                      tr('مقام {0} له {1}', [r.rank, r.of]),
                  ].join(' · '),
                  style: TextStyle(fontSize: 13, height: 1.7, color: p.muted),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Flexible(child: Pill(word, color: color)),
                    const SizedBox(width: 8),
                    Text(
                      dateShort(r.on),
                      style: TextStyle(fontSize: 12, color: p.faint),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: p.faint),
        ],
      ),
    );
  }
}

/// سلنه — یوه ساده دایره.
class Ring extends StatelessWidget {
  final double value;
  final Color color;
  final String text;
  final double size;
  const Ring(
    this.value, {
    super.key,
    required this.color,
    required this.text,
    this.size = 62,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: Stack(
      fit: StackFit.expand,
      children: [
        CircularProgressIndicator(
          value: value.clamp(0, 1),
          strokeWidth: size * 0.095,
          strokeCap: StrokeCap.round,
          color: color,
          backgroundColor: color.withValues(alpha: 0.14),
        ),
        Center(
          child: Text(
            text,
            style: TextStyle(
              fontSize: size * 0.24,
              height: 1.3,
              fontWeight: FontWeight.w700,
              color: context.pal.ink,
            ),
          ),
        ),
      ],
    ),
  );
}

/// د یوې ازموینې بشپړه پاڼه: هر کتاب، نمره، او کوم یو کمزوری دی.
class ResultPage extends StatelessWidget {
  final ExamResult result;
  final Child child;
  const ResultPage({super.key, required this.result, required this.child});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final r = result;
    final (word, color) = outcomeOf(r);
    final weak = r.marks.where((m) => m.failed).toList();
    return PageFrame(
      title: r.name,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Box(
            child: Row(
              children: [
                Ring(
                  r.percent / 100,
                  color: color,
                  text: percent(r.percent),
                  size: 92,
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        child.name,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: p.ink,
                        ),
                      ),
                      Text(
                        tr('{0} له {1} نمرو', [
                          decimal(r.got),
                          decimal(r.full),
                        ]),
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.8,
                          color: p.inkSoft,
                        ),
                      ),
                      if (r.rank != null)
                        Text(
                          tr('مقام: {0} د {1} شاګردانو ترمنځ', [
                            r.rank,
                            r.of ?? 0,
                          ]),
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.8,
                            color: p.inkSoft,
                          ),
                        ),
                      const SizedBox(height: 6),
                      Pill(word, color: color),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (weak.isNotEmpty) ...[
            const SizedBox(height: 12),
            Box(
              color: M.danger.withValues(alpha: 0.09),
              child: Text(
                tr('مرستې ته اړتیا لري: {0}', [
                  weak.map((m) => m.name).join('، '),
                ]),
                style: TextStyle(fontSize: 14, height: 1.8, color: p.ink),
              ),
            ),
          ],
          Heading(tr('مضامین')),
          Lines([
            for (final m in r.marks)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            m.name,
                            maxLines: 2,
                            style: TextStyle(
                              fontSize: 14.5,
                              height: 1.5,
                              fontWeight: FontWeight.w600,
                              color: p.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          m.absent
                              ? tr('غیرحاضر')
                              : m.got == null
                              ? tr('لا نشته')
                              : tr('{0} له {1}', [
                                  decimal(m.got!),
                                  decimal(m.full),
                                ]),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: m.failed
                                ? M.danger
                                : m.got == null
                                ? p.faint
                                : p.ink,
                          ),
                        ),
                      ],
                    ),
                    if (m.got != null && m.full > 0) ...[
                      const SizedBox(height: 7),
                      Meter(
                        m.got! / m.full,
                        color: m.failed
                            ? M.danger
                            : m.got! / m.full >= 0.8
                            ? M.success
                            : M.info,
                      ),
                    ],
                  ],
                ),
              ),
          ]),
        ],
      ),
    );
  }
}
