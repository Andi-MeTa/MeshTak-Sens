// Mini-Protobuf: gerade so viel, wie für die Meshtastic-Client-Schnittstelle nötig ist.
import 'dart:typed_data';

class PB {
  static List<int> varint(int n) {
    final out = <int>[];
    while (n > 127) {
      out.add((n & 127) | 128);
      n >>= 7;
    }
    out.add(n);
    return out;
  }

  static List<int> key(int f, int wt) => varint(f * 8 + wt);
  static List<int> fVar(int f, int n) => [...key(f, 0), ...varint(n)];
  static List<int> fFix32(int f, int n) => [...key(f, 5), n & 255, (n >> 8) & 255, (n >> 16) & 255, (n >> 24) & 255];
  static List<int> fBytes(int f, List<int> b) => [...key(f, 2), ...varint(b.length), ...b];

  /// Liefert je Feldnummer die Liste der Werte: int (varint/fixed32) oder Uint8List (bytes/fixed64)
  static Map<int, List<Object>> parse(List<int> buf) {
    final out = <int, List<Object>>{};
    var i = 0;
    int rv() {
      var r = 0, s = 0;
      int b;
      do {
        if (i >= buf.length) throw const FormatException('pb');
        b = buf[i++];
        r |= (b & 127) << s;
        s += 7;
      } while (b & 128 != 0);
      return r;
    }

    while (i < buf.length) {
      final k = rv(), f = k >> 3, wt = k & 7;
      Object v;
      if (wt == 0) {
        v = rv();
      } else if (wt == 1) {
        v = Uint8List.fromList(buf.sublist(i, i + 8));
        i += 8;
      } else if (wt == 2) {
        final l = rv();
        if (i + l > buf.length) throw const FormatException('pb len');
        v = Uint8List.fromList(buf.sublist(i, i + l));
        i += l;
      } else if (wt == 5) {
        if (i + 4 > buf.length) throw const FormatException('pb f32');
        v = (buf[i] | (buf[i + 1] << 8) | (buf[i + 2] << 16) | (buf[i + 3] << 24)) & 0xFFFFFFFF;
        i += 4;
      } else {
        throw FormatException('pb wt $wt');
      }
      (out[f] ??= []).add(v);
    }
    return out;
  }
}

extension PbMap on Map<int, List<Object>> {
  int? i(int f) => this[f] == null ? null : this[f]!.first as int;
  Uint8List? b(int f) => this[f] == null ? null : this[f]!.first as Uint8List;
  bool has(int f) => this[f] != null;
}

/// sfixed32 / int32 aus vorzeichenlosem Wert
int s32(int v) => v >= 0x80000000 ? v - 0x100000000 : v;

double f32(int v) {
  final bd = ByteData(4)..setUint32(0, v, Endian.little);
  return bd.getFloat32(0, Endian.little);
}
