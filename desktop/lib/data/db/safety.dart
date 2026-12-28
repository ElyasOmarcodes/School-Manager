import 'dart:io';

import 'package:path/path.dart' as p;

import '../../core/config/app_config.dart';
import '../../core/l10n/tr.dart';
import '../../core/platform/system_bridge.dart';
import '../../core/utils/numerals.dart';
import '../../core/utils/clock.dart';
import '../repositories/health_repository.dart';
import 'database.dart';

/// **د کمپیوټر هغه حالتونه چې ډیټا ته زیان رسولی شي** — مخکې له دې چې
/// زیان ورسېږي.
///
/// هره کتنه د SQLite له خپل لیست څخه راغلې ده چې «ډیټابیس څنګه خرابېږي»:
/// د شبکې یا د کلاوډ پوښۍ، ایستل کېدونکی ډرایو، ډک ډیسک، غلط ساعت. لنډ
/// بیان: `docs/WINDOWS.md`.
class SafetyCheck {
  const SafetyCheck._();

  static const _gb = 1024 * 1024 * 1024;

  static Future<List<HealthIssue>> run({
    required AppDatabase db,
    required String? databasePath,
    required String? backupPath,
    SystemBridge? system,
    DateTime? now,
  }) async {
    final at = now ?? appNow();
    final out = <HealthIssue>[];
    void add(String key, String title, String detail, [String level = 'warn']) {
      out.add(
        HealthIssue(
          key: key,
          title: title,
          detail: detail,
          count: 0,
          severity: level,
          fixable: false,
        ),
      );
    }

    final newest = await latestRecord(db);
    if (newest != null && at.isBefore(newest.subtract(_day))) {
      add(
        'clock',
        tr('د کمپیوټر نېټه غلطه ده'),
        tr(
          'په ډیټابیس کې تر نن وروسته ثبتونه شته. د ویندوز نېټه او ساعت سم کړئ — که نه، حاضري او فیسونه پر غلطه ورځ ثبتېږي. که هر ځل غلطېږي، د کمپیوټر کوچنۍ بټرۍ (CMOS) بدله کړئ.',
        ),
        'error',
      );
    }

    if (databasePath == null) return out;
    final bridge = system ?? SystemBridge();
    final here = await _disk(bridge, databasePath);

    if (syncedBy(databasePath) case final service?) {
      add(
        'synced',
        tr('ډیټابیس د «{0}» په پوښۍ کې دی', [service]),
        tr(
          'دا ډول پوښۍ فایلونه په نیمه لیکنه کې کاپي کوي او ډیټابیس خرابولی شي. ډیټابیس عادي پوښۍ ته یوسئ (لکه Documents)، او یوازې بیک‌اپ دلته کېږدئ.',
        ),
        'error',
      );
    } else if (here?.kind == DriveKind.network ||
        databasePath.startsWith(r'\\')) {
      add(
        'network',
        tr('ډیټابیس پر د شبکې ډرایو دی'),
        tr(
          'د شبکې د پرې کېدو په شېبه کې ډیټابیس خرابېدای شي. ډیټابیس د همدې کمپیوټر پر ډیسک وساتئ، او پر شبکه یوازې بیک‌اپ.',
        ),
        'error',
      );
    } else if (here?.kind == DriveKind.removable) {
      add(
        'removable',
        tr('ډیټابیس پر USB دی'),
        tr(
          'که USB د کار پر مهال وایستل شي، وروستي ثبتونه ورکېږي. ډیټابیس د کمپیوټر پر ډیسک وساتئ، او پر USB یوازې بیک‌اپ.',
        ),
      );
    }

    if (here?.free case final free? when free < _gb) {
      add(
        'space',
        tr('پر ډیسک ځای کم دی'),
        tr(
          'یوازې {0} MB پاتې دي. کله چې ډیسک ډک شي، نه ثبت کېږي او نه بیک‌اپ. بې‌ګټې فایلونه پاک کړئ.',
          [appLocale.num(free ~/ (1024 * 1024))],
        ),
        free < _gb ~/ 4 ? 'error' : 'warn',
      );
    }

    if (backupPath != null && await Directory(backupPath).exists()) {
      final there = await _disk(bridge, backupPath);
      if (here != null && there != null && here.root == there.root) {
        add(
          'same_disk',
          tr('بیک‌اپ پر هماغه ډیسک دی'),
          tr(
            'که دا ډیسک خراب یا کمپیوټر غلا شي، ډیټابیس او بیک‌اپ دواړه ځي. د بیک‌اپ لپاره USB یا بل ډرایو وټاکئ.',
          ),
        );
      }
    }
    return out;
  }

  /// هغه وروستۍ شېبه چې په دې ډیټابیس کې کار شوی.
  static Future<DateTime?> latestRecord(AppDatabase db) async {
    final r = await db
        .customSelect(
          'SELECT MAX(d) AS d FROM (SELECT MAX(at) AS d FROM audit_logs '
          'UNION ALL SELECT MAX(recorded_at) FROM attendances)',
        )
        .getSingle();
    return r.readNullable<DateTime>('d');
  }

  static const _day = Duration(days: 1);

  /// د کومې کلاوډ خدمت پوښۍ ده؟
  static String? syncedBy(String path) {
    const services = {
      'onedrive': 'OneDrive',
      'dropbox': 'Dropbox',
      'google drive': 'Google Drive',
      'googledrive': 'Google Drive',
      'my drive': 'Google Drive',
      'iclouddrive': 'iCloud Drive',
      'megasync': 'MEGA',
      'syncthing': 'Syncthing',
    };
    for (final part in path.toLowerCase().split(RegExp(r'[/\\]'))) {
      for (final MapEntry(:key, :value) in services.entries) {
        // «OneDrive - School name» هم.
        if (part == key || part.startsWith('$key ')) return value;
      }
    }
    return null;
  }

  static Future<Drive?> _disk(SystemBridge system, String path) async {
    if (system.supported) return system.drive(path);
    final dir = FileSystemEntity.isDirectorySync(path) ? path : p.dirname(path);
    final d = await PathCheck.unixDisk(dir);
    return d == null
        ? null
        : Drive(root: d.device, kind: DriveKind.fixed, free: d.free);
  }
}
