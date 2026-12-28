import 'dart:async';

import 'package:flutter/material.dart';
import 'package:school_link/school_link.dart';

import '../core/calendar.dart';
import '../core/design.dart';
import '../core/model.dart';
import '../core/tr.dart';
import '../shared/kit.dart';

class MessagesTab extends StatefulWidget {
  final PhoneLink link;

  /// پاڼه په رښتیا مخې ته ده — یوازې هغه وخت پیغامونه «لوستل» کېږي.
  final bool active;
  const MessagesTab({super.key, required this.link, required this.active});

  @override
  State<MessagesTab> createState() => _MessagesTabState();
}

class _MessagesTabState extends State<MessagesTab> {
  /// هغه چې د پاڼې د پرانیستلو پر مهال نوي وو — نښه يې ژر نه ورکېږي.
  final _fresh = <int>{};

  void _read() {
    if (!widget.active) return;
    final e = Engine.read(context);
    final ids = [
      for (final m in widget.link.messages)
        if (!m.read && !e.seen(widget.link, m.id)) m.id,
    ];
    if (ids.isEmpty) return;
    _fresh.addAll(ids);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(e.markRead(widget.link, ids)),
    );
  }

  @override
  void didUpdateWidget(MessagesTab old) {
    super.didUpdateWidget(old);
    if (!widget.active) _fresh.clear();
  }

  @override
  Widget build(BuildContext context) {
    final e = Engine.of(context);
    _read();
    final p = context.pal;
    final now = e.now();
    final kids = widget.link.children;
    final list = widget.link.messages..sort((a, b) => b.at.compareTo(a.at));
    return Pull(
      link: widget.link,
      children: [
        if (list.isEmpty)
          Nothing(
            Icons.chat_bubble_outline_rounded,
            tr('هېڅ پیغام نشته'),
            text: tr('د ښوونځي اعلانونه او خبرونه به دلته راځي.'),
          ),
        for (final (i, m) in list.indexed) ...[
          if (i == 0 || dayOf(list[i - 1].at) != dayOf(m.at))
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 6 : 18, bottom: 8),
              child: Text(
                dayWord(m.at, now),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: p.muted),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _Bubble(
              m,
              fresh: _fresh.contains(m.id),
              child: kids.length > 1
                  ? kids.where((c) => c.id == m.child).firstOrNull
                  : null,
            ),
          ),
        ],
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  final Msg m;
  final bool fresh;
  final Child? child;
  const _Bubble(this.m, {required this.fresh, this.child});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final (icon, color, word) = switch (m.kind) {
      'absence' => (Icons.person_off_rounded, M.danger, tr('غیرحاضري')),
      'leave' => (Icons.event_available_rounded, M.info, tr('رخصتي')),
      'fee' => (Icons.payments_rounded, M.warning, tr('فیس')),
      'announcement' => (Icons.campaign_rounded, M.primary, tr('اعلان')),
      _ => (Icons.chat_rounded, M.primary, tr('پیغام')),
    };
    return Box(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconMark(icon, color, size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        [word, ?child?.name].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: p.muted,
                        ),
                      ),
                    ),
                    if (fresh)
                      Container(
                        width: 8,
                        height: 8,
                        margin: const EdgeInsetsDirectional.only(end: 6),
                        decoration: const BoxDecoration(
                          color: M.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    Text(
                      num_(
                        '${'${m.at.hour}'.padLeft(2, '0')}:'
                        '${'${m.at.minute}'.padLeft(2, '0')}',
                      ),
                      style: TextStyle(fontSize: 12, color: p.faint),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                // د ښوونځي متن په خپل لوري — که اپ په بله ژبه هم وي.
                SizedBox(
                  width: double.infinity,
                  child: SelectableText(
                    m.body,
                    textDirection: directionOf(m.body),
                    style: TextStyle(
                      fontSize: 14.5,
                      height: 1.85,
                      color: p.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
