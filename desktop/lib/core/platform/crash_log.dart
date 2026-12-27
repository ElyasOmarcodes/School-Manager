import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// **د تېروتنو یادښت** — کله چې په ښوونځي کې یو څه مات شي، هلته پراختیاګر
/// نشته. دا فایل وايي چې څه پېښ شول، نو ستونزه له لرې موندل کېږي.
///
/// یوازې د تېروتنې متن او ځای لیکل کېږي — د شاګردانو معلومات نه.
class CrashLog {
  CrashLog(this.file);

  final File file;

  /// تر دې لوی شي، زاړه يې لرې کېږي.
  static const maxBytes = 512 * 1024;

  static CrashLog? current;

  static CrashLog install(Directory dir) {
    final log = current = CrashLog(File(p.join(dir.path, 'errors.log')));
    final paint = FlutterError.onError;
    FlutterError.onError = (d) {
      log.write(d.exceptionAsString(), d.stack);
      paint?.call(d);
    };
    PlatformDispatcher.instance.onError = (e, s) {
      log.write('$e', s);
      return false;
    };
    return log;
  }

  /// سمدلاسه پر ډیسک — ښايي بله شېبه پروګرام نه وي.
  void write(String what, [StackTrace? stack]) {
    try {
      if (file.existsSync() && file.lengthSync() > maxBytes) {
        final old = File('${file.path}.old');
        if (old.existsSync()) old.deleteSync();
        file.renameSync(old.path);
      }
      final frames = '${stack ?? ''}'.trim().split('\n').take(12).join('\n  ');
      file.writeAsStringSync(
        '${DateTime.now().toIso8601String()}  $what\n  $frames\n\n',
        mode: FileMode.append,
        flush: true,
      );
    } on FileSystemException {
      // د یادښت نه لیکل باید بله تېروتنه جوړه نه کړي.
    }
  }
}
