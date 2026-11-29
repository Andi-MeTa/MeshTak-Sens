// Übernommen aus MeshTAK (flutter/lib/mesh/meshtastic.dart), ohne Telemetrie.
// Meshtastic-Client-Schnittstelle (Auszug aus meshtastic/mesh.proto):
//   ToRadio{packet=1, want_config_id=3, heartbeat=7}
//   FromRadio{packet=2, my_info=3, node_info=4, config=5, config_complete_id=7, channel=10}
//   MeshPacket{from=1 fixed32, to=2 fixed32, channel=3, decoded=4, encrypted=5, id=6 fixed32, rx_snr=8, hop_limit=9, want_ack=10, priority=11, hop_start=15}
//   Data{portnum=1, payload=2, request_id=6}
//   NodeInfo{num=1, user=2, position=3, snr=4, last_heard=5, hops_away=9};  User{id=1, long_name=2, short_name=3}
//   Position{latitude_i=1, longitude_i=2 (sfixed32 ×1e-7), altitude=3, time=4}
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'pb.dart';

const bleService = '6ba1b218-15a8-461f-9fa8-5dcae273eafd';
const bleToRadio = 'f75c76d2-129e-4dad-a1dd-7866124401e7';
const bleFromRadio = '2c55e69e-4993-11ed-b878-0242ac120002';
const bleFromNum = 'ed9da18c-a800-4f66-a670-aa7547e34453';

const broadcast = 0xFFFFFFFF;
final _rnd = Random();

String hexId(int n) => '!${(n & 0xFFFFFFFF).toRadixString(16).padLeft(8, '0')}';
int? parseHexId(String id) => int.tryParse(id.replaceFirst('!', ''), radix: 16);

List<int> toRadioWantConfig() => PB.fVar(3, _rnd.nextInt(0x7FFFFFFF));
List<int> toRadioHeartbeat() => PB.fBytes(7, []);

List<int> toRadioText(String text, {int to = broadcast, int channel = 0, int? id, bool ack = false}) {
  final data = [...PB.fVar(1, 1), ...PB.fBytes(2, utf8.encode(text))];
  final pkt = [
    ...PB.fFix32(2, to),
    if (channel != 0) ...PB.fVar(3, channel),
    ...PB.fBytes(4, data),
    ...PB.fFix32(6, id ?? _rnd.nextInt(0x7FFFFFFF)),
    if (ack) ...PB.fVar(10, 1),
  ];
  return PB.fBytes(1, pkt);
}

/// Priorität ALERT (MeshPacket.Priority) – sortiert das Paket in der Warteschlange des eigenen Funkgeräts nach vorn
const prioritaetAlarm = 110;

/// Datenpaket an alle auf einem eigenen Port (TZA2: PRIVATE_APP 256). Ohne hop_limit-Feld = 0: niemand leitet weiter.
/// [vorrang] (Notsignal, Rückzug): want_ack = 1, Priorität ALERT und Hop-Limit ausdrücklich [hopLimit] (aus der
/// LoRa-Einstellung des Funkgeräts, sonst 3, höchstens 7) – Firmware vor 2.7.19 setzt es bei Hop-Limit 0 nicht selbst ein.
List<int> toRadioDaten(List<int> payload, {required int port, int to = broadcast, int channel = 0, int? id, bool vorrang = false, int? hopLimit}) {
  final hop = (hopLimit == null || hopLimit < 1) ? 3 : hopLimit.clamp(1, 7);
  final data = [...PB.fVar(1, port), ...PB.fBytes(2, payload)];
  final pkt = [
    ...PB.fFix32(2, to),
    if (channel != 0) ...PB.fVar(3, channel),
    ...PB.fBytes(4, data),
    ...PB.fFix32(6, id ?? _rnd.nextInt(0x7FFFFFFF)),
    if (vorrang) ...PB.fVar(9, hop),
    if (vorrang) ...PB.fVar(10, 1),
    if (vorrang) ...PB.fVar(11, prioritaetAlarm),
  ];
  return PB.fBytes(1, pkt);
}

/// Handy-Standort an das eigene Funkgerät geben (Port POSITION_APP = 3, Ziel = eigenes Gerät).
/// Wie „Standort des Telefons teilen“ in der Meshtastic-App: Das Gerät sendet ihn dann selbst in seinem Takt –
/// diese Nachricht geht nicht über Funk. [time] in Sekunden seit 1970.
List<int> toRadioPosition(int myNode, double lat, double lon, {int? alt, required int time}) {
  final pos = [
    ...PB.fFix32(1, (lat * 1e7).round()),
    ...PB.fFix32(2, (lon * 1e7).round()),
    if (alt != null) ...PB.fVar(3, alt < 0 ? 0 : alt),
    ...PB.fFix32(4, time),
  ];
  final data = [...PB.fVar(1, 3), ...PB.fBytes(2, pos)];
  final pkt = [...PB.fFix32(2, myNode), ...PB.fBytes(4, data), ...PB.fFix32(6, _rnd.nextInt(0x7FFFFFFF))];
  return PB.fBytes(1, pkt);
}

