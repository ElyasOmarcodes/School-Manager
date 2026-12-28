import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/cupertino.dart' show CupertinoLocalizations;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:school_link/school_link.dart';

import 'boss/boss_shell.dart';
import 'core/alerts.dart';
import 'core/calendar.dart';
import 'core/design.dart';
import 'core/engine.dart';
import 'core/tr.dart';
import 'join/join_page.dart';
import 'parent/parent_shell.dart';
import 'settings/settings_page.dart';
import 'shared/kit.dart';

class SchoolApp extends StatefulWidget {
  final LinkEngine engine;
  const SchoolApp({super.key, required this.engine});

  @override
  State<SchoolApp> createState() => _SchoolAppState();
}

class _SchoolAppState extends State<SchoolApp> with WidgetsBindingObserver {
  final _nav = GlobalKey<NavigatorState>();
  final _parent = GlobalKey<ParentShellState>();
  final _boss = GlobalKey<BossShellState>();
  final _subs = <StreamSubscription<Object?>>[];
  LinkEngine get e => widget.engine;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    e.addListener(_changed);
    e.onReport = (l, r) async {
      if (l.push != null && l.pushToken == null) unawaited(Push.start(e));
      // اپ مخې ته دی → معلومات پخپله ښکاري؛ که نه، خبرتیا.
      if (_front) return;
      await Alerts.announce(e, l, r);
    };
    e.onAnswer = (l, a) {
      final c = _nav.currentContext;
      if (c == null || !_front || a.ok) return;
      say(c, whyWord(a.why));
    };
    if (Alerts.supported) {
      final links = AppLinks();
      _subs
        ..add(links.uriLinkStream.listen((u) => _invited('$u')))
        ..add(Alerts.taps.listen(_go));
      unawaited(
        Alerts.opened().then((t) {
          if (t != null) _go(t);
        }),
      );
      unawaited(Alerts.start(e));
    }
    e.watch();
    unawaited(e.refreshAll());
  }

  bool get _front {
    final s = WidgetsBinding.instance.lifecycleState;
    return s == null || s == AppLifecycleState.resumed;
  }

  int _count = -1;
  void _changed() {
    final l = e.current;
    if (l != null) {
      setSchoolCalendar((l.part('head')['school'] as Map?)?['cal'] as String?);
    }
    // لومړی تړاو: د خبرتیاوو اجازه (یو ځل).
    if (e.links.length > _count && _count == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _nav.currentContext;
        if (c != null && c.mounted) unawaited(askAlertsOnce(c));
      });
    }
    _count = e.links.length;
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) {
      unawaited(e.reload().then((_) => e.refreshAll()));
      e.watch();
      unawaited(Alerts.clear());
    } else if (s == AppLifecycleState.paused) {
      e.rest();
    }
  }

  /// د بلنې لینک له براوزر، واټساپ یا کمرې راغی.
  void _invited(String text) {
    final link = InviteLink.parse(text);
    if (link == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _nav.currentState?.overlay?.context;
      if (c == null) return;
      _nav.currentState!.popUntil((r) => r.isFirst);
      _nav.currentState!.push(
        MaterialPageRoute<bool>(builder: (_) => JoiningPage(link: link)),
      );
    });
  }

  void _go(AlertTarget t) {
    final l = e.links.where((l) => l.id == t.link).firstOrNull;
    if (l == null) return;
    e.select(l, t.child);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _nav.currentState?.popUntil((r) => r.isFirst);
      _parent.currentState?.go(t.page, t.child);
      _boss.currentState?.go(t.page, t.child);
    });
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    e.removeListener(_changed);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = e.current;
    return Engine(
      engine: e,
      child: ValueListenableBuilder(
        valueListenable: appLang,
        builder: (context, lang, _) => MaterialApp(
          navigatorKey: _nav,
          title: tr('زما ښوونځی'),
          debugShowCheckedModeBanner: false,
          theme: buildMobileTheme(Brightness.light),
          darkTheme: buildMobileTheme(Brightness.dark),
          themeMode: switch (e.prefs.theme) {
            'light' => ThemeMode.light,
            'dark' => ThemeMode.dark,
            _ => ThemeMode.system,
          },
          // د Material خپل متنونه (شاته، بندول…) په هره ژبه.
          locale: Locale(lang.name),
          supportedLocales: [for (final x in AppLang.values) Locale(x.name)],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            _Cupertino(),
          ],
          builder: (context, child) => Directionality(
            textDirection: lang.direction,
            // د زوړ چا لپاره لوی لیک — خو نه دومره چې پاڼه ماته شي.
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.35,
              child: child!,
            ),
          ),
          home: l == null
              ? const JoinPage()
              : l.isManager
              ? BossShell(key: _boss, link: l)
              : ParentShell(key: _parent, link: l),
        ),
      ),
    );
  }
}

/// د Cupertino کتابتون پښتو نه لري (د متن د ټاکلو منو ترې کار اخلي) — دري يې
/// ځای نیسي.
class _Cupertino extends LocalizationsDelegate<CupertinoLocalizations> {
  const _Cupertino();
  static const _real = GlobalCupertinoLocalizations.delegate;

  @override
  bool isSupported(Locale l) => true;
  @override
  Future<CupertinoLocalizations> load(Locale l) =>
      _real.load(_real.isSupported(l) ? l : const Locale('fa'));
  @override
  bool shouldReload(_Cupertino old) => false;
}
