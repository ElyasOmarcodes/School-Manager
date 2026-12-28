import 'package:flutter/material.dart';
import 'package:school_link/school_link.dart';

import '../core/design.dart';
import '../core/model.dart';
import '../core/tr.dart';
import '../shared/kit.dart';
import 'people_page.dart';

/// اعلان: ټولو ته، یوه ټولګي ته، یا یوه کور ته.
class SendPage extends StatefulWidget {
  final PhoneLink link;
  final Student? to;
  const SendPage({super.key, required this.link, this.to});

  @override
  State<SendPage> createState() => _SendPageState();
}

class _SendPageState extends State<SendPage> {
  final _text = TextEditingController();
  late Student? _one = widget.to;
  int? _section;
  late final Map<int, String> _classes = {
    for (final s in widget.link.directory)
      if (s.section != null && s.klass != null) s.section!: s.klass!,
  };

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String get _whom => _one != null
      ? tr('د {0} کور', [_one!.name])
      : _section != null
      ? tr('{0}: ټول کورونه', [_classes[_section]])
      : tr('د ښوونځي ټول کورونه');

  Future<void> _send() async {
    final e = Engine.read(context);
    final nav = Navigator.of(context);
    if (_one == null &&
        !await confirm(
          context,
          title: tr('اعلان ولېږل شي؟'),
          text: _whom,
          yes: tr('هو، ولېږئ'),
        )) {
      return;
    }
    if (!mounted) return;
    say(context, tr('پیغام د لېږلو په لار کې دی.'), good: true);
    nav.pop();
    await e.ask(widget.link, 'msg.send', {
      'body': _text.text.trim(),
      if (_one != null) 'ids': [_one!.id] else 'section': ?_section,
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return PageFrame(
      title: _one == null ? tr('نوی اعلان') : tr('کور ته پیغام'),
      bottom: FilledButton.icon(
        onPressed: _text.text.trim().isEmpty ? null : _send,
        icon: const Icon(Icons.send_rounded, size: 20),
        label: Text(tr('ولېږئ')),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(tr('چا ته؟')),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: Text(tr('ټول کورونه')),
                selected: _one == null && _section == null,
                onSelected: (_) => setState(() {
                  _one = null;
                  _section = null;
                }),
              ),
              ChoiceChip(
                label: Text(
                  _section == null ? tr('یو ټولګی…') : _classes[_section]!,
                ),
                selected: _one == null && _section != null,
                onSelected: (_) => _pickClass(),
              ),
              ChoiceChip(
                label: Text(_one?.name ?? tr('یو کور…')),
                selected: _one != null,
                onSelected: (_) async {
                  final s = await push<Student>(
                    context,
                    PeoplePage(link: widget.link, pick: true),
                  );
                  if (s != null) setState(() => _one = s);
                },
              ),
            ],
          ),
          Heading(tr('پیغام')),
          TextField(
            controller: _text,
            minLines: 5,
            maxLines: 12,
            maxLength: 1000,
            onChanged: (_) => setState(() {}),
            textDirection: directionOf(_text.text),
            decoration: InputDecoration(
              hintText: tr('لکه: سبا د واورې له امله رخصتي ده.'),
              counterText: '',
            ),
          ),
          const SizedBox(height: 8),
          Text(_whom, style: TextStyle(fontSize: 13, color: p.muted)),
        ],
      ),
    );
  }

  Future<void> _pickClass() async {
    final id = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (c) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(c).height * 0.75,
        ),
        child: Sheet(
          title: tr('ټولګی وټاکئ'),
          children: [
            for (final x in _classes.entries)
              Line(title: x.value, onTap: () => Navigator.pop(c, x.key)),
          ],
        ),
      ),
    );
    if (id != null) {
      setState(() {
        _one = null;
        _section = id;
      });
    }
  }
}
