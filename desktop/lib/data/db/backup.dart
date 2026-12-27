import 'dart:io';
import 'dart:isolate';

import 'package:drift/drift.dart' show Variable;
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' show OpenMode, SqliteException, sqlite3;

import 'database.dart';
import '../../core/l10n/tr.dart';

/// یو ساتل شوی بیک‌اپ فایل.
class BackupFile {
  final String path;
  final DateTime takenAt;
  final int bytes;

  const BackupFile({
    required this.path,
    required this.takenAt,
    required this.bytes,
  });

  String get name => p.basename(path);

  String get sizeLabel {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

sealed class BackupResult {
  const BackupResult();
}

class BackupOk extends BackupResult {
  final BackupFile file;
  const BackupOk(this.file);
}

class BackupFailed extends BackupResult {
  final String reason;
  const BackupFailed(this.reason);
}

/// د بېرته راوستلو پایله.
sealed class RestoreResult {
  const RestoreResult();
}

class RestoreOk extends RestoreResult {
  /// د اوسني ډیټابیس خوندي کاپي — که د راوستلو پرېکړه غلطه وه.
  final String? safetyCopy;
  const RestoreOk(this.safetyCopy);
}

class RestoreFailed extends RestoreResult {
  final String reason;
  const RestoreFailed(this.reason);
}

/// د ډیټابیس بیک‌اپ او بیرته راوستل.
///
/// **دا ولې یوه ساده فایل کاپي نه ده؟**
///
/// ډیټابیس **WAL** حالت کاروي — نو وروستي بدلونونه ښايي لا هم په
/// `school.db-wal` کې وي، نه په `school.db` کې. او که د کاپي په منځ کې
/// یو موبایل حاضري ولېږي، د کاپي یوه برخه زړه او بله نوې وي: خراب فایل.
///
/// نو کاپي SQLite پخپله اخلي (`VACUUM INTO`): د یوې شېبې بشپړ عکس، په
/// **یوه** فایل کې — بې `-wal` او `-shm`، چې پر USB هېڅ شی پاتې نشي.
class DatabaseBackup {
  const DatabaseBackup._();

  static const String prefix = 'school-backup-';

  /// یو بیک‌اپ اخلي او مسیر يې راګرځوي.
  static Future<BackupResult> create({
    required AppDatabase db,
    required String databasePath,
    required String targetDir,
    DateTime? now,
  }) async {
    final at = now ?? DateTime.now();

    try {
      final source = File(databasePath);
      if (!await source.exists()) {
        return BackupFailed(tr('د ډیټابیس فایل ونه موندل شو.'));
      }

      final dir = Directory(targetDir);
      if (!await dir.exists()) await dir.create(recursive: true);

      final target = p.join(dir.path, '$prefix${_stamp(at)}.db');

      // **نیمګړې کاپي** (ډیسک ډک شو، USB وایستل شو) باید د بیک‌اپ نوم ونه
      // لري: لومړی بل نوم، کتنه، او یوازې بیا اصلي نوم. په جلا isolate
      // کې، چې پرده ونه درېږي.
      final part = File('$target.part');
      if (await part.exists()) await part.delete();
      final whole = await Isolate.run(() => _snapshot(databasePath, part.path));
      if (!whole) {
        if (await part.exists()) await part.delete();
        return BackupFailed(
          tr('کاپي نیمګړې وه — ښايي ځای نه وي یا ډرایو وایستل شوی.'),
        );
      }
      await part.rename(target);

      await syncPhotos(from: p.dirname(databasePath), to: dir.path);

      final stat = await File(target).stat();
      return BackupOk(BackupFile(path: target, takenAt: at, bytes: stat.size));
    } on FileSystemException catch (e) {
      return BackupFailed(
        tr('لیکل ونه شول: {0}', [e.osError?.message ?? e.message]),
      );
    } on Object catch (e) {
      return BackupFailed('$e');
    }
  }

  /// `false` = کاپي نه ده بشپړه. خراب ډیټابیس هم دلته ناکامېږي — ښه ده:
  /// که نه، ۳۰ خرابې کاپي به ۳۰ روغې وباسي.
  static bool _snapshot(String from, String to) {
    try {
      final d = sqlite3.open(from, mode: OpenMode.readOnly);
      try {
        d.execute("VACUUM INTO '${to.replaceAll("'", "''")}'");
      } finally {
        d.dispose();
      }
      return DatabaseFile.isValidSqlite(to);
    } on SqliteException {
      return false;
    }
  }

  /// د یوې پوښۍ بیک‌اپونه — نوی مخکې.
  static Future<List<BackupFile>> list(String dir) async {
    final d = Directory(dir);
    if (!await d.exists()) return const [];

    final out = <BackupFile>[];
    await for (final e in d.list()) {
      if (e is! File) continue;
      final name = p.basename(e.path);
      if (!name.startsWith(prefix) || !name.endsWith('.db')) continue;

      final stat = await e.stat();
      out.add(
        BackupFile(
          path: e.path,
          takenAt: _stampOf(name) ?? stat.modified,
          bytes: stat.size,
        ),
      );
    }
    out.sort((a, b) => b.takenAt.compareTo(a.takenAt));
    return out;
  }

  /// زاړه بیک‌اپونه پاکوي — یوازې وروستي `keep` پاتې کېږي.
  ///
  /// **ولې پخپله؟** ځکه چې د ورځې یو بیک‌اپ په یوه کال کې ۳۶۵
  /// فایلونه دي. یو مدیر يې نه پاکوي — بیا USB ډکېږي او بیک‌اپ
  /// غلی درېږي.
  static Future<int> prune(String dir, {int keep = 30}) async {
    final all = await list(dir);
    if (all.length <= keep) return 0;

    var removed = 0;
    for (final f in all.skip(keep)) {
      try {
        await File(f.path).delete();
        for (final ext in const ['-wal', '-shm']) {
          final extra = File('${f.path}$ext');
          if (await extra.exists()) await extra.delete();
        }
        removed++;
      } on FileSystemException {
        // یو قفل شوی فایل نباید پاکول ودروي.
      }
    }
    return removed;
  }

  /// **ورځنی بیک‌اپ، پخپله** — په ورځ کې یو ځل. که نننی شته، یا پوښۍ
  /// نشته (USB ایستل شوی)، `null`؛ ډاشبورډ د زاړه بیک‌اپ خبرداری ورکوي.
  ///
  /// پوښۍ دلته **نه جوړوو**: که USB نه وي، «/media/usb» به د همدې کمپیوټر
  /// پر ډیسک جوړه شوې وه او مدیر به ګومان کاوه چې بیک‌اپ لري.
  static Future<BackupResult?> daily({
    required AppDatabase db,
    required String databasePath,
    required String targetDir,
    DateTime? now,
  }) async {
    final at = now ?? DateTime.now();
    if (!await Directory(targetDir).exists()) return null;
    final last = (await list(targetDir)).firstOrNull?.takenAt;
    if (last != null &&
        last.year == at.year &&
        last.month == at.month &&
        last.day == at.day) {
      return null;
    }
    final r = await create(
      db: db,
      databasePath: databasePath,
      targetDir: targetDir,
      now: at,
    );
    if (r is BackupOk) await prune(targetDir);
    return r;
  }

  /// انځورونه (شاګردان، استادان، لوګو) د ډیټابیس تر څنګ فایلونه دي.
  /// یوازې نوي او بدل شوي کاپي کېږي — نو ورځنی بیک‌اپ چټک پاتې کېږي.
  ///
  /// [missingOnly] — د بېرته راوستلو لپاره: موجود انځور نه بدلوي.
  static Future<int> syncPhotos({
    required String from,
    required String to,
    bool missingOnly = false,
  }) async {
    final source = Directory(p.join(from, 'photos'));
    if (p.equals(from, to) || !await source.exists()) return 0;
    var copied = 0;
    await for (final e in source.list(recursive: true, followLinks: false)) {
      if (e is! File) continue;
      final target = File(p.join(to, p.relative(e.path, from: from)));
      if (await target.exists()) {
        if (missingOnly) continue;
        final a = await e.stat(), b = await target.stat();
        if (a.size == b.size && !a.modified.isAfter(b.modified)) continue;
      }
      await target.parent.create(recursive: true);
      await e.copy(target.path);
      copied++;
    }
    return copied;
  }

  /// ایا دا فایل پرانیستل کېدای شي؟ `null` = هو؛ که نه، علت.
  static String? problemOf(String path) {
    if (!File(path).existsSync()) return tr('فایل ونه موندل شو.');
    final peek = DatabaseFile.peek(path);
    if (peek == null) return tr('دا فایل روغ ډیټابیس نه دی.');
    if (!peek.hasSchool || !peek.hasUsers) {
      return tr('دا د دې پروګرام ډیټابیس نه دی، یا تش دی.');
    }
    if (peek.version > AppDatabase.version) {
      return tr(
        'دا فایل د پروګرام په نوې نسخه جوړ شوی — لومړی پروګرام نوی کړئ.',
      );
    }
    return null;
  }

  /// **له بیک‌اپه بېرته راوستل.** مخکې باید ډیټابیس تړل شوی وي.
  ///
  /// ترتیب: د بیک‌اپ کتنه ← د اوسني ډیټابیس خوندي کاپي ← نوی فایل جلا
  /// لیکل او کتل ← یوازې بیا ځای پر ځای کول. که په هر ګام کې ستونزه
  /// راشي، اوسنی ډیټابیس لاس نه خوړلی پاتې کېږي.
  static Future<RestoreResult> restore({
    required String backupPath,
    required String databasePath,
    DateTime? now,
  }) async {
    if (p.equals(backupPath, databasePath)) {
      return RestoreFailed(tr('دا هماغه ډیټابیس دی چې اوس پرانیستی دی.'));
    }
    final problem = problemOf(backupPath);
    if (problem != null) return RestoreFailed(problem);

    final fresh = File('$databasePath.new');
    try {
      final current = File(databasePath);
      String? safety;
      if (await current.exists()) {
        _checkpoint(databasePath);
        safety = p.join(
          p.dirname(databasePath),
          'school-before-restore-${_stamp(now ?? DateTime.now())}.db',
        );
        await current.copy(safety);
      }

      await File(backupPath).copy(fresh.path);
      if (!DatabaseFile.isValidSqlite(fresh.path)) {
        await fresh.delete();
        return RestoreFailed(tr('کاپي نیمګړې وه — ښايي په ډیسک کې ځای نه وي.'));
      }
      // د زاړه فایل WAL باید پر نوي ونه لګېږي — ډیټابیس به خراب شي.
      for (final base in [databasePath, fresh.path]) {
        for (final ext in const ['-wal', '-shm']) {
          final f = File('$base$ext');
          if (await f.exists()) await f.delete();
        }
      }
      await fresh.rename(databasePath);
      await syncPhotos(
        from: p.dirname(backupPath),
        to: p.dirname(databasePath),
        missingOnly: true,
      );
      return RestoreOk(safety);
    } on FileSystemException catch (e) {
      if (await fresh.exists()) await fresh.delete();
      return RestoreFailed(
        tr('لیکل ونه شول: {0}', [e.osError?.message ?? e.message]),
      );
    }
  }

  /// بېرته راوستل شوی فایل روغ ښکارېده خو پرانیستل نه شو — مخکنی ډیټابیس
  /// له خوندي کاپي بېرته ږدو. خوندي کاپي پاتې کېږي.
  static Future<void> undoRestore({
    required String safetyCopy,
    required String databasePath,
  }) async {
    for (final ext in const ['-wal', '-shm']) {
      final f = File('$databasePath$ext');
      if (await f.exists()) await f.delete();
    }
    await File(safetyCopy).copy(databasePath);
  }

  /// **د انځورونو پتې له دې کمپیوټر سره برابروي.**
  ///
  /// پته بشپړه ساتل کېږي (`D:\\مدرسه\\photos\\…`). کله چې ډیټابیس بلې پوښۍ یا
  /// بل کمپیوټر ته لاړ شي، انځورونه ورسره دي خو پتې زړې دي — نو ټول به
  /// ورک ښکارېدل. یوازې هغه پتې بدلېږي چې فایل يې دلته رښتیا شته.
  static Future<int> relinkPhotos(AppDatabase db, String databasePath) async {
    const tables = {
      'students': 'photo_path',
      'teachers': 'photo_path',
      'staff_members': 'photo_path',
      'schools': 'logo_path',
    };
    final root = p.join(p.dirname(databasePath), 'photos');
    if (!await Directory(root).exists()) return 0;
    var changed = 0;
    for (final MapEntry(key: table, value: column) in tables.entries) {
      final rows = await db
          .customSelect(
            "SELECT id, $column AS f FROM $table WHERE COALESCE($column,'') <> ''",
          )
          .get();
      for (final r in rows) {
        final old = r.read<String>('f');
        // د ویندوز او لینکس دواړه بېلوونکي — `…/photos/<ډول>/<نوم>`.
        final parts = old.split(RegExp(r'[/\\]'));
        final at = parts.lastIndexOf('photos');
        if (at < 0 || at == parts.length - 1) continue;
        final here = p.joinAll([root, ...parts.skip(at + 1)]);
        if (here == old || !File(here).existsSync()) continue;
        await db.customUpdate(
          'UPDATE $table SET $column = ? WHERE id = ?',
          variables: [Variable<String>(here), Variable<int>(r.read<int>('id'))],
        );
        changed++;
      }
    }
    return changed;
  }

  /// **مخکې له دې چې نوې نسخه زوړ ډیټابیس بدل کړي، یوه کاپي.** که د بدلون
  /// په منځ کې برېښنا لاړه شي، یا نوې نسخه ونه منل شي، زوړ فایل شته.
  /// `null` = بدلون ته اړتیا نشته.
  static Future<String?> beforeUpgrade(String databasePath) async {
    final peek = DatabaseFile.peek(databasePath);
    if (peek == null ||
        peek.version == 0 ||
        peek.version >= AppDatabase.version) {
      return null;
    }
    final target = p.join(
      p.dirname(databasePath),
      'school-before-upgrade-v${peek.version}.db',
    );
    if (File(target).existsSync()) return target;
    _checkpoint(databasePath);
    await File(databasePath).copy(target);
    return target;
  }

  /// **خراب فایل د سمولو هڅه.** خراب اصل د `…-damaged-…` په نوم پاتې کېږي.
  /// `true` = هر څه بېرته روغ دي.
  ///
  /// ډېر ځله یوازې یو index خراب وي (برېښنا د لیکلو پر مهال تللې) او پخپله
  /// معلومات روغ دي — دلته يې نوی فایل ته لېږدوو. که هر ثبت ونه لوستل
  /// شي، نیم فایل نه منو: بیک‌اپ غوره دی.
  static Future<bool> repair(String databasePath, {DateTime? now}) async {
    final source = File(databasePath);
    if (!await source.exists()) return false;
    final fresh = File('$databasePath.repaired');
    if (await fresh.exists()) await fresh.delete();
    try {
      final d = sqlite3.open(databasePath);
      try {
        try {
          d.execute('REINDEX');
        } on SqliteException {
          // د VACUUM پر مهال indexونه بیا هم له سره جوړېږي.
        }
        d.execute("VACUUM INTO '${fresh.path.replaceAll("'", "''")}'");
      } finally {
        d.dispose();
      }
      if (!DatabaseFile.isValidSqlite(fresh.path) ||
          problemOf(fresh.path) != null) {
        if (await fresh.exists()) await fresh.delete();
        return false;
      }
      final base = p.basenameWithoutExtension(databasePath);
      await source.rename(
        p.join(
          p.dirname(databasePath),
          '$base-damaged-${_stamp(now ?? DateTime.now())}.db',
        ),
      );
      for (final ext in const ['-wal', '-shm']) {
        final f = File('$databasePath$ext');
        if (await f.exists()) await f.delete();
      }
      await fresh.rename(databasePath);
      return true;
    } on Object {
      if (await fresh.exists()) await fresh.delete();
      return false;
    }
  }

  static void _checkpoint(String path) {
    try {
      final d = sqlite3.open(path);
      try {
        d.execute('PRAGMA wal_checkpoint(TRUNCATE)');
      } finally {
        d.dispose();
      }
    } on Object {
      // خراب ډیټابیس — هماغسې يې کاپي کوو؛ بېرته راوستل باید ونه درېږي.
    }
  }

  /// `school-backup-20260512-093005.db` ← وخت. د فایل خپل وخت د USB په
  /// کاپي کولو بدلېږي، نو نوم باوري دی.
  static DateTime? _stampOf(String name) {
    final m = RegExp(
      r'(\d{4})(\d\d)(\d\d)-(\d\d)(\d\d)(\d\d)\.db$',
    ).firstMatch(name);
    if (m == null) return null;
    final v = [for (var i = 1; i <= 6; i++) int.parse(m[i]!)];
    return DateTime(v[0], v[1], v[2], v[3], v[4], v[5]);
  }

  static String _stamp(DateTime at) =>
      '${at.year}${_pad(at.month)}${_pad(at.day)}-'
      '${_pad(at.hour)}${_pad(at.minute)}${_pad(at.second)}';

  static String _pad(int v) => v.toString().padLeft(2, '0');
}
