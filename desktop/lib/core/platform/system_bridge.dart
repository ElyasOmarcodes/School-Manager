import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// د ساعت تر څنګ د نښې د منو یوه کرښه. تش [id] = بېلوونکې کرښه.
class TrayItem {
  final String id;
  final String label;
  final bool enabled;
  final bool bold;
  const TrayItem(this.id, this.label, {this.enabled = true, this.bold = false});
  const TrayItem.line() : this('', '');

  Map<String, Object?> _map() => {
    'id': id,
    'label': label,
    'enabled': enabled,
    'bold': bold,
  };
}

enum DriveKind { removable, fixed, network, unknown }

class Drive {
  final String root;
  final DriveKind kind;
  final int? free;
  const Drive({required this.root, required this.kind, this.free});
}

/// **له ویندوز سره خبرې** — د ساعت تر څنګ نښه، خبرتیا، له ویندوز سره
/// پیلېدل، د کمپیوټر بندېدل او له خوبه پاڅېدل.
///
/// اصلي کار په `windows/runner/system_bridge.cpp` کې دی. په لینکس کې دا
/// برخه نشته: هر میتود آرام «نه» وايي، او پروګرام پرته له دې هم سم دی.
class SystemBridge {
  SystemBridge({bool? supported})
    : supported = supported ?? (!kIsWeb && Platform.isWindows);

  static const channel = MethodChannel('school_manager/system');

  final bool supported;

  /// `open` — کارن نښه یا خبرتیا وکېکاږله، یا يې پروګرام بیا پیل کړ؛
  /// `ending` — ویندوز بندېږي؛ `resumed` — کمپیوټر له خوبه پاڅېد؛
  /// پاتې نومونه د منو د کرښو [TrayItem.id] دي.
  void listen(void Function(String event) onEvent) {
    if (!supported) return;
    channel.setMethodCallHandler((call) async => onEvent(call.method));
  }

  void dispose() {
    if (supported) channel.setMethodCallHandler(null);
  }

  Future<bool> tray({
    required String tooltip,
    required List<TrayItem> menu,
    required bool rtl,
  }) => _ask('tray', {
    'tooltip': tooltip,
    'menu': [for (final m in menu) m._map()],
    'rtl': rtl,
  });

  Future<void> hideTray() => _ask('hideTray');

  /// د ویندوز خبرتیا. عنوان تر ۶۳، متن تر ۲۵۵ تورو.
  Future<bool> notify(String title, String body) =>
      _ask('notify', {'title': title, 'body': body});

  Future<bool> setAutostart(bool on) => _ask('setAutostart', {'on': on});
  Future<bool> autostart() => _ask('autostart');

  /// د ډیټابیس د فایل د بدلولو پر مهال: ویندوز دې دا لامل وښيي او پروګرام
  /// دې په نیمه لاره کې نه بندوي. `null` = کار خلاص شو.
  Future<void> busy(String? reason) => _ask('busy', {'reason': reason ?? ''});

  /// ډیټابیس وتړل شو: که څوک پروګرام همدا اوس بیا پیل کړي، نوې کاپي دې
  /// پیل شي، نه دا چې دې (روانې) ته راوګرځي.
  Future<void> release() => _ask('release');

  /// د یوې پتې ډرایو: ډول او تش ځای. `null` = ویندوز نه دی، یا نه پوهېږو.
  Future<Drive?> drive(String path) async {
    if (!supported) return null;
    try {
      final m = await channel.invokeMapMethod<String, Object?>('drive', {
        'path': path,
      });
      if (m == null) return null;
      return Drive(
        root: '${m['root'] ?? ''}',
        kind: switch (m['type']) {
          2 => DriveKind.removable,
          3 => DriveKind.fixed,
          4 => DriveKind.network,
          _ => DriveKind.unknown,
        },
        free: m['free'] as int?,
      );
    } on Object {
      return null;
    }
  }

  Future<bool> _ask(String method, [Map<String, Object?>? args]) async {
    if (!supported) return false;
    try {
      return await channel.invokeMethod<Object?>(method, args) == true;
    } on Object catch (e) {
      // د نښې نه ښکاره کېدل د پروګرام د درېدو لامل نه دی.
      debugPrint('system/$method: $e');
      return false;
    }
  }
}
