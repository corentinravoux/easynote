import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

/// Where the Onyx Notes app keeps the pen strokes, hidden but readable with
/// the "All files access" permission.
const onyxNotesDir = '/storage/emulated/0/.ksync';

/// A notebook of the Onyx Notes app. The files are only ever read.
class OnyxNotebook {
  final String id;

  /// Folders and title, as on the tablet: `Bilans/18_12_26.pdf`.
  final String path;
  final List<String> pages;
  const OnyxNotebook(this.id, this.path, this.pages);
}

// The formats below are not documented by Onyx. They follow BOOX Notes Sync
// (https://github.com/Bratet/obsidian-boox-cloud-sync, MIT, Ahmed Mrabet).

/// The notebooks in the rows of the Notes app. Left out: the recycle bin, and
/// notebooks locked with a password.
List<OnyxNotebook> notebooksFrom(List<Map<String, Object?>> rows) {
  final all = {
    for (final r in rows)
      if (r['status'] != 0) r['uniqueId'] as String: r,
  };
  String title(Map<String, Object?> r) {
    final t = '${r['title'] ?? ''}'.replaceAll(RegExp(r'[/\\\x00-\x1f]'), '-').trim();
    return t.isEmpty || t.startsWith('.') ? 'Untitled$t' : t;
  }

  final out = <OnyxNotebook>[];
  final used = <String>{};
  // In a fixed order, so that of two notebooks with the same name the same
  // one always gets the longer name.
  for (final id in all.keys.toList()..sort()) {
    final r = all[id]!;
    if (r['type'] == 0 || (r['encryptionType'] ?? 0) != 0) continue;
    final list = jsonDecode(r['pageNameList'] as String? ?? '{}') as Map?;
    final pages = (list?['pageNameList'] as List? ?? const []).cast<String>();
    if (pages.isEmpty) continue;
    var path = title(r);
    final seen = {id};
    var up = r['parentUniqueId'];
    while (up is String && all[up] != null && seen.add(up)) {
      path = '${title(all[up]!)}/$path';
      up = all[up]!['parentUniqueId'];
    }
    if (!used.add(path.toLowerCase())) path = '$path (${id.substring(0, 4)})';
    out.add(OnyxNotebook(id, '$path.pdf', pages));
  }
  return out;
}

/// The fields of a protobuf message: varints as int, the rest as bytes.
Iterable<(int, Object)> _protobuf(Uint8List b) sync* {
  var i = 0;
  int varint() {
    var value = 0, shift = 0;
    while (true) {
      final c = b[i++];
      value |= (c & 0x7f) << shift;
      if (c < 0x80) return value;
      shift += 7;
    }
  }

  while (i < b.length) {
    final tag = varint();
    if (tag & 7 == 0) {
      yield (tag >> 3, varint());
      continue;
    }
    final n = switch (tag & 7) { 2 => varint(), 5 => 4, 1 => 8, _ => throw const FormatException('protobuf') };
    yield (tag >> 3, Uint8List.sublistView(b, i, i + n));
    i += n;
  }
}

/// One pen stroke, in the units of the page.
class OnyxStroke {
  /// Onyx's number for the kind of pen.
  final int pen, color;
  final double width;

  /// x, y and pressure from 0 to 1, for each point.
  final Float64List points;
  const OnyxStroke(this.pen, this.color, this.width, this.points);
}

/// How a stroke is drawn, stored apart from its points.
class _Style {
  int modified = 0, color = 0xff000000, pen = 0;
  double width = 1;
  bool hidden = false;
  List<double>? matrix;
}

/// The strokes of [page], without the erased ones.
List<OnyxStroke> readPage(Directory root, String id, String page) {
  final styles = <String, _Style>{};
  final out = <OnyxStroke>[];
  for (final f in _files(root, id, page)) {
    final b = f.readAsBytesSync();
    if (f.path.endsWith('.zip')) {
      for (final part in ZipDecoder().decodeBytes(b)) {
        if (part.isFile) _readStyles(part.content, styles);
      }
    } else if (f.path.endsWith('#points')) {
      _readStrokes(b, styles, out);
    }
  }
  return out;
}

