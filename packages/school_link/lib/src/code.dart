import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// **د نښلولو کوډ** — ۱۶ شمېرې، لکه د بانک کارت: `4821 9035 1172 6608`.
///
/// ولې یوازې شمېرې؟ هر تلیفون يې د شمېرو کیبورډ لري، هر څوک يې په
/// تلیفون ویلی شي، او په څلورو ژبو کې یو شان دي. وروستۍ شمېره د کتنې ده
/// (Luhn)، نو ناسمه لیکل شوې شمېره سمدلاسه، بې له انټرنټه، معلومېږي.
abstract final class InviteCode {
  static const int length = 16;

  static String create([Random? random]) {
    final r = random ?? Random.secure();
    final d = [for (var i = 0; i < length - 1; i++) r.nextInt(10)];
    return '${d.join()}${_check(d)}';
  }

  /// هر ډول لیکل شوی کوډ — تش ځایونه، کرښې، ختیځې شمېرې — پاک ۱۶ شمېرې
  /// کوي؛ که کوډ نه وي یا یوه شمېره ناسمه وي، `null`.
  static String? clean(String text) {
    final d = digits(text);
    if (d.length != length) return null;
    final n = [for (final c in d.codeUnits) c - 48];
    return _check(n.sublist(0, length - 1)) == n.last ? d : null;
  }

  /// یوازې شمېرې، په لاتیني — د لیکلو پر مهال د خانې لپاره.
  static String digits(String text) {
    final b = StringBuffer();
    for (final c in text.runes) {
      if (c >= 0x30 && c <= 0x39) b.writeCharCode(c);
      if (c >= 0x660 && c <= 0x669) b.writeCharCode(c - 0x660 + 48);
      if (c >= 0x6F0 && c <= 0x6F9) b.writeCharCode(c - 0x6F0 + 48);
    }
    return b.toString();
  }

  static String pretty(String code) => [
    for (var i = 0; i < code.length; i += 4)
      code.substring(i, min(i + 4, code.length)),
  ].join(' ');

  static int _check(List<int> d) {
    var sum = 0;
    for (var i = 0; i < d.length; i++) {
      var x = d[d.length - 1 - i];
      if (i.isEven) {
        x *= 2;
        if (x > 9) x -= 9;
      }
      sum += x;
    }
    return (10 - sum % 10) % 10;
  }
}

/// له کوډه دوه شیان راوځي: **پته** (چې پوست‌بکس يې پېژني) او **کلي** (چې
/// پوست‌بکس يې نه پېژني). پوست‌بکس یوازې پته ویني، نو د بلنې دننه نه شي
/// لوستلی.
class InviteKeys {
  final String id;
  final Uint8List key;
  const InviteKeys(this.id, this.key);

  static const int _rounds = 10000;

  static InviteKeys of(String code) {
    // PBKDF2-HMAC-SHA256، یو بلاک. هر اټکل لس زره ځله حساب غواړي، نو
    // د ټولو ممکنو کوډونو ازمویل ناشوني دي.
    final mac = Hmac(sha256, utf8.encode(code));
    var u = mac.convert([
      ...utf8.encode('school-link/invite'),
      0,
      0,
      0,
      1,
    ]).bytes;
    final master = Uint8List.fromList(u);
    for (var i = 1; i < _rounds; i++) {
      u = mac.convert(u).bytes;
      for (var j = 0; j < master.length; j++) {
        master[j] ^= u[j];
      }
    }
    final m = Hmac(sha256, master);
    return InviteKeys(
      hex(m.convert(utf8.encode('id')).bytes.sublist(0, 16)),
      Uint8List.fromList(m.convert(utf8.encode('key')).bytes),
    );
  }

  /// ډېر کوډونه یوځای (د ټول ټولګي پاڼې) — په بله پروسه کې، چې پرده
  /// ونه نښلي.
  static Future<List<InviteKeys>> many(List<String> codes) =>
      Isolate.run(() => [for (final c in codes) of(c)]);
}

/// تصادفي نومونه او کليګانې.
abstract final class Secret {
  static final _random = Random.secure();

  static Uint8List bytes(int n) =>
      Uint8List.fromList([for (var i = 0; i < n; i++) _random.nextInt(256)]);

  static String id([int n = 16]) => hex(bytes(n));

  /// هغه څه چې پوست‌بکس يې د توکن پر ځای ساتي.
  static String hash(String token) =>
      sha256.convert(utf8.encode(token)).toString();
}

String hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
