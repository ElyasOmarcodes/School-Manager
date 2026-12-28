import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// PBKDF2-HMAC-SHA256، یو بلاک (۳۲ بایټه).
///
/// `package:crypto` د هر HMAC لپاره کلي بیا تیاروي — د ټول ښوونځي ۸۵۰
/// پاڼې به يې یوه دقیقه نیوله. دلته د کلي حالت یو ځل حسابېږي، نو هماغه
/// ځواب پنځه ځله ژر راځي (`test/link_test.dart` يې له کتابتون سره پرتله
/// کوي).
Uint8List stretch(String secret, String salt, int rounds) {
  var key = Uint8List.fromList(utf8.encode(secret));
  if (key.length > 64) key = Uint8List.fromList(sha256.convert(key).bytes);
  final inner = _pad(key, 0x36), outer = _pad(key, 0x5c);

  // لومړی ګام د عادي HMAC په څېر (مالګه هر اوږدوالی لرلای شي).
  final first = Hmac(
    sha256,
    key,
  ).convert([...utf8.encode(salt), 0, 0, 0, 1]).bytes;
  final u = Uint32List(8), t = Uint32List(8);
  final d = ByteData.sublistView(Uint8List.fromList(first));
  for (var i = 0; i < 8; i++) {
    t[i] = u[i] = d.getUint32(i * 4);
  }

  // هر بل ګام: ۳۲ بایټه پیغام، نو دقیقاً دوه بلاکه حساب.
  final w = Uint32List(64), s = Uint32List(8);
  void block(Uint32List from) {
    w.setRange(0, 8, u);
    w[8] = 0x80000000;
    w.fillRange(9, 15, 0);
    w[15] = (64 + 32) * 8;
    s.setAll(0, from);
    _compress(s, w);
    u.setAll(0, s);
  }

  for (var i = 1; i < rounds; i++) {
    block(inner);
    block(outer);
    for (var j = 0; j < 8; j++) {
      t[j] ^= u[j];
    }
  }
  final out = ByteData(32);
  for (var i = 0; i < 8; i++) {
    out.setUint32(i * 4, t[i]);
  }
  return out.buffer.asUint8List();
}

/// د کلي د بلاک وروسته حالت.
Uint32List _pad(Uint8List key, int x) {
  final b = Uint8List(64)..fillRange(0, 64, x);
  for (var i = 0; i < key.length; i++) {
    b[i] ^= key[i];
  }
  final w = Uint32List(64);
  final d = ByteData.sublistView(b);
  for (var i = 0; i < 16; i++) {
    w[i] = d.getUint32(i * 4);
  }
  final s = Uint32List.fromList(_h0);
  _compress(s, w);
  return s;
}

const _m = 0xffffffff;

void _compress(Uint32List s, Uint32List w) {
  for (var i = 16; i < 64; i++) {
    final x = w[i - 15], y = w[i - 2];
    final a = ((x >>> 7) | (x << 25)) ^ ((x >>> 18) | (x << 14)) ^ (x >>> 3);
    final b = ((y >>> 17) | (y << 15)) ^ ((y >>> 19) | (y << 13)) ^ (y >>> 10);
    w[i] = w[i - 16] + (a & _m) + w[i - 7] + (b & _m);
  }
  var a = s[0], b = s[1], c = s[2], d = s[3];
  var e = s[4], f = s[5], g = s[6], h = s[7];
  for (var i = 0; i < 64; i++) {
    final x =
        (((e >>> 6) | (e << 26)) ^
            ((e >>> 11) | (e << 21)) ^
            ((e >>> 25) | (e << 7))) &
        _m;
    final t1 = h + x + ((e & f) ^ (~e & _m & g)) + _k[i] + w[i];
    final y =
        (((a >>> 2) | (a << 30)) ^
            ((a >>> 13) | (a << 19)) ^
            ((a >>> 22) | (a << 10))) &
        _m;
    final t2 = y + ((a & b) ^ (a & c) ^ (b & c));
    h = g;
    g = f;
    f = e;
    e = (d + t1) & _m;
    d = c;
    c = b;
    b = a;
    a = (t1 + t2) & _m;
  }
  s[0] += a;
  s[1] += b;
  s[2] += c;
  s[3] += d;
  s[4] += e;
  s[5] += f;
  s[6] += g;
  s[7] += h;
}

const _h0 = [
  0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, //
  0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
];

const _k = [
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, //
  0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
  0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
  0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
  0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
  0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
  0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
  0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
  0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
];
