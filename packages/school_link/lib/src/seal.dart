import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

import 'code.dart';

/// **د تړلي پاکټ قفل** — AES-256-GCM.
///
/// هر څه چې له ښوونځي وځي، لومړی دلته تړل کېږي. پوست‌بکس (د انټرنټ
/// سرور) یوازې تړلی پاکټ ویني؛ د ماشوم نوم، نمره یا حاضري نه شي لوستلی.
///
/// `label` د پاکټ پر سر لیکل شوی نوم دی (`بکس|برخه|نسخه`). که څوک یو پاکټ
/// د بل پر ځای کېږدي، نوم سره نه لګي او پاکټ نه پرانیستل کېږي.
abstract final class Seal {
  static final _aes = DartAesGcm(secretKeyLength: 32);
  static const _nonce = 12, _mac = 16;

  static String close(Object? json, Uint8List key, {required String label}) {
    final nonce = Secret.bytes(_nonce);
    final box = _aes.encryptSync(
      gzip.encode(utf8.encode(jsonEncode(json))),
      secretKeyData: SecretKeyData(key),
      nonce: nonce,
      aad: utf8.encode(label),
    );
    return base64.encode([...nonce, ...box.cipherText, ...box.mac.bytes]);
  }

  /// که کلي ناسم وي، پاکټ لاس‌وهلی وي یا نیمګړی رسېدلی وي — `null`.
  static Object? open(String sealed, Uint8List key, {required String label}) {
    try {
      final b = base64.decode(sealed);
      if (b.length < _nonce + _mac) return null;
      final plain = _aes.decryptSync(
        SecretBox(
          Uint8List.sublistView(b, _nonce, b.length - _mac),
          nonce: Uint8List.sublistView(b, 0, _nonce),
          mac: Mac(Uint8List.sublistView(b, b.length - _mac)),
        ),
        secretKeyData: SecretKeyData(key),
        aad: utf8.encode(label),
      );
      return jsonDecode(utf8.decode(gzip.decode(plain)));
    } on Object {
      return null;
    }
  }

  static Map<String, dynamic>? openMap(
    String sealed,
    Uint8List key, {
    required String label,
  }) {
    final v = open(sealed, key, label: label);
    return v is Map<String, dynamic> ? v : null;
  }

  // ── د پاکټونو نومونه: دواړه خواوې باید یو شان ولیکي ─────────
  static String part(String box, String part, int v) => 'part|$box|$part|$v';
  static String invite(String id) => 'invite|$id';
  static String device(String id) => 'device|$id';
  static String command(String box, String id) => 'command|$box|$id';
  static String reply(String box, String id) => 'reply|$box|$id';
}
