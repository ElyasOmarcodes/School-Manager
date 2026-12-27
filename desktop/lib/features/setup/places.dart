import 'dart:io';

import 'package:path/path.dart' as p;

import '../../core/config/app_config.dart';
import '../../core/platform/system_bridge.dart';
import '../../data/db/safety.dart';

/// **د ډیټابیس او بیک‌اپ وړاندیز شوي ځایونه** — چې نوی کارن هېڅ پوښۍ
/// لټولو ته اړ نه شي.
///
/// * که کمپیوټر دویم ډرایو لري (`D:`)، ډیټابیس هلته: د ویندوز بیا نصبول
///   `C:` پاکوي، `D:` نه. بیک‌اپ پر `C:` — دوه ځایونه، نه یو.
/// * که نه لري، د کارن په خپله پوښۍ کې؛ خو هېڅکله په OneDrive/Dropbox کې
///   نه (`SafetyCheck.syncedBy`).
class SetupPlaces {
  final String folder;
  final String backup;
  final int? free;
  const SetupPlaces({required this.folder, required this.backup, this.free});

  static const _name = 'School Manager';
  static const _room = 5 * 1024 * 1024 * 1024;

  static Future<SetupPlaces?> suggest(
    SystemBridge system, {
    Map<String, String>? environment,
    Future<PathCheck> Function(String dir) check = PathCheck.inspect,
  }) async {
    final env = environment ?? Platform.environment;
    final home = env['USERPROFILE'] ?? env['HOME'];
    if (home == null || home.isEmpty) return null;

    final own = _own(home, system.supported);
    if (system.supported) {
      final here = (await system.drive(home))?.root.toUpperCase();
      for (final letter in 'DEFGH'.split('')) {
        final root = '$letter:\\';
        if (root == here) continue;
        final d = await system.drive(root);
        if (d == null || d.kind != DriveKind.fixed) continue;
        if ((d.free ?? 0) < _room) continue;
        if (!(await check(root)).ok) continue;
        return SetupPlaces(
          folder: '$root$_name',
          backup: '$own Backup',
          free: d.free,
        );
      }
    }
    final found = await check(_nearest(own));
    if (!found.ok) return null;
    return SetupPlaces(
      folder: own,
      backup: backupBeside(own),
      free: found.freeBytes,
    );
  }

  /// [dir] ښايي لا نه وي جوړه شوې: د هغې تر ټولو نژدې موجوده پوښۍ
  /// ازمويي، چې بې‌ګټې تشې پوښۍ پاتې نشي.
  static Future<PathCheck> inspect(String dir) =>
      PathCheck.inspect(_nearest(dir));

  static String _nearest(String dir) {
    var probe = dir;
    while (!Directory(probe).existsSync() && p.dirname(probe) != probe) {
      probe = p.dirname(probe);
    }
    return probe;
  }

  static String _own(String home, bool windows) {
    final path = windows ? p.windows : p.posix;
    final documents = path.join(home, 'Documents');
    final inDocuments =
        SafetyCheck.syncedBy(documents) == null &&
        Directory(documents).existsSync();
    return path.join(inDocuments ? documents : home, _name);
  }

  /// کله چې کارن پخپله پوښۍ وټاکي.
  static String backupBeside(String folder) =>
      (folder.contains('\\') ? p.windows : p.posix).join(folder, 'Backup');
}
