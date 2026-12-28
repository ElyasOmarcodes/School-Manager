import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:school_link/school_link.dart';
import 'package:school_link/src/stretch.dart';
import 'package:test/test.dart';

void main() {
  test('stretch هماغه PBKDF2 دی چې معیار يې غواړي', () {
    // د `package:crypto` سره پرتله، او د RFC 7914 یو ثبت شوی ځواب.
    List<int> slow(String secret, String salt, int rounds) {
      final mac = Hmac(sha256, utf8.encode(secret));
      var u = mac.convert([...utf8.encode(salt), 0, 0, 0, 1]).bytes;
      final t = [...u];
      for (var i = 1; i < rounds; i++) {
        u = mac.convert(u).bytes;
        for (var j = 0; j < 32; j++) {
          t[j] ^= u[j];
        }
      }
      return t;
    }

    expect(
      hex(stretch('passwd', 'salt', 1)),
      '55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc',
    );
    final r = Random(3);
    for (final n in [1, 2, 3, 50, 777]) {
      final secret = [for (var i = 0; i < 40 * n % 150; i++) r.nextInt(9)];
      expect(
        stretch(secret.join(), 'مالګه$n', n),
        slow(secret.join(), 'مالګه$n', n),
      );
    }
  });

  group('کوډ', () {
    test('هر کوډ ۱۶ شمېرې دی او خپله کتنه تېروي', () {
      for (var i = 0; i < 500; i++) {
        final c = InviteCode.create();
        expect(c, hasLength(16));
        expect(InviteCode.clean(c), c);
        expect(InviteCode.clean(InviteCode.pretty(c)), c);
      }
    });

    test('یوه ناسمه شمېره، یا دوه بدلې شوې، سمدلاسه معلومېږي', () {
      final r = Random(7);
      var swapsCaught = 0, swaps = 0;
      for (var i = 0; i < 300; i++) {
        final c = InviteCode.create(r);
        final at = r.nextInt(16);
        final wrong = (int.parse(c[at]) + 1 + r.nextInt(9)) % 10;
        expect(InviteCode.clean(c.replaceRange(at, at + 1, '$wrong')), isNull);
        final k = r.nextInt(15);
        if (c[k] != c[k + 1]) {
          swaps++;
          final s = c.replaceRange(k, k + 2, '${c[k + 1]}${c[k]}');
          if (InviteCode.clean(s) == null) swapsCaught++;
        }
      }
      expect(swapsCaught / swaps, greaterThan(0.95));
    });

    test('ختیځې شمېرې، کرښې او تش ځایونه منل کېږي', () {
      final c = InviteCode.create();
      final ps = c.split('').map((x) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(x)]).join();
      final ar = c.split('').map((x) => '٠١٢٣٤٥٦٧٨٩'[int.parse(x)]).join();
      expect(InviteCode.clean(ps), c);
      expect(InviteCode.clean(ar), c);
      expect(
        InviteCode.clean(' ${InviteCode.pretty(c).replaceAll(' ', '-')} '),
        c,
      );
      expect(InviteCode.clean(c.substring(1)), isNull);
      expect(InviteCode.clean(''), isNull);
    });

    test('پته او کلي تل یو شان دي، او یو له بله نه معلومېږي', () async {
      // ثابت ځواب: که دا بدل شي، ټولې چاپ شوې پاڼې بې‌کاره کېږي.
      final k = InviteKeys.of('4821903511726607');
      expect(k.id, InviteKeys.of('4821903511726607').id);
      expect(k.id, hasLength(32));
      expect(k.key, hasLength(32));
      expect(hex(k.key).contains(k.id), isFalse);
      final many = await InviteKeys.many([
        '4821903511726607',
        '0000000000000000',
      ]);
      expect(many.first.id, k.id);
      expect(many.last.id, isNot(k.id));
    });
  });

  group('قفل', () {
    final key = Secret.bytes(32);
    final data = {
      'name': 'احمد شاه',
      'marks': [1, 2, 3],
    };

    test('بېرته هماغه راوځي؛ پاکټ هېڅ لوستل کېدونکی متن نه لري', () {
      final s = Seal.close(data, key, label: 'a');
      expect(Seal.open(s, key, label: 'a'), data);
      expect(
        utf8.decode(base64.decode(s), allowMalformed: true),
        isNot(contains('احمد')),
      );
      expect(Seal.close(data, key, label: 'a'), isNot(s), reason: 'هر ځل نوی');
    });

    test('بل کلي، بل نوم، لاس‌وهلی یا نیم پاکټ — نه پرانیستل کېږي', () {
      final s = Seal.close(data, key, label: Seal.part('b', 'head', 5));
      expect(
        Seal.open(s, Secret.bytes(32), label: Seal.part('b', 'head', 5)),
        isNull,
      );
      expect(Seal.open(s, key, label: Seal.part('b', 'head', 6)), isNull);
      final raw = base64.decode(s);
      raw[20] ^= 1;
      expect(
        Seal.open(base64.encode(raw), key, label: Seal.part('b', 'head', 5)),
        isNull,
      );
      expect(Seal.open(s.substring(0, 12), key, label: 'x'), isNull);
      expect(Seal.open('', key, label: 'x'), isNull);
    });
  });

  group('لینک', () {
    final code = InviteCode.create();
    test('جوړ او بېرته لوستل شوی — انټرنټ، Wi‑Fi او د اپ لینک', () {
      for (final b in [
        'https://post.example.af',
        'https://example.af/school',
        'http://192.168.1.20:8787',
      ]) {
        final l = InviteLink(code, base: Uri.parse(b));
        final p = InviteLink.parse(l.url)!;
        expect(p.code, code);
        expect(InviteLink.trimBase(p.base!), b);
        final a = InviteLink.parse('${l.appUri}')!;
        expect(a.code, code);
        expect('${a.base}', b);
      }
    });

    test('د واټساپ ټول پیغام، یوازې کوډ، او بې‌ځایه متن', () {
      final l = InviteLink(code, base: Uri.parse('https://post.example.af'));
      expect(
        InviteLink.parse(
          'السلام علیکم! دا لینک پرانیزئ:\n${l.url}\nد نور مدرسه',
        )!.url,
        l.url,
      );
      final only = InviteLink.parse(InviteCode.pretty(code))!;
      expect(only.code, code);
      expect(only.base, isNull);
      expect(InviteLink.parse('https://example.com/abc'), isNull);
      expect(InviteLink.parse('ADM-1405-0001'), isNull);
      expect(InviteLink.parse('ftp://x/j#$code')?.base, isNull);
    });
  });

  test('بلنه — له کوډ سره پرانیستل کېږي، نیمګړې بلنه null ده', () {
    final k = InviteKeys.of(InviteCode.create());
    final p = InvitePayload(
      school: Secret.id(),
      schoolName: 'نور مدرسه',
      box: Secret.id(),
      key: Secret.bytes(32),
      role: 'parent',
      person: 'حاجي کریم',
      relay: Uri.parse('https://post.example.af'),
      lan: [Uri.parse('http://192.168.1.20:8787')],
    );
    final s = Seal.close(p.toJson(), k.key, label: Seal.invite(k.id));
    final q = InvitePayload.parse(
      Seal.openMap(s, k.key, label: Seal.invite(k.id)),
    )!;
    expect(q.box, p.box);
    expect(q.key, p.key);
    expect(q.schoolName, 'نور مدرسه');
    expect(q.relay, p.relay);
    expect(q.lan, p.lan);
    expect(InvitePayload.parse({'school': 'x'}), isNull);
    expect(InvitePayload.parse(null), isNull);
  });
}
