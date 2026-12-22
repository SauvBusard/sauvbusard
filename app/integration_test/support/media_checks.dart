import 'dart:typed_data';

class JpegInfo {
  JpegInfo(this.markers, this.sof, this.width, this.height, this.components, this.trailing);

  final List<int> markers;
  final int sof;
  final int width;
  final int height;
  final int components;
  final int trailing;

  bool get progressive => sof == 0xC2;
  int get longSide => width > height ? width : height;
  int count(int marker) => markers.where((m) => m == marker).length;
}

JpegInfo parseJpeg(Uint8List d) {
  if (d.length < 4 || d[0] != 0xFF || d[1] != 0xD8) throw FormatException('pas un JPEG');
  final markers = <int>[];
  var sof = 0, width = 0, height = 0, components = 0;
  var i = 2;
  while (i + 3 < d.length) {
    if (d[i] != 0xFF) {
      i++;
      continue;
    }
    final m = d[i + 1];
    if (m == 0xFF) {
      i++;
      continue;
    }
    if (m == 0x00 || (m >= 0xD0 && m <= 0xD7) || m == 0x01) {
      i += 2;
      continue;
    }
    markers.add(m);
    if (m == 0xD9) {
      return JpegInfo(markers, sof, width, height, components, d.length - (i + 2));
    }
    final len = (d[i + 2] << 8) | d[i + 3];
    if (m >= 0xC0 && m <= 0xCF && m != 0xC4 && m != 0xC8 && m != 0xCC) {
      sof = m;
      height = (d[i + 5] << 8) | d[i + 6];
      width = (d[i + 7] << 8) | d[i + 8];
      components = d[i + 9];
    }
    if (m == 0xDA) {
      i += 2 + len;
      while (i + 1 < d.length && !(d[i] == 0xFF && d[i + 1] != 0x00 && !(d[i + 1] >= 0xD0 && d[i + 1] <= 0xD7))) {
        i++;
      }
      continue;
    }
    i += 2 + len;
  }
  return JpegInfo(markers, sof, width, height, components, 0);
}

Uint8List jpegEntropyData(Uint8List d) {
  var i = 2;
  while (i + 3 < d.length) {
    if (d[i] == 0xFF && d[i + 1] == 0xDA) {
      final len = (d[i + 2] << 8) | d[i + 3];
      final start = i + 2 + len;
      var end = d.length - 2;
      while (end > start && !(d[end] == 0xFF && d[end + 1] == 0xD9)) {
        end--;
      }
      return Uint8List.sublistView(d, start, end);
    }
    final len = (d[i + 2] << 8) | d[i + 3];
    i += 2 + len;
  }
  return Uint8List(0);
}

class Mp4Box {
  Mp4Box(this.type, this.start, this.size, this.children, this.data);

  final String type;
  final int start;
  final int size;
  final List<Mp4Box> children;
  final Uint8List data;

  Iterable<Mp4Box> findAll(String t) sync* {
    for (final c in children) {
      if (c.type == t) yield c;
      yield* c.findAll(t);
    }
  }

  Mp4Box? find(String t) {
    for (final c in findAll(t)) {
      return c;
    }
    return null;
  }

  bool has(String t) => find(t) != null;
}

const _containers = {'moov', 'trak', 'mdia', 'minf', 'stbl', 'edts', 'udta', 'dinf'};

List<Mp4Box> _parse(Uint8List d, int from, int to) {
  final out = <Mp4Box>[];
  var i = from;
  while (i + 8 <= to) {
    var size = ByteData.sublistView(d, i, i + 4).getUint32(0);
    final type = String.fromCharCodes(d.sublist(i + 4, i + 8));
    if (size == 1) size = ByteData.sublistView(d, i + 8, i + 16).getUint64(0);
    if (size == 0) size = to - i;
    if (size < 8 || i + size > to) break;
    final body = _containers.contains(type) ? _parse(d, i + 8, i + size) : <Mp4Box>[];
    out.add(Mp4Box(type, i, size, body, Uint8List.sublistView(d, i + 8, i + size)));
    i += size;
  }
  return out;
}

class Mp4Info {
  Mp4Info(this.top, this.bytes);

  final List<Mp4Box> top;
  final Uint8List bytes;

  Mp4Box get moov => top.firstWhere((b) => b.type == 'moov');
  List<String> get topTypes => [for (final b in top) b.type];
  List<String> get handlers => [
    for (final h in moov.findAll('hdlr')) String.fromCharCodes(h.data.sublist(8, 12)),
  ];
  bool get moovBeforeMdat {
    final moov = topTypes.indexOf('moov');
    return moov >= 0 && moov < topTypes.indexOf('mdat');
  }

  bool get zeroDates {
    for (final h in [...moov.findAll('mvhd'), ...moov.findAll('tkhd'), ...moov.findAll('mdhd')]) {
      final version = h.data[0];
      final span = version == 1 ? 16 : 8;
      if (h.data.sublist(4, 4 + span).any((b) => b != 0)) return false;
    }
    return true;
  }

  String? get codecBox {
    final stsd = moov.find('stsd');
    if (stsd == null) return null;
    return String.fromCharCodes(stsd.data.sublist(12, 16));
  }

  int get longSide {
    final stsd = moov.find('stsd')!;
    final v = ByteData.sublistView(stsd.data);
    final w = v.getUint16(8 + 8 + 24);
    final h = v.getUint16(8 + 8 + 26);
    return w > h ? w : h;
  }
}

Mp4Info parseMp4(Uint8List bytes) => Mp4Info(_parse(bytes, 0, bytes.length), bytes);