/// Kanal des Funkgeräts. Rolle: 0 aus, 1 primär, 2 zusätzlich. psk = Schlüssel (1 Byte = Standardschlüssel)
typedef MeshChannel = ({int idx, String name, int role, List<int> psk});

/// AdminMessage.set_channel (admin.proto Feld 33) an das eigene Gerät – Port ADMIN_APP (6)
List<int> toRadioSetChannel(int myNode, int idx, String name, List<int> psk, {int role = 2}) {
  final settings = [...PB.fBytes(2, psk), ...PB.fBytes(3, utf8.encode(name))];
  final channel = [...PB.fVar(1, idx), ...PB.fBytes(2, settings), ...PB.fVar(3, role)];
  final admin = PB.fBytes(33, channel);
  final data = [...PB.fVar(1, 6), ...PB.fBytes(2, admin)];
  final pkt = [...PB.fFix32(2, myNode), ...PB.fBytes(4, data), ...PB.fFix32(6, _rnd.nextInt(0x7FFFFFFF))];
  return PB.fBytes(1, pkt);
}

/// AdminMessage an das eigene Gerät (Port ADMIN_APP 6) – [admin] = fertiges Feld der AdminMessage
List<int> toRadioAdmin(int myNode, List<int> admin) {
  final data = [...PB.fVar(1, 6), ...PB.fBytes(2, admin)];
  final pkt = [...PB.fFix32(2, myNode), ...PB.fBytes(4, data), ...PB.fFix32(6, _rnd.nextInt(0x7FFFFFFF))];
  return PB.fBytes(1, pkt);
}

/// set_channel (33) mit fertigen ChannelSettings (roh), Rolle 1 = primär, 2 = zusätzlich, 0 = aus (Platz leeren)
List<int> toRadioSetChannelRoh(int myNode, int idx, List<int> settings, {required int role}) =>
    toRadioAdmin(myNode, PB.fBytes(33, [...PB.fVar(1, idx), ...PB.fBytes(2, settings), ...PB.fVar(3, role)]));

/// set_config (34): ein Teil der Config, z. B. [feld] 2 = position, mit dem vollständigen Inhalt [roh]
List<int> toRadioSetConfig(int myNode, int feld, List<int> roh) => toRadioAdmin(myNode, PB.fBytes(34, PB.fBytes(feld, roh)));

/// zufälliger 256-Bit-Kanalschlüssel
List<int> randomPsk() {
  final r = Random.secure();
  return List.generate(32, (_) => r.nextInt(256));
}

/// Link wie aus der Meshtastic-App „Kanal teilen“ – mit add=true wird der Kanal ergänzt statt ersetzt
String meshtasticChannelUrl(String name, List<int> psk, Uint8List? lora, {bool add = true}) {
  final settings = [...PB.fBytes(2, psk), ...PB.fBytes(3, utf8.encode(name))];
  final set = [...PB.fBytes(1, settings), if (lora != null) ...PB.fBytes(2, lora)];
  final b64 = base64Url.encode(set).replaceAll('=', '');
  return 'https://meshtastic.org/e/${add ? '?add=true' : ''}#$b64';
}

class MeshNode {
  final String id;
  String? long, short;
  double? lat, lon, snr;
  int? alt, hops;
  int? lastHeard, posTime; // ms seit Epoche
  MeshNode(this.id);
  String get label => (long?.isNotEmpty ?? false) ? long! : (short?.isNotEmpty ?? false) ? short! : id;
  bool get hasPos => lat != null && lon != null;
  Map<String, dynamic> toJson() => {'id': id, 'long': long, 'short': short, 'lat': lat, 'lon': lon, 'snr': snr, 'alt': alt, 'hops': hops, 'lastHeard': lastHeard, 'posTime': posTime};
  factory MeshNode.fromJson(Map<String, dynamic> j) => MeshNode(j['id'])
    ..long = j['long']
    ..short = j['short']
    ..lat = (j['lat'] as num?)?.toDouble()
    ..lon = (j['lon'] as num?)?.toDouble()
    ..snr = (j['snr'] as num?)?.toDouble()
    ..alt = j['alt']
    ..hops = j['hops']
    ..lastHeard = j['lastHeard']
    ..posTime = j['posTime'];
}

/// Ergebnis der Auswertung eines FromRadio-Pakets
class RadioEvent {
  int? myNode;
  bool configComplete = false;
  bool nodesChanged = false;
  bool encrypted = false;
  ({int from, int to, int channel, int id, String text})? text;

