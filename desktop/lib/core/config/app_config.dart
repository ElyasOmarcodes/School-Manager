import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../platform/system_bridge.dart';

/// کله چې کارن د کړکۍ × وکېکاږي.
enum CloseAction {
  /// لا نه دی ټاکل شوی — لومړی ځل يې پوښتو.
  ask,

  /// کړکۍ پټېږي، پروګرام د ساعت تر څنګ پاتې کېږي.
  background,

  /// بشپړ بندېږي.
  exit,
}

/// د پروګرام تنظیمات چې **له ډیټابیس څخه بهر** ساتل کېږي.
///
/// ولې بهر؟ ځکه چې د ډیټابیس مسیر پخپله دلته دی — که دننه وای،
/// پروګرام به يې د لوستلو لپاره لومړی ډیټابیس ته اړتیا درلوده.
///
/// ځای: د عامل سیسټم د تنظیماتو پوښۍ —
///   Windows: %APPDATA%\school_manager\config.json
///   Linux:   ~/.config/school_manager/config.json
///   macOS:   ~/Library/Application Support/school_manager/config.json
class AppConfig {
  /// د SQLite فایل بشپړ مسیر. که `null` وي، لومړی ران دی.
  final String? databasePath;

  /// د بیک‌اپ دویم ځای (USB یا شبکه) — اختیاري.
  final String? backupPath;

  /// `ps` | `fa` | `en`
  final String locale;

  /// `system` | `light` | `dark`
  final String themeMode;

  /// `jalali` | `gregorian` | `hijri`
  final String calendar;

  /// ایا د لومړي ران ویزارډ بشپړ شوی؟
  final bool setupComplete;

  /// ایا د تلیفونونو اړیکه چالانه وه؟ یو ځل چې مدیر يې چالان کړي، له هر
  /// بیا پرانیستو سره پخپله چالانېږي — که نه، د والدینو اپ به هر سهار
  /// مړ و تر څو چا په تنظیماتو کې تڼۍ وهلې وای.
  final bool serverOn;

  final CloseAction onClose;

  /// د بندېدو پر مهال د ویندوز خبرتیا.
  final bool closeNotice;

  /// وروستی کارن‌نوم — د ننوتلو په پاڼه کې دمخه ډک وي.
  final String? lastUser;

  /// د **دې کمپیوټر** نښه — په ډیټابیس کې نه، ځکه چې ډیټابیس بل کمپیوټر ته
  /// کاپي کېږي. پوست‌بکس پرې پوهېږي چې دوه کمپیوټرونه یو ښوونځی نه دي.
  final String? instance;

  const AppConfig({
    this.databasePath,
    this.backupPath,
    this.locale = 'ps',
    this.themeMode = 'system',
    this.calendar = 'jalali',
    this.setupComplete = false,
    this.serverOn = false,
    this.onClose = CloseAction.ask,
    this.closeNotice = true,
    this.lastUser,
    this.instance,
  });

  AppConfig copyWith({
    String? databasePath,
    String? backupPath,
    String? locale,
    String? themeMode,
    String? calendar,
    bool? setupComplete,
    bool? serverOn,
    CloseAction? onClose,
    bool? closeNotice,
    String? lastUser,
    String? instance,
  }) {
    return AppConfig(
      databasePath: databasePath ?? this.databasePath,
      backupPath: backupPath ?? this.backupPath,
      locale: locale ?? this.locale,
      themeMode: themeMode ?? this.themeMode,
      calendar: calendar ?? this.calendar,
      setupComplete: setupComplete ?? this.setupComplete,
      serverOn: serverOn ?? this.serverOn,
      onClose: onClose ?? this.onClose,
      closeNotice: closeNotice ?? this.closeNotice,
      lastUser: lastUser ?? this.lastUser,
      instance: instance ?? this.instance,
    );
  }

  Map<String, dynamic> toJson() => {
    'databasePath': databasePath,
    'backupPath': backupPath,
    'locale': locale,
    'themeMode': themeMode,
    'calendar': calendar,
    'setupComplete': setupComplete,
    'serverOn': serverOn,
    'onClose': onClose.name,
    'closeNotice': closeNotice,
    'lastUser': lastUser,
    'instance': instance,
  };

  factory AppConfig.fromJson(Map<String, dynamic> j) => AppConfig(
    databasePath: j['databasePath'] as String?,
    backupPath: j['backupPath'] as String?,
    locale: j['locale'] as String? ?? 'ps',
    themeMode: j['themeMode'] as String? ?? 'system',
    calendar: j['calendar'] as String? ?? 'jalali',
    setupComplete: j['setupComplete'] as bool? ?? false,
    serverOn: j['serverOn'] as bool? ?? false,
    onClose: CloseAction.values.asNameMap()[j['onClose']] ?? CloseAction.ask,
    closeNotice: j['closeNotice'] as bool? ?? true,
    lastUser: j['lastUser'] as String?,
    instance: j['instance'] as String?,
  );
}

