import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:school_link/school_link.dart';

import '../core/design.dart';
import '../core/engine.dart';
import '../core/tr.dart';
import '../shared/kit.dart';
import 'scan_page.dart';

/// **لومړۍ پاڼه — یوازې یو کار: د پاڼې نښه سکین کړئ.**
///
/// نه پته، نه پورټ، نه پاسورډ. که کمره نه وي: کوډ. که لینک په واټساپ کې
/// راغلی وي: پرې ټک، اپ پخپله پرانیستل کېږي.
class JoinPage extends StatelessWidget {
  /// دویم ښوونځی زیاتول — نو د شاتګ تڼۍ وي.
  final bool more;
  const JoinPage({super.key, this.more = false});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      appBar: more ? AppBar() : null,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight - 32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const LangChips(),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Column(
                      children: [
                        const JoinPicture(),
                        const SizedBox(height: 26),
                        Text(
                          tr('خپل ښوونځی ونښلوئ'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 24,
                            height: 1.4,
                            fontWeight: FontWeight.w700,
                            color: p.ink,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          tr(
                            'ښوونځي تاسو ته یوه پاڼه یا لینک درکړی. یو ځل يې ونښلوئ، بیا به هر څه له کوره وینئ.',
                          ),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14.5,
                            height: 1.9,
                            color: p.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    children: [
                      FilledButton.icon(
                        onPressed: () => push(context, const ScanPage()),
                        icon: const Icon(Icons.qr_code_scanner_rounded),
                        label: Text(tr('د پاڼې نښه سکین کړئ')),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () => push(context, const CodePage()),
                        icon: const Icon(Icons.dialpad_rounded, size: 20),
                        label: Text(tr('کوډ ولیکئ')),
                      ),
                      TextButton.icon(
                        onPressed: () => _paste(context),
                        icon: const Icon(Icons.content_paste_rounded, size: 18),
                        label: Text(tr('لینک مې کاپي کړی')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _paste(BuildContext context) async {
    final d = await Clipboard.getData('text/plain');
    if (!context.mounted) return;
    final link = InviteLink.parse(d?.text ?? '');
    if (link == null) {
      return say(
        context,
        tr('په کاپي شوي متن کې بلنه نشته. لومړی د ښوونځي لینک کاپي کړئ.'),
      );
    }
    await joinWith(context, link);
  }
}

/// د ژبو څلور تڼۍ — په لومړۍ پاڼه کې، چې څوک په نا اشنا ژبه کې بند نه شي.
class LangChips extends StatelessWidget {
  const LangChips({super.key});

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 4,
    alignment: WrapAlignment.center,
    children: [
      for (final l in AppLang.values)
        ChoiceChip(
          label: Text(l.label),
          selected: appLang.value == l,
          onSelected: (_) => setLang(Engine.read(context), l),
        ),
    ],
  );
}

Future<void> setLang(LinkEngine e, AppLang l) {
  appLang.value = l;
  return e.edit((p) => p.lang = l.name);
}

/// تلیفون ← ښوونځی. رسم شوی، نه انځور — په تیاره کې هم سم ښکاري.
class JoinPicture extends StatelessWidget {
  final bool busy;
  const JoinPicture({super.key, this.busy = false});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget node(IconData i, Color c, double s) => Container(
      width: s,
      height: s,
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(s * 0.3),
        border: Border.all(color: p.line),
        boxShadow: [
          BoxShadow(
            color: c.withValues(alpha: 0.16),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Icon(i, size: s * 0.5, color: c),
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        node(Icons.school_rounded, M.primary, 84),
        SizedBox(
          width: 74,
          child: busy
              ? const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.all(Radius.circular(4)),
                    child: LinearProgressIndicator(minHeight: 5),
                  ),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < 5; i++)
                      Container(
                        width: 6,
                        height: 6,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: M.primary.withValues(alpha: 0.25 + i * 0.15),
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
        ),
        node(Icons.phone_android_rounded, M.success, 84),
      ],
    );
  }
}

/// نښلوي: د انتظار پاڼه، بیا بری یا ښکاره دلیل. `true` = ونښلول شو.
Future<bool> joinWith(
  BuildContext context,
  InviteLink link, {
  String? address,
}) async =>
    await push<bool>(context, JoiningPage(link: link, address: address)) ??
    false;

/// د تلیفون نوم چې ښوونځی يې ویني (`Samsung SM-A145`) — په اندروید کې يې
/// `MainActivity` وايي.
Future<String> deviceName() async {
  try {
    return await const MethodChannel(
          'school/phone',
        ).invokeMethod<String>('name') ??
        'Android';
  } on Object {
    return 'Android';
  }
}

class JoiningPage extends StatefulWidget {
  final InviteLink link;
  final String? address;
  const JoiningPage({super.key, required this.link, this.address});

  @override
  State<JoiningPage> createState() => _JoiningPageState();
}

class _JoiningPageState extends State<JoiningPage> {
  LinkFailure? _error;
  bool _busy = true;
  late String? _address = widget.address;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _go());
  }

  Future<void> _go() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final e = Engine.read(context);
    try {
      final l = await e.join(
        widget.link,
        device: await deviceName(),
        address: _address,
      );
      if (!mounted) return;
      say(context, tr('{0} ونښلول شو', [l.schoolName]), good: true);
      Navigator.of(context).popUntil((r) => r.isFirst);
    } on Object catch (x) {
      // هر ناڅاپي حالت هم ځواب لري — کارن د تل لپاره په تمه نه پاتې کېږي.
      if (mounted) {
        setState(() {
          _busy = false;
          _error = x is LinkFailure
              ? x
              : const LinkFailure(LinkProblem.strange);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    // کوډ په لاس لیکل شوی او پته نه لرو: «انټرنټ نشته» به غلط ځواب وي.
    final noAddress =
        _error?.problem == LinkProblem.offline &&
        widget.link.base == null &&
        _address == null;
    return Scaffold(
      appBar: AppBar(automaticallyImplyLeading: !_busy),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                JoinPicture(busy: _busy),
                const SizedBox(height: 28),
                Text(
                  _busy
                      ? tr('ښوونځی نښلول کېږي…')
                      : noAddress
                      ? tr('د ښوونځي پته ولیکئ')
                      : tr('ونه نښلول شو'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _busy
                      ? tr('څو ثانیې. دا یوازې یو ځل دی.')
                      : noAddress
                      ? tr(
                          'له کوره د کوډ تر څنګ هغه وړه پته هم پکار ده چې پر پاڼه لیکل شوې، لکه {0}.',
                          [ltr('post.example.com')],
                        )
                      : troubleWord(_error),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14.5, height: 1.9, color: p.muted),
                ),
                if (noAddress) ...[
                  const SizedBox(height: 18),
                  AddressField(
                    onDone: (t) {
                      _address = t;
                      _go();
                    },
                  ),
                ] else if (!_busy) ...[
                  const SizedBox(height: 22),
                  FilledButton(onPressed: _go, child: Text(tr('بیا هڅه وکړه'))),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: Text(tr('شاته')),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AddressField extends StatefulWidget {
  final void Function(String) onDone;
  const AddressField({super.key, required this.onDone});

  @override
  State<AddressField> createState() => _AddressFieldState();
}

class _AddressFieldState extends State<AddressField> {
  final _text = TextEditingController();
  bool _bad = false;

  void _done() {
    if (LinkEngine.relayAddress(_text.text) == null) {
      setState(() => _bad = true);
    } else {
      widget.onDone(_text.text);
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      TextField(
        controller: _text,
        autofocus: true,
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.url,
        autocorrect: false,
        onSubmitted: (_) => _done(),
        onChanged: (_) => _bad ? setState(() => _bad = false) : null,
        decoration: InputDecoration(
          hintText: 'post.example.com',
          hintTextDirection: TextDirection.ltr,
          errorText: _bad ? tr('دا پته سمه نه ده.') : null,
        ),
      ),
      const SizedBox(height: 12),
      FilledButton(onPressed: _done, child: Text(tr('ونښلوه'))),
    ],
  );
}

// ── کوډ ──────────────────────────────────────────────────

/// شپاړس شمېرې، په څلورو ټوټو کې. غلطه شمېره سمدلاسه پېژني — نه د انټرنټ
/// له ځوابه وروسته.
class CodePage extends StatefulWidget {
  const CodePage({super.key});

  @override
  State<CodePage> createState() => _CodePageState();
}

class _CodePageState extends State<CodePage> {
  final _text = TextEditingController();

  String get _digits => latinDigits(_text.text).replaceAll(RegExp(r'\D'), '');
  bool get _full => _digits.length == InviteCode.length;
  bool get _good => _full && InviteCode.clean(_digits) != null;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _go() => joinWith(context, InviteLink(InviteCode.clean(_digits)!));

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return PageFrame(
      title: tr('کوډ ولیکئ'),
      bottom: FilledButton(
        onPressed: _good ? _go : null,
        child: Text(tr('ونښلوه')),
      ),
      child: Column(
        children: [
          const SizedBox(height: 12),
          Text(
            tr('هغه ۱۶ شمېرې ولیکئ چې د ښوونځي پر پاڼه لیکل شوې دي.'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14.5, height: 1.8, color: p.muted),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _text,
            autofocus: true,
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            inputFormatters: [_Grouped()],
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _good ? _go() : null,
            // یوازې شمېرې — واټن دلته نښلېدونکي توري نه ماتوي.
            style: TextStyle(
              fontSize: 23,
              letterSpacing: 1.5,
              fontWeight: FontWeight.w700,
              color: p.ink,
            ),
            decoration: InputDecoration(
              hintText: '0000 0000 0000 0000',
              hintTextDirection: TextDirection.ltr,
              hintStyle: TextStyle(color: p.faint, fontWeight: FontWeight.w400),
              contentPadding: const EdgeInsets.symmetric(vertical: 20),
            ),
          ),
          const SizedBox(height: 12),
          if (_full)
            Pill(
              _good ? tr('کوډ سم دی') : tr('یوه شمېره غلطه ده — بیا يې وګورئ'),
              color: _good ? M.success : M.danger,
              icon: _good ? Icons.check_rounded : Icons.error_outline_rounded,
            )
          else
            Text(
              tr('{0} شمېرې پاتې', [InviteCode.length - _digits.length]),
              style: TextStyle(fontSize: 13, color: p.muted),
            ),
        ],
      ),
    );
  }
}

class _Grouped extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue old,
    TextEditingValue now,
  ) {
    var d = latinDigits(now.text).replaceAll(RegExp(r'\D'), '');
    if (d.length > InviteCode.length) d = d.substring(0, InviteCode.length);
    final b = StringBuffer();
    for (var i = 0; i < d.length; i++) {
      if (i > 0 && i % 4 == 0) b.write(' ');
      b.write(d[i]);
    }
    final t = '$b';
    return TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
  }
}
