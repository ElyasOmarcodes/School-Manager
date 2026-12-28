import 'dart:convert';
import 'dart:io';

import 'package:school_link/school_link.dart';

/// د کارن خوښې، او هغه څه چې اپ باید په یاد ولري.
class Prefs {
  String? lang;

  /// `light` | `dark` | `null` = د تلیفون په څېر.
  String? theme;
  String? link;
  Map<String, int> child;

  /// د خبرتیا ډولونه چې کارن بند کړي دي.
  Set<String> muted;

  /// د خبرتیاوو د اجازې پاڼه یو ځل ښودل شوې.
  bool askedAlerts;

  /// د روانې بلنې نښه — که نښلول نیمایي پاتې شي، هماغه تلیفون بیا راځي.
  String? joinCode, joinToken;
  Prefs({
    this.lang,
    this.theme,
    this.link,
    Map<String, int>? child,
    Set<String>? muted,
    this.askedAlerts = false,
    this.joinCode,
    this.joinToken,
  }) : child = child ?? {},
       muted = muted ?? {};

  Map<String, Object?> toJson() => {
    'lang': lang,
    'theme': theme,
    'link': link,
    'child': child,
    'muted': [...muted],
    'askedAlerts': askedAlerts,
    'joinCode': joinCode,
    'joinToken': joinToken,
  };
  static Prefs parse(Object? j) => j is! Map<String, dynamic>
      ? Prefs()
      : Prefs(
          lang: j['lang'] as String?,
          theme: j['theme'] as String?,
          link: j['link'] as String?,
          child: (j['child'] as Map?)?.cast<String, int>(),
          muted: {...(j['muted'] as List? ?? const []).cast<String>()},
          askedAlerts: j['askedAlerts'] == true,
          joinCode: j['joinCode'] as String?,
          joinToken: j['joinToken'] as String?,
        );
}

/// **ټول معلومات د تلیفون په خپله خوندي پوښۍ کې** — هر تړاو یو فایل.
///
/// لیکل دوه ګامه دي: لومړی بل فایل، بیا نوم بدلول. که بټرۍ همدا شېبه خلاصه
/// شي، زوړ فایل روغ پاتې کېږي — تړاو هېڅکله نه ورکېږي.
class LinkBook {
  final Directory dir;
  LinkBook(this.dir);

  Directory get _links => Directory('${dir.path}/links');
  File _file(String id) => File('${_links.path}/$id.json');
  File get _prefs => File('${dir.path}/prefs.json');

  Future<List<PhoneLink>> load() async {
    if (!await _links.exists()) return [];
    final out = <PhoneLink>[];
    await for (final f in _links.list()) {
      if (f is! File || !f.path.endsWith('.json')) continue;
      final l = PhoneLink.parse(await _read(f));
      if (l != null) out.add(l);
    }
    return out..sort((a, b) => a.schoolName.compareTo(b.schoolName));
  }

  Future<PhoneLink?> one(String id) async =>
      PhoneLink.parse(await _read(_file(id)));

  Future<void> save(PhoneLink l) => _write(_file(l.id), l.toJson());

  Future<void> remove(String id) async {
    final f = _file(id);
    if (await f.exists()) await f.delete();
  }

  Future<Prefs> prefs() async => Prefs.parse(await _read(_prefs));
  Future<void> savePrefs(Prefs p) => _write(_prefs, p.toJson());

  // ── ─────────────────────────────────────────────────────

  static Future<Object?> _read(File f) async {
    try {
      return jsonDecode(await f.readAsString());
    } on Object {
      return null;
    }
  }

  static final _queue = <String, Future<void>>{};

  /// د یوه فایل لیکنې یو په بل پسې.
  static Future<void> _write(File f, Object json) {
    final text = jsonEncode(json);
    final before = _queue[f.path] ?? Future<void>.value();
    return _queue[f.path] = before.catchError((Object _) {}).then((_) async {
      await f.parent.create(recursive: true);
      final part = File('${f.path}.part');
      await part.writeAsString(text, flush: true);
      await part.rename(f.path);
    });
  }
}
