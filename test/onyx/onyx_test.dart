import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:easynote/onyx/onyx_branch.dart';
import 'package:easynote/onyx/onyx_library.dart';
import 'package:easynote/onyx/onyx_notes.dart';
import 'package:easynote/onyx/onyx_pdf.dart';
import 'package:easynote/onyx/onyx_uploader.dart';
import 'package:easynote/store/blob_sha.dart';
import 'package:easynote/sync/github_remote.dart';
import 'package:easynote/sync/remote_repo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A protobuf field: a varint, a float or bytes.
List<int> _field(int n, Object v) {
  List<int> varint(int v) => [for (; v > 127; v >>= 7) v & 127 | 128, v];
  return switch (v) {
    final int v => [...varint(n << 3), ...varint(v)],
    final double v => [...varint(n << 3 | 5), ...(ByteData(4)..setFloat32(0, v, Endian.little)).buffer.asUint8List()],
    final List<int> v => [...varint(n << 3 | 2), ...varint(v.length), ...v],
    _ => throw ArgumentError(v),
  };
}

void main() {
  late Directory tmp, strokes;
  late FakeOnyxBranch branch;
  late List<Map<String, Object?>>? rows;
  final now = DateTime(2026, 5, 4, 20);

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('easynote_onyx_');
    strokes = Directory('${tmp.path}/ksync')..createSync();
    branch = FakeOnyxBranch();
    rows = [];
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  void row(String id, String title, {int type = 1, String? parent, int status = 1, int locked = 0, int pages = 1}) =>
      rows!.add({
        'uniqueId': id, 'title': title, 'type': type, 'parentUniqueId': parent, 'status': status, //
        'encryptionType': locked,
        'pageNameList': jsonEncode({'pageNameList': [for (var i = 1; i <= pages; i++) '$id-p$i']}),
      });

  /// One stroke on the first page of [id], as the tablet stores it.
  void write(String id, String stroke, List<(double, double)> points,
      {DateTime? at, int pen = 2, int color = 0xff000000, bool erased = false, List<double>? matrix, int time = 1}) {
    final page = '$id-p1', uuid = stroke.padRight(36);
    final body = BytesBuilder()..add(List.filled(76, 0));
    for (final (x, y) in points) {
      body.add((ByteData(16)..setFloat32(0, x)..setFloat32(4, y)..setUint16(10, 2048)).buffer.asUint8List());
    }
    final index = body.length;
    body
      ..add(ascii.encode(uuid))
      ..add((ByteData(12)..setUint32(0, 76)..setUint32(4, index - 76)..setUint32(8, index)).buffer.asUint8List());
    final style = _field(1, [
      ..._field(1, ascii.encode(uuid)), ..._field(3, time), ..._field(4, color), ..._field(5, 3.0), //
      if (matrix != null) ..._field(8, utf8.encode(jsonEncode({'values': matrix}))),
      ..._field(12, pen), if (erased) ..._field(15, 1),
    ]);
    final zip = ZipEncoder().encodeBytes(Archive()..addFile(ArchiveFile.bytes('s', style)));
    for (final (path, bytes) in [
      ('point/$id/$page/$page#$stroke#points', body.takeBytes()),
      ('document/$id/shape/$page#$stroke$time#$time.zip', zip),
    ]) {
      File('${strokes.path}/$path')
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes)
        ..setLastModifiedSync(at ?? now.subtract(const Duration(hours: 1)));
    }
  }

  File cache() => File('${tmp.path}/cache.json');
  OnyxUploader uploader() => OnyxUploader(
      notebooks: () async => rows == null ? null : notebooksFrom(rows!),
      strokes: strokes, cache: cache(), branch: branch, clock: () => now); //

  group('notebooks of the tablet', () {
    test('named and placed as on the tablet; deleted and locked ones left out', () {
      row('f', 'Research', type: 0);
      row('a', '01_05_26', parent: 'f');
      row('b', 'Ideas / plans', pages: 2);
      row('b222', 'ideas - plans');
      row('c', 'Deleted', status: 0);
      row('d', 'Locked', locked: 1);
      expect([for (final n in notebooksFrom(rows!)) (n.path, n.pages.length)],
          [('Research/01_05_26.pdf', 1), ('Ideas - plans.pdf', 2), ('ideas - plans (b222).pdf', 1)]);
    });

    test('drawn: moved, highlighted, and without what was erased', () {
      row('a', 'Ideas', pages: 2);
      write('a', 'line', [(10, 10), (20, 10), (30, 10)], matrix: [1, 0, 100, 0, 1, 5, 0, 0, 1]);
      write('a', 'mark', [(1, 2), (3, 4)], pen: 15, color: 0xffff0000);
      write('a', 'gone', [(700, 700), (800, 800)], erased: true);
      final n = notebooksFrom(rows!).single;
      final pdf = notebookPdf(strokes, n)!;
      expect(notebookPdf(strokes, n), pdf, reason: 'the same strokes give the same file');
      final text = latin1.decode(pdf);
      expect(RegExp('/Type/Page/').allMatches(text).length, 2);
      final from = text.indexOf('stream\n') + 7;
      final page = latin1.decode(zlib.decode(pdf.sublist(from, text.indexOf('\nendstream'))));
      expect(page, contains('0.00 0.00 0.00 RG 3 w 110 15 m 130 15 l S'));
      expect(page, contains('1.00 0.00 0.00 RG /M gs 3 w 1 2 m 3 4 l S'));
      expect(page, isNot(contains('700')));
    });
  });

  group('uploader', () {
    const line = [(1.0, 1.0), (9.0, 9.0)];

    test('sends new and changed notebooks once, and keeps the others', () async {
      row('a', '01_05_26');
      row('b', 'Ideas');
      row('c', 'Blank');
      write('a', 's1', line);
      write('b', 's1', line);
      expect((await uploader().run())!.sent, unorderedEquals(['01_05_26.pdf', 'Ideas.pdf']));
      expect(branch.puts, 1);
      expect((await uploader().run())!.sent, isEmpty);
      final before = branch.entries['Ideas.pdf'];
      write('a', 's2', line, at: now.subtract(const Duration(minutes: 5)), color: 0xffff0000);
      expect((await uploader().run())!.sent, ['01_05_26.pdf']);
      expect(branch.entries['01_05_26.pdf']!.modified, now.subtract(const Duration(minutes: 5)));
      expect(branch.entries['Ideas.pdf'], same(before));
    });

    test('written in a moment ago: waits', () async {
      row('a', 'Ideas');
      write('a', 's1', line, at: now.subtract(const Duration(seconds: 10)));
      final r = (await uploader().run())!;
      expect([r.sent, r.error, r.found, r.waiting], [isEmpty, null, 1, 1]);
    });

    test('renamed: the old name goes. Deleted on the tablet: it stays', () async {
      row('a', 'Ideas');
      row('b', 'Plans');
      write('a', 's1', line);
      write('b', 's1', line);
      await uploader().run();
      rows = [];
      row('a', 'Better ideas');
      expect((await uploader().run())!.sent, ['Better ideas.pdf']);
      expect(branch.entries.keys, unorderedEquals(['Better ideas.pdf', 'Plans.pdf']));
    });

    test('a refused or damaged notebook is reported, and the others go out', () async {
      for (final id in ['a', 'b', 'c']) {
        row(id, id);
        write(id, 's1', line);
      }
      branch.refused = 'a.pdf';
      var r = (await uploader().run())!;
      expect([r.sent, r.error], [unorderedEquals(['b.pdf', 'c.pdf']), 'a.pdf: GitHub answered HTTP 422']);
      branch.refused = null;
      File('${strokes.path}/point/b/b-p1/b-p1#s1#points')
        ..writeAsBytesSync([1, 2, 3, 4, 5])
        ..setLastModifiedSync(now.subtract(const Duration(minutes: 5)));
      r = (await uploader().run())!;
      expect([r.sent, r.error], [['a.pdf'], startsWith('b.pdf cannot be read')]);
      expect((await OnyxUploader.last(cache()))!.sent, ['a.pdf']);
    });

    test('offline, no Notes app, or repository out of reach: said, and the next run catches up', () async {
      row('a', 'Ideas');
      write('a', 's1', line);
      branch.fail = const RemoteException('offline', offline: true);
      expect((await uploader().run())!.error, 'No connection to GitHub.');
      branch.fail = null;
      branch.missing = true;
      expect((await uploader().run())!.error, startsWith('The notebooks repository was not found'));
      branch.missing = false;
      final saved = rows;
      rows = null;
      expect((await uploader().run())!.error, startsWith('The Onyx Notes app was not found'));
      rows = saved;
      expect((await uploader().run())!.sent, ['Ideas.pdf']);
    });

    test('two runs at once: the second gives way', () async {
      row('a', 'Ideas');
      write('a', 's1', line);
      final r = await Future.wait([uploader().run(), uploader().run()]);
      expect(r.whereType<OnyxResult>().length, 1);
      expect(branch.puts, 1);
    });
  });

  group('library', () {
    OnyxLibrary library() => OnyxLibrary(Directory('${tmp.path}/lib'), () => branch);

    test('sorted, downloaded once, readable offline, old versions dropped', () async {
      await branch.put({'01_05_26.pdf': (bytes: utf8.encode('v1'), modified: now)});
      await branch.put({'Ideas.pdf': (bytes: utf8.encode('i'), modified: DateTime(2026, 5, 3))});
      await branch.put({'9_4_2026.pdf': (bytes: utf8.encode('old'), modified: now)});
      var l = library();
      await l.load();
      await l.refresh();
      expect([for (final e in l.entries) e.path], ['Ideas.pdf', '01_05_26.pdf', '9_4_2026.pdf']);
      expect(l.latestDated!.path, '01_05_26.pdf');
      final first = await l.open(l.latestDated!);
      await l.open(l.latestDated!);
      expect((first.readAsStringSync(), branch.fetches), ('v1', 1));
      expect(l.pageOf(l.latestDated!), 1);
      await l.setPage(l.latestDated!, 7);

      branch.fail = const RemoteException('offline', offline: true);
      l = library();
      await l.load();
      await l.refresh();
      expect(l.entries.length, 3);
      expect((await l.open(l.latestDated!)).readAsStringSync(), 'v1');
      expect(l.open(l.entries.first), throwsA(isA<RemoteException>()));

      branch.fail = null;
      await branch.put({'01_05_26.pdf': (bytes: utf8.encode('v2'), modified: now)});
      await l.refresh();
      expect(first.existsSync(), isFalse);
      expect((await l.open(l.latestDated!)).readAsStringSync(), 'v2');
      expect(l.pageOf(l.latestDated!), 7);
    });

    test('dates in names', () {
      expect(dateInName('a/28_4_26.pdf'), DateTime(2026, 4, 28));
      expect(dateInName('45_13_26.pdf'), isNull);
      expect(dateInName('28_4_26 copy.pdf'), isNull);
    });
  });

  test('GitHub: the branch is replaced without a parent', () async {
    final blobs = <String, List<int>>{};
    var tree = <dynamic>[];
    var ref = 'c0';
    final calls = <String>[];
    http.Response json(Object b, [int status = 200]) => http.Response(jsonEncode(b), status);
    final api = GithubOnyxBranch(GithubRemote(
      owner: 'o', repo: 'r', branch: 'main', token: 't', //
      client: MockClient((req) async {
        final path = req.url.path.replaceFirst('/repos/o/r/git', '');
        final body = req.body.isEmpty ? null : jsonDecode(req.body);
        calls.add('${req.method} $path');
        if (path == '/ref/heads/main') return json({'object': {'sha': ref}});
        if (path.startsWith('/trees/')) return json({'truncated': false, 'tree': tree});
        if (path == '/blobs') {
          final bytes = base64.decode(body['content'] as String);
          blobs[gitBlobSha(bytes)] = bytes;
          return json({'sha': gitBlobSha(bytes)}, 201);
        }
        if (path.startsWith('/blobs/')) return json({'content': base64.encode(blobs[path.substring(7)]!)});
        if (path == '/trees') {
          expect(body.containsKey('base_tree'), isFalse);
          tree = [for (final e in body['tree'] as List) {...e as Map, 'size': blobs[e['sha']]!.length}];
          return json({'sha': 't'}, 201);
        }
        if (path == '/commits') {
          expect(body['parents'], isEmpty);
          return json({'sha': 'c${calls.length}'}, 201);
        }
        expect([req.method, path, body['force']], ['PATCH', '/refs/heads/main', true]);
        ref = body['sha'] as String;
        return json({});
      }),
    ));
    tree = [{'path': 'README.md', 'type': 'blob', 'sha': 'r', 'size': 1}];
    await api.put({'a.pdf': (bytes: [1], modified: DateTime.utc(2026, 5, 1))});
    await api.put({'b/c.pdf': (bytes: [2, 3], modified: DateTime.utc(2026, 5, 2))});
    final l = await api.list((await api.head())!);
    expect([for (final e in l) (e.path, e.modified, e.size)],
        [('a.pdf', DateTime.utc(2026, 5, 1), 1), ('b/c.pdf', DateTime.utc(2026, 5, 2), 2)]);
    expect(await api.fetch(l.last.sha), [2, 3]);
  });
}
