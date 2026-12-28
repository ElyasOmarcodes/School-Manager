import 'package:flutter/material.dart';
import 'package:school_link/school_link.dart';

import '../core/design.dart';
import '../core/model.dart';
import '../core/tr.dart';
import '../shared/kit.dart';
import 'send_page.dart';

/// د ي/ی، ګ/گ، ك/ک او شمېرو توپیر لټون نه خرابوي — لکه په ډیسکټاپ کې.
String searchKey(String s) => latinDigits(s)
    .toLowerCase()
    .replaceAll(RegExp('[يېۍئى]'), 'ی')
    .replaceAll(RegExp('[كګگ]'), 'ک')
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll(RegExp('[ةۀ]'), 'ه')
    .replaceAll(RegExp('[\u064b-\u065f\u200c\u200e\u200f-]'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// هره کلیمه باید چېرته وي؛ ترتیب مهم نه دی.
List<Student> findPeople(List<Student> all, String text, [int? section]) {
  final words = searchKey(text).split(' ').where((w) => w.isNotEmpty).toList();
  return [
    for (final s in all)
      if (section == null || s.section == section)
        if (words.every(
          searchKey(
            '${s.name} ${s.father ?? ''} ${s.no} ${s.klass ?? ''} ${s.phone ?? ''}',
          ).contains,
        ))
          s,
  ];
}

class PeoplePage extends StatefulWidget {
  final PhoneLink link;

  /// د ټاکلو لپاره — یو شاګرد راګرځوي.
  final bool pick;
  const PeoplePage({super.key, required this.link, this.pick = false});

  @override
  State<PeoplePage> createState() => _PeoplePageState();
}

class _PeoplePageState extends State<PeoplePage> {
  final _text = TextEditingController();
  int? _section;
  late final List<Student> _all = widget.link.directory;
  late final Map<int, String> _classes = {
    for (final s in _all)
      if (s.section != null && s.klass != null) s.section!: s.klass!,
  };

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final found = findPeople(_all, _text.text, _section);
    return PageFrame(
      title: widget.pick ? tr('شاګرد وټاکئ') : tr('شاګردان'),
      list: true,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _text,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: tr('نوم، د پلار نوم، تلیفون…'),
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _text.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: tr('پاک'),
                        onPressed: () => setState(_text.clear),
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            ),
          ),
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final (id, name) in [
                  (null, tr('ټول')),
                  for (final c in _classes.entries) (c.key, c.value),
                ])
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      label: Text(name),
                      selected: _section == id,
                      onSelected: (_) => setState(() => _section = id),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: found.isEmpty
                ? SingleChildScrollView(
                    child: Nothing(
                      Icons.person_search_rounded,
                      tr('ونه موندل شو'),
                      text: tr('لږ لنډ يې ولیکئ، یا بل ټولګی وټاکئ.'),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.only(bottom: 20),
                    itemCount: found.length,
                    separatorBuilder: (_, _) =>
                        const Divider(indent: 68, endIndent: 16),
                    itemBuilder: (_, i) {
                      final s = found[i];
                      return Line(
                        lead: Face(s.name, size: 42),
                        title: s.name,
                        detail: [
                          if (s.father != null) tr('ولد {0}', [s.father]),
                          ?s.klass,
                        ].join(' · '),
                        onTap: () => widget.pick
                            ? Navigator.pop(context, s)
                            : _open(context, s),
                        trail: widget.pick || s.phone == null
                            ? null
                            : IconButton(
                                tooltip: tr('زنګ ووهئ'),
                                onPressed: () => call(context, s.phone!),
                                icon: Icon(Icons.call_rounded, color: p.muted),
                              ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  void _open(BuildContext context, Student s) => showModalBottomSheet<void>(
    context: context,
    builder: (c) => Sheet(
      title: s.name,
      children: [
        Text(
          [
            if (s.father != null) tr('ولد {0}', [s.father]),
            ?s.klass,
            if (s.no.isNotEmpty) ltr(num_(s.no)),
          ].join(' · '),
          style: TextStyle(fontSize: 14, height: 1.8, color: c.pal.muted),
        ),
        const SizedBox(height: 16),
        if (s.phone != null)
          FilledButton.icon(
            onPressed: () => call(c, s.phone!),
            icon: const Icon(Icons.call_rounded, size: 20),
            label: Text(tr('زنګ: {0}', [ltr(num_(s.phone))])),
          )
        else
          Text(
            tr('د کور تلیفون نه دی ثبت شوی.'),
            style: TextStyle(fontSize: 14, color: c.pal.muted),
          ),
        if (widget.link.can('messages.send')) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () {
              Navigator.pop(c);
              push(context, SendPage(link: widget.link, to: s));
            },
            icon: const Icon(Icons.chat_rounded, size: 20),
            label: Text(tr('کور ته پیغام')),
          ),
        ],
      ],
    ),
  );
}