String _text(Uint8List b) => utf8.decode(b, allowMalformed: true).replaceAll('\x00', '').trim();

void _readStyles(Uint8List b, Map<String, _Style> styles) {
  for (final (field, shape) in _protobuf(b)) {
    if (field != 1 || shape is! Uint8List) continue;
    var id = '';
    final s = _Style();
    for (final (field, v) in _protobuf(shape)) {
      switch ((field, v)) {
        case (1, final Uint8List v):
          id = _text(v);
        case (3, final int v):
          s.modified = v;
        case (4, final int v):
          s.color = v & 0xffffffff;
        case (5, final Uint8List v) when v.length == 4:
          s.width = ByteData.sublistView(v).getFloat32(0, Endian.little);
        case (8, final Uint8List v) when v.isNotEmpty:
          final m = (jsonDecode(_text(v)) as Map?)?['values'];
          if (m is List && m.length == 9) s.matrix = [for (final n in m) (n as num).toDouble()];
        case (12, final int v):
          s.pen = v;
        case (15, final int v):
          s.hidden |= v != 0; // erased
        case (25, final Uint8List v) when _text(v).contains('"shapeReferenceBean":{'):
          s.hidden = true;
      }
    }
    // Moving, resizing or erasing a stroke writes its style again.
    final old = styles[id];
    if (old == null || s.modified >= old.modified) styles[id] = s;
  }
}

/// Points, then an index of 44 bytes per stroke, then the place of the index.
void _readStrokes(Uint8List b, Map<String, _Style> styles, List<OnyxStroke> out) {
  final v = ByteData.sublistView(b);
  final index = v.getUint32(b.length - 4);
  if (index > b.length - 4 || (b.length - 4 - index) % 44 != 0) throw const FormatException('damaged stroke file');
  for (var i = index; i + 44 <= b.length - 4; i += 44) {
    final s = styles[_text(Uint8List.sublistView(b, i, i + 36))] ?? _Style();
    if (s.hidden) continue;
    var from = v.getUint32(i + 36), size = v.getUint32(i + 40);
    if (size % 16 == 4) {
      from += 4;
      size -= 4;
    }
    final m = s.matrix ?? const [1.0, 0.0, 0.0, 0.0, 1.0, 0.0];
    final pts = Float64List(size ~/ 16 * 3);
    for (var k = 0, at = from; k < pts.length; k += 3, at += 16) {
      final x = v.getFloat32(at), y = v.getFloat32(at + 4);
      if (!x.isFinite || !y.isFinite) throw const FormatException('stroke point');
      pts[k] = m[0] * x + m[1] * y + m[2];
      pts[k + 1] = m[3] * x + m[4] * y + m[5];
      pts[k + 2] = (v.getUint16(at + 10) / 4095).clamp(0, 1);
    }
    if (pts.isEmpty) continue;
    out.add(OnyxStroke(s.pen, s.color, s.width * math.sqrt((m[0] * m[4] - m[1] * m[3]).abs()), pts));
  }
}

/// The files of the strokes of [page].
Iterable<File> _files(Directory root, String id, String page) sync* {
  final shapes = Directory('${root.path}/document/$id/shape'), points = Directory('${root.path}/point/$id/$page');
  for (final d in [shapes, points]) {
    if (!d.existsSync()) continue;
    yield* d.listSync().whereType<File>().where((f) => p.basename(f.path).startsWith(page)).toList()
      ..sort((a, b) => a.path.compareTo(b.path));
  }
}

/// A text that changes whenever something is written in [n], the size of its
/// files, and the time of the last change.
(String, int, DateTime) notebookStamp(Directory root, OnyxNotebook n) {
  var size = 0, count = 0;
  var last = DateTime.fromMillisecondsSinceEpoch(0);
  for (final page in n.pages) {
    for (final f in _files(root, n.id, page)) {
      final s = f.statSync();
      size += s.size;
      count++;
      if (s.modified.isAfter(last)) last = s.modified;
    }
  }
  return ('$count-$size-${last.millisecondsSinceEpoch}-${n.pages.join().hashCode}', size, last);
}
