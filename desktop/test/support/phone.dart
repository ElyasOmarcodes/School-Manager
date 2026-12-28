import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:school_link/school_link.dart';
import 'package:shelf/shelf.dart' as shelf;

/// د shelf لارې پر ځای د ریښتینې شبکې — د تلیفون هماغه کوډ، بې پورټه.
http.Client clientFor(shelf.Handler api) => MockClient((q) async {
  final r = await api(
    shelf.Request(q.method, q.url, headers: q.headers, body: q.bodyBytes),
  );
  final bytes = <int>[];
  await r.read().forEach(bytes.addAll);
  return http.Response.bytes(bytes, r.statusCode, headers: r.headers);
});

/// د موبایل اپ هماغه انجن (`PhoneLink`)، بې پردې.
Future<PhoneLink> joinPhone(
  String link, {
  http.Client? client,
  String device = 'Samsung A14',
  String? token,
}) async {
  final invite = InviteLink.parse(link)!;
  return PhoneLink.join(
    invite,
    token: token ?? Secret.id(32),
    device: device,
    keys: InviteKeys.of(invite.code),
    client: client,
  );
}