  /// Datenpaket auf einem eigenen Port (TZA2: 256), Inhalt als Text
  ({int from, int channel, int port, String text})? daten;
  int? port;
  int? from;
  ({int reqId, int err})? ack;
  MeshChannel? channel;
  Uint8List? lora; // Config.lora (für den Meshtastic-Kanal-Link)
  Uint8List? position; // Config.position roh (für Smart Position, alles andere bleibt)
}

/// Wertet ein FromRadio-Paket aus und pflegt dabei die Node-Liste.
RadioEvent parseFromRadio(List<int> bytes, Map<String, MeshNode> nodes) {
  final ev = RadioEvent();
  final fr = PB.parse(bytes);
  MeshNode rec(int num) => nodes.putIfAbsent(hexId(num), () => MeshNode(hexId(num)));
  void user(int num, Map<int, List<Object>> u) {
    final n = rec(num);
    if (u.has(2)) n.long = _clip(utf8.decode(u.b(2)!, allowMalformed: true), 40);
    if (u.has(3)) n.short = _clip(utf8.decode(u.b(3)!, allowMalformed: true), 4);
  }

  void pos(int num, Map<int, List<Object>> p) {
    if (!p.has(1) || !p.has(2)) return;
    final lat = s32(p.i(1)!) / 1e7, lon = s32(p.i(2)!) / 1e7;
    if ((lat == 0 && lon == 0) || lat.abs() > 90 || lon.abs() > 180) return;
    final n = rec(num)
      ..lat = lat
      ..lon = lon;
    final t = p.i(4);
    n.posTime = t != null && t > 0 ? t * 1000 : DateTime.now().millisecondsSinceEpoch;
    final a = p.i(3);
    if (a != null && a < 100000) n.alt = a;
  }

  final mi = fr.b(3);
  if (mi != null) ev.myNode = PB.parse(mi).i(1);
  final ni = fr.b(4);
  if (ni != null) {
    final m = PB.parse(ni);
    final num = m.i(1);
    if (num != null) {
      final n = rec(num);
      if (m.has(2)) user(num, PB.parse(m.b(2)!));
      if (m.has(3)) pos(num, PB.parse(m.b(3)!));
      if (m.has(4)) n.snr = f32(m.i(4)!);
      final lh = m.i(5);
      if (lh != null && lh > 0) n.lastHeard = lh * 1000;
      if (m.has(9)) n.hops = m.i(9);
      ev.nodesChanged = true;
    }
  }
  final ch = fr.b(10);
  if (ch != null) {
    final c = PB.parse(ch);
    var name = '';
    List<int> psk = const [];
    try {
      final st = c.has(2) ? PB.parse(c.b(2)!) : <int, List<Object>>{};
      if (st.has(3)) name = utf8.decode(st.b(3)!, allowMalformed: true);
      if (st.has(2)) psk = st.b(2)!;
    } catch (_) {}
    ev.channel = (idx: c.i(1) ?? 0, name: name, role: c.i(3) ?? 0, psk: psk);
  }
  if (fr.has(7)) ev.configComplete = true;
  final cfg = fr.b(5);
  if (cfg != null) {
    try {
      final c = PB.parse(cfg);
      if (c.has(6)) ev.lora = c.b(6);
      if (c.has(2)) ev.position = c.b(2);
    } catch (_) {}
  }
  final pk = fr.b(2);
  if (pk != null) {
    final mp = PB.parse(pk);
    final from = mp.i(1) ?? 0;
    ev.from = from;
    if (!mp.has(4)) {
      ev.encrypted = true;
      return ev;
    }
    final d = PB.parse(mp.b(4)!);
    final port = d.i(1) ?? 0;
    ev.port = port;
    if (from != 0) {
      final n = rec(from)..lastHeard = DateTime.now().millisecondsSinceEpoch;
      if (mp.has(8)) n.snr = f32(mp.i(8)!);
      if (mp.has(15) && mp.has(9)) n.hops = mp.i(15)! - mp.i(9)!;
      ev.nodesChanged = true;
    }
    final payload = d.b(2);
    if (port == 1 && payload != null) {
      ev.text = (from: from, to: mp.i(2) ?? broadcast, channel: mp.i(3) ?? 0, id: mp.i(6) ?? 0, text: utf8.decode(payload, allowMalformed: true));
    } else if (port >= 256 && port < 512 && payload != null) {
      ev.daten = (from: from, channel: mp.i(3) ?? 0, port: port, text: utf8.decode(payload, allowMalformed: true));
    } else if (port == 3 && payload != null) {
      pos(from, PB.parse(payload));
    } else if (port == 4 && payload != null) {
      user(from, PB.parse(payload));
    } else if (port == 5 && payload != null && d.has(6)) {
      // Routing.error_reason (3): 9 = DUTY_CYCLE_LIMIT (Sendezeit-Limit)
      final r = PB.parse(payload);
      ev.ack = (reqId: d.i(6)!, err: r.i(3) ?? 0);
    }
  }
  return ev;
}

String _clip(String s, int n) => s.length > n ? s.substring(0, n) : s;
