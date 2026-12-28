import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:school_link/school_link.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;

import '../link/commands.dart';
import '../link/link_store.dart';
import 'link_api.dart';

/// د سرور ژوندی حساب — څومره غوښتنې راغلې او له کومو پتو څخه.
///
/// **دا ولې پکار دی؟** ځکه چې «سرور روان دی» یوازې دا معنا لري چې
/// پروګرام یوه دروازه پرانیسته. که د ویندوز فایروال مخې ته ولاړ وي،
/// دروازه پرانیستې ده خو څوک ورڅخه نه شي راتلای — او پروګرام يې
/// نه پوهېږي. یوازې د **راغلو غوښتنو شمېر** دا توپیر ښیي:
/// صفر = هېڅ چا لاس نه دی رسولی.
class ServerStats {
  int requests = 0;
  DateTime? lastRequestAt;
  final Set<String> clientIps = {};

  void record(String? ip) {
    requests++;
    lastRequestAt = DateTime.now();
    if (ip != null) clientIps.add(ip);
  }

  void reset() {
    requests = 0;
    lastRequestAt = null;
    clientIps.clear();
  }

  /// سرور روان دی خو هېڅوک نه دی راغلی — تر ټولو ډېر ځله فایروال.
  bool get silent => requests == 0;
}

/// د محلي شبکې یوه پته چې تلیفون ورسره وصل کېدی شي.
class LanEndpoint {
  final String interfaceName;
  final String address;
  final int port;

  const LanEndpoint({
    required this.interfaceName,
    required this.address,
    required this.port,
  });

  String get url => 'http://$address:$port';
}

/// **د ښوونځي کمپیوټر د Wi‑Fi پوست‌بکس دی.**
///
/// هماغه لارې او هماغه تړلي پاکټونه لکه د انټرنټ پوست‌بکس، یوازې نېږدې:
/// انټرنټ نه غواړي، سمدلاسه دی، او که انټرنټ څو ورځې بند وي هم کار کوي.
/// تلیفون لومړی دلته ګوري او که يې ونه موند، انټرنټ ته ځي.
class LocalServer {
  final LinkStore store;
  final CommandDesk desk;

  /// مخکې له ځوابه: هغه څه چې همدا اوس بدل شول، پاکټ يې کړه.
  final Future<void> Function() refresh;
  final DateTime Function() now;
  final ServerStats stats = ServerStats();

  /// د اپ فایل (APK) — که د پروګرام یا ډیټابیس تر څنګ وي، والدین يې له
  /// همدې کمپیوټره، بې انټرنټه، اخلي.
  final File? Function() appFile;

  LocalServer({
    required this.store,
    required this.desk,
    required this.refresh,
    required this.now,
    File? Function()? appFile,
  }) : appFile = appFile ?? (() => null);

  /// **ولې ۸۷۸۷؟** د عامو پورټونو (۸۰، ۸۰۸۰، ۳۰۰۰) څخه لرې دی،
  /// نو د ښوونځي په کمپیوټر کې د بل پروګرام سره نه ټکر کېږي.
  static const int defaultPort = 8787;

  HttpServer? _http;
  RawDatagramSocket? _udp;

  bool get isRunning => _http != null;
  int? get port => _http?.port;

  /// **د ویندوز فایروال قاعده.**
  ///
  /// `profile=any` ولې؟ ځکه چې ویندوز ځینې Wi-Fi شبکې «Public» ګڼي. که
  /// قاعده یوازې د «Private» لپاره وي، په هغو شبکو کې به بې‌کاره وه — او
  /// مدیر به يې لامل نه موند. دویمه کرښه: د کمپیوټر پخپله موندل (UDP).
  String firewallCommand({int? port}) {
    final p = port ?? this.port ?? defaultPort;
    return 'netsh advfirewall firewall add rule '
        'name="School Manager ($p)" dir=in action=allow '
        'protocol=TCP localport=$p profile=any'
        ' & netsh advfirewall firewall add rule '
        'name="School Manager ($discoveryPort)" dir=in action=allow '
        'protocol=UDP localport=$discoveryPort profile=any';
  }

  Future<int> start({int port = defaultPort, bool discovery = true}) async {
    if (_http != null) return _http!.port;
    stats.reset();
    final server = await shelf_io.serve(
      buildLinkApi(this),
      InternetAddress.anyIPv4,
      port,
      shared: true,
    );
    server.autoCompress = true;
    _http = server;
    if (discovery) await _listen();
    return server.port;
  }

  /// تلیفون په Wi‑Fi کې غږ کوي «ښوونځی چېرته دی؟» — ځواب ورکوو. که د
  /// روټر د کمپیوټر پته بدله کړي، تلیفون يې پخپله بیا مومي.
  Future<void> _listen() async {
    try {
      final s = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        discoveryPort,
        reuseAddress: true,
      );
      final id = (await store.identity()).id;
      s.broadcastEnabled = true;
      s.listen((e) {
        if (e != RawSocketEvent.read) return;
        final d = s.receive();
        if (d == null || port == null) return;
        if (!utf8
            .decode(d.data, allowMalformed: true)
            .startsWith(discoveryAsk)) {
          return;
        }
        s.send(
          utf8.encode(
            jsonEncode({'link': linkVersion, 'school': id, 'port': port}),
          ),
          d.address,
          d.port,
        );
      }, onError: (Object _) {});
      _udp = s;
    } on Object {
      // بل پروګرام دا دروازه نیولې — تلیفون بیا هم ثبته پته او انټرنټ لري.
    }
  }

  /// دروازه لا ځواب ورکوي؟ (د خوب یا د شبکې له بدلېدو وروسته.)
  Future<bool> isAlive() async {
    final port = this.port;
    if (port == null) return false;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
    try {
      final request = await client.get('127.0.0.1', port, '/v1/ping');
      final response = await request.close().timeout(
        const Duration(seconds: 3),
      );
      return response.statusCode == HttpStatus.ok;
    } on Object {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> stop() async {
    final s = _http;
    _http = null;
    _udp?.close();
    _udp = null;
    await s?.close(force: true);
  }

  /// هغه پتې چې مدیر يې تلیفون ته ورکوي.
  ///
  /// د loopback او د Docker/VirtualBox جوړې شوې پتې پرېږدو — هغه
  /// د ښوونځي په Wi-Fi کې کار نه کوي او یوازې مدیر ګمراه کوي.
  static Future<List<LanEndpoint>> lanEndpoints({
    int port = defaultPort,
  }) async {
    final out = <LanEndpoint>[];
    try {
      // **وخت‌محدودیت ولې؟** په ځینو ویندوز کمپیوټرونو کې چې د
      // VPN یا مړ شبکې اډاپټر ولري، دا بلنه اوږده ځنډېږي. د
      // تنظیماتو پاڼه باید ودرېږي نه.
      final interfaces = await NetworkInterface.list(
        includeLoopback: false,
        type: InternetAddressType.IPv4,
      ).timeout(const Duration(seconds: 3), onTimeout: () => const []);
      for (final i in interfaces) {
        for (final a in i.addresses) {
          if (a.address.startsWith('169.254.')) continue; // link-local
          out.add(
            LanEndpoint(interfaceName: i.name, address: a.address, port: port),
          );
        }
      }
    } on SocketException {
      // په ځینو ویندوز چاپېریالونو کې د شبکې لیست بند وي — دا د
      // پروګرام د درېدو لامل نه دی.
    }
    return out;
  }
}