/// د تنظیماتو د فایل لوستل او لیکل.
class ConfigStore {
  static const _fileName = 'config.json';
  static const _appDirName = 'school_manager';
  static const _runningName = 'running';

  /// [directory] یوازې د ازموینو لپاره؛ که نه، د عامل سیسټم خپل ځای.
  ConfigStore({Directory? directory}) : _given = directory;

  final Directory? _given;
  Directory? _dir;

  /// یو لیکل د بل په منځ کې نه راځي.
  Future<void> _writing = Future.value();

  Future<Directory> directory() async {
    if (_dir case final d?) return d;
    final base = _given ?? await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, _appDirName));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return _dir = dir;
  }

  Future<File> _file(String name) async =>
      File(p.join((await directory()).path, name));

  /// د تنظیماتو د فایل مسیر — د تنظیماتو په پاڼه کې ښودل کېږي.
  Future<String> configFilePath() async => (await _file(_fileName)).path;

  /// که اصلي فایل خراب وي (برېښنا تللې)، مخکنۍ روغه نسخه لولي — که نه،
  /// پروګرام به د ډیټابیس ځای هېر کړی و او «نوی ښوونځی» به يې ښودلی و.
  Future<AppConfig> load() async {
    for (final name in const [_fileName, '$_fileName.bak']) {
      try {
        final raw = await (await _file(name)).readAsString();
        return AppConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } on Object {
        continue;
      }
    }
    return const AppConfig();
  }

  Future<void> save(AppConfig cfg) {
    final text = const JsonEncoder.withIndent('  ').convert(cfg.toJson());
    return _writing = _writing.catchError((_) {}).then((_) => _write(text));
  }

  Future<void> _write(String text) async {
    final f = await _file(_fileName);
    // لومړی موقت فایل ته لیکو بیا يې بدلوو — چې د برېښنا په تللو
    // سره تنظیمات نیم‌لیکل شوي پاتې نه شي.
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(text, flush: true);
    if (await f.exists()) await f.copy('${f.path}.bak');
    await tmp.rename(f.path);
  }

  // ── د تېر ځل پای ────────────────────────────────────────

  /// پروګرام پیل شو. `true` = تېر ځل سم نه و بند شوی (برېښنا تللې، یا
  /// کمپیوټر په زوره مړ شوی).
  Future<bool> begin() async {
    final f = await _file(_runningName);
    final cut = await f.exists();
    await f.writeAsString('$pid', flush: true);
    return cut;
  }

  /// پروګرام سم بند شو.
  void endSync() {
    final d = _dir;
    if (d == null) return;
    final f = File(p.join(d.path, _runningName));
    if (f.existsSync()) f.deleteSync();
  }
}

/// د یوې ټاکل شوې پوښۍ ازموینه — مخکې له دې چې کارن مخې ته ولاړ شي.
class PathCheck {
  final bool ok;
  final String? errorKey;
  final int? freeBytes;

  const PathCheck._(this.ok, this.errorKey, this.freeBytes);

  const PathCheck.ok(int? free) : this._(true, null, free);
  const PathCheck.fail(String key) : this._(false, key, null);

  /// ازمويي چې پوښۍ شته، د لیکلو وړ ده، او بس‌بس ځای لري.
  static Future<PathCheck> inspect(String dirPath) async {
    final dir = Directory(dirPath);

    if (!await dir.exists()) {
      try {
        await dir.create(recursive: true);
      } catch (_) {
        return const PathCheck.fail('pathCannotCreate');
      }
    }

    // د لیکلو ریښتینې ازموینه — د اجازو په پوښتلو باور نه کوو،
    // ځکه چې په ویندوز کې د شبکې ډرایو دروغ وايي.
    final probe = File(p.join(dirPath, '.sm_write_test'));
    try {
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
    } catch (_) {
      return const PathCheck.fail('pathNotWritable');
    }

    return PathCheck.ok(await _freeSpace(dirPath));
  }

  /// د پاتې ځای اټکل. که ونه شي، `null` راګرځوي — دا کږه نه ده،
  /// یوازې د معلوماتو لپاره ده.
  static Future<int?> _freeSpace(String dirPath) async {
    final system = SystemBridge();
    if (system.supported) return (await system.drive(dirPath))?.free;
    return (await unixDisk(dirPath))?.free;
  }

  /// `df` — یوازې په لینکس کې.
  static Future<({String device, int free})?> unixDisk(String dirPath) async {
    try {
      final r = await Process.run('df', ['-kP', dirPath]);
      final cols = '${r.stdout}'.trim().split('\n')[1].split(RegExp(r'\s+'));
      return (device: cols[0], free: int.parse(cols[3]) * 1024);
    } on Object {
      return null;
    }
  }
}
