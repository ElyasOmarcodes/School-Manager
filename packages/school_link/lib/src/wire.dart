import 'dart:convert';
import 'dart:typed_data';

/// د تړون نسخه — په هر ځواب کې راځي.
const int linkVersion = 1;

/// د UDP دروازه چې تلیفون پرې په Wi‑Fi کې د ښوونځي کمپیوټر پخپله مومي.
const int discoveryPort = 8788;
const String discoveryAsk = 'school-link?';

/// د بلنې دننه څه دي (د کوډ په کلي تړل شوي).
class InvitePayload {
  final String school;
  final String schoolName;
  final String box;
  final Uint8List key;

  /// `parent` | `manager`
  final String role;
  final String person;

  /// د انټرنټ پوست‌بکس؛ `null` = ښوونځی لا یوازې په Wi‑Fi کې دی.
  final Uri? relay;

  /// په ښوونځي کې د کمپیوټر پتې — لکه `http://192.168.1.20:8787`.
  final List<Uri> lan;

  const InvitePayload({
    required this.school,
    required this.schoolName,
    required this.box,
    required this.key,
    required this.role,
    required this.person,
    this.relay,
    this.lan = const [],
  });

  Map<String, Object?> toJson() => {
    'school': school,
    'name': schoolName,
    'box': box,
    'key': base64.encode(key),
    'role': role,
    'person': person,
    if (relay != null) 'relay': '$relay',
    'lan': [for (final u in lan) '$u'],
  };

  static InvitePayload? parse(Map<String, dynamic>? j) {
    if (j == null) return null;
    try {
      return InvitePayload(
        school: j['school'] as String,
        schoolName: j['name'] as String? ?? '',
        box: j['box'] as String,
        key: base64.decode(j['key'] as String),
        role: j['role'] as String? ?? 'parent',
        person: j['person'] as String? ?? '',
        relay: j['relay'] == null ? null : Uri.parse(j['relay'] as String),
        lan: [
          for (final u in j['lan'] as List? ?? const []) Uri.parse(u as String),
        ],
      );
    } on Object {
      return null;
    }
  }
}

/// یوه تازه برخه: `d == null` = له ښوونځي لرې شوه.
class PartUpdate {
  final String part;
  final int v;
  final String? data;
  const PartUpdate(this.part, this.v, this.data);
}

/// د «څه نوي شته؟» ځواب.
class BoxDelta {
  final int v;
  final List<PartUpdate> parts;

  /// د هغو غوښتنو تړلي ځوابونه چې تلیفون يې انتظار کوي — `id → پاکټ`.
  final Map<String, String> replies;

  /// ښوونځی وروستی ځل کله وصل و.
  final DateTime? schoolSeen;

  /// نور هم شته — همدا اوس بیا وپوښته.
  final bool more;

  /// د چټکې خبرتیا (FCM) تنظیمات، که پوست‌بکس يې لري.
  final Map<String, dynamic>? push;

  const BoxDelta({
    required this.v,
    this.parts = const [],
    this.replies = const {},
    this.schoolSeen,
    this.more = false,
    this.push,
  });

  factory BoxDelta.parse(Map<String, dynamic> j) => BoxDelta(
    v: (j['v'] as num).toInt(),
    parts: [
      for (final p in j['items'] as List? ?? const [])
        PartUpdate(
          p['p'] as String,
          (p['v'] as num).toInt(),
          p['d'] as String?,
        ),
    ],
    replies: {
      for (final r in j['replies'] as List? ?? const [])
        r['id'] as String: r['d'] as String,
    },
    schoolSeen: j['seen'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch((j['seen'] as num).toInt()),
    more: j['more'] == true,
    push: j['push'] as Map<String, dynamic>?,
  );
}

/// له تلیفونه ښوونځي ته یوه غوښتنه (تړلې).
class SealedCommand {
  final String id;
  final String data;
  const SealedCommand(this.id, this.data);
  Map<String, Object?> toJson() => {'id': id, 'd': data};
}
