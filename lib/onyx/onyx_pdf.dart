import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'onyx_notes.dart';

/// Onyx's numbers for the pens that are not simple lines.
const _rectangle = 1, _brush = 5, _marker = 15, _fountain = 21, _outline = 40;

/// The notebook as a PDF of lines rather than images: sharp at any size, and
/// light. Without a date inside, so that the same strokes always give the
/// same file. Null when nothing is written in it.
Uint8List? notebookPdf(Directory root, OnyxNotebook n) {
  final out = _Pdf();
  var written = false;
  for (final page in n.pages) {
    final strokes = readPage(root, n.id, page);
    written |= strokes.isNotEmpty;
    out.page(strokes);
  }
  return written ? out.close() : null;
}

class _Pdf {
  /// The screen of the tablet, in its own pixels.
  static const width = 1404.0, height = 1872.0;

  final _out = BytesBuilder(copy: false);
  final _at = <int, int>{};
  final _pages = <int>[];
  var _next = 4;

  _Pdf() {
    _write('%PDF-1.4\n');
    // Multiplied with what is below: the highlighter does not hide the ink.
    _object(3, '<</Type/ExtGState/BM/Multiply/CA 0.5/ca 0.5>>');
  }

  void _write(String s) => _out.add(latin1.encode(s));

  void _object(int id, String dict, [List<int>? stream]) {
    _at[id] = _out.length;
    _write('$id 0 obj\n$dict');
    if (stream != null) {
      _write('stream\n');
      _out.add(stream);
      _write('\nendstream');
    }
    _write('\nendobj\n');
  }

  void page(List<OnyxStroke> strokes) {
    // Larger when the page was extended, not for ink that touches the edge.
    var right = width, bottom = height;
    for (final s in strokes) {
      for (var i = 0; i < s.points.length; i += 3) {
        right = math.max(right, s.points[i]);
        bottom = math.max(bottom, s.points[i + 1]);
      }
    }
    if (right < 1.05 * width) right = width;
    if (bottom < 1.05 * height) bottom = height;
    final c = StringBuffer('1 0 0 -1 0 ${_n(bottom)} cm 1 J 1 j\n');
    for (final s in strokes) {
      _stroke(c, s);
    }
    final id = _next, content = zlib.encode(latin1.encode('$c'));
    _next += 2;
    _object(id + 1, '<</Length ${content.length}/Filter/FlateDecode>>', content);
    _object(id, '<</Type/Page/Parent 2 0 R/MediaBox[0 0 ${_n(right)} ${_n(bottom)}]'
        '/Resources<</ExtGState<</M 3 0 R>>>>/Contents ${id + 1} 0 R>>');
    _pages.add(id);
  }

  Uint8List close() {
    _object(1, '<</Type/Catalog/Pages 2 0 R>>');
    _object(2, '<</Type/Pages/Count ${_pages.length}/Kids[${_pages.map((i) => '$i 0 R').join(' ')}]>>');
    final xref = _out.length;
    _write('xref\n0 $_next\n0000000000 65535 f \n');
    for (var i = 1; i < _next; i++) {
      _write('${'${_at[i]}'.padLeft(10, '0')} 00000 n \n');
    }
    _write('trailer\n<</Size $_next/Root 1 0 R>>\nstartxref\n$xref\n%%EOF\n');
    return _out.takeBytes();
  }
}

String _n(double v) {
  final s = v.toStringAsFixed(1);
  return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
}

void _stroke(StringBuffer c, OnyxStroke s) {
  final rgb = [16, 8, 0].map((b) => ((s.color >> b & 255) / 255).toStringAsFixed(2)).join(' ');
  c.write('q $rgb RG ');
  if (s.pen == _marker) c.write('/M gs ');
  var p = s.points;
  if (s.pen == _rectangle && p.length == 6) {
    // Two opposite corners.
    p = Float64List.fromList([p[0], p[1], 1, p[3], p[1], 1, p[3], p[4], 1, p[0], p[4], 1]);
  }
  final closed = s.pen == _rectangle || s.pen == _outline;
  // The brush and the fountain pen follow the pressure.
  double width(int i) => switch (s.pen) {
        _brush => math.max(0.5, s.width * 1.37 * math.pow(p[i + 2], 0.59)),
        _fountain => s.width * 2.35 * math.pow(p[i + 2], 0.43),
        _ => s.width,
      };
  final even = s.pen != _brush && s.pen != _fountain;
  final kept = _simplify(p);
  double? now;
  for (var k = 0; k < kept.length; k++) {
    final i = kept[k], w = even ? s.width : (width(i) * 2).round() / 2;
    if (now == null || w != now) {
      if (now != null) c.write('${_n(p[i])} ${_n(p[i + 1])} l S ');
      c.write('${_n(math.max(1, w))} w ${_n(p[i])} ${_n(p[i + 1])} m ');
      now = w;
      if (kept.length > 1) continue;
    }
    c.write('${_n(p[i])} ${_n(p[i + 1])} l ');
  }
  c.write(closed ? 's Q\n' : 'S Q\n');
}

/// The points that matter (Douglas and Peucker): the tablet records many more
/// than the eye can tell apart. Indices in [p].
List<int> _simplify(Float64List p) {
  const tolerance = 0.3;
  final n = p.length ~/ 3;
  if (n < 3) return [for (var i = 0; i < n; i++) i * 3];
  final keep = List.filled(n, false)
    ..[0] = true
    ..[n - 1] = true;
  final todo = [(0, n - 1)];
  while (todo.isNotEmpty) {
    final (a, b) = todo.removeLast();
    final ax = p[a * 3], ay = p[a * 3 + 1], dx = p[b * 3] - ax, dy = p[b * 3 + 1] - ay;
    final length = dx * dx + dy * dy;
    var far = tolerance * tolerance, at = -1;
    for (var i = a + 1; i < b; i++) {
      final x = p[i * 3] - ax, y = p[i * 3 + 1] - ay;
      final t = length == 0 ? 0.0 : ((x * dx + y * dy) / length).clamp(0.0, 1.0);
      final ex = x - t * dx, ey = y - t * dy, d = ex * ex + ey * ey;
      if (d > far) {
        far = d;
        at = i;
      }
    }
    if (at < 0) continue;
    keep[at] = true;
    todo
      ..add((a, at))
      ..add((at, b));
  }
  return [for (var i = 0; i < n; i++) if (keep[i]) i * 3];
}
