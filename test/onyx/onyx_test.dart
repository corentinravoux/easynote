import 'dart:convert';
import 'dart:io';

import 'package:easynote/onyx/onyx_branch.dart';
import 'package:easynote/onyx/onyx_library.dart';
import 'package:easynote/onyx/onyx_uploader.dart';
import 'package:easynote/store/blob_sha.dart';
import 'package:easynote/sync/github_remote.dart';
import 'package:easynote/sync/remote_repo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late Directory tmp, folder;
  late FakeOnyxBranch branch;
  final now = DateTime(2026, 5, 4, 20);

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('easynote_onyx_');
    folder = Directory('${tmp.path}/note')..createSync();
    branch = FakeOnyxBranch();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  void pdf(String path, String text, {DateTime? at, String end = '%%EOF\n'}) {
    File('${folder.path}/$path')
      ..createSync(recursive: true)
      ..writeAsStringSync('%PDF $text $end')
      ..setLastModifiedSync(at ?? now.subtract(const Duration(hours: 1)));
  }

  OnyxUploader uploader() =>
      OnyxUploader(folder: folder, cache: File('${tmp.path}/cache.json'), branch: branch, clock: () => now);

  group('uploader', () {
    test('sends new and changed PDFs once, and keeps the others', () async {
      pdf('Research/01_05_26.pdf', 'one');
      pdf('Ideas.pdf', 'a');
      pdf('Ideas.note', 'not a pdf');
      expect((await uploader().run())!.sent, ['Ideas.pdf', 'Research/01_05_26.pdf']);
      expect((await uploader().run())!.sent, isEmpty);
      final before = branch.entries['Ideas.pdf']!;
      pdf('Research/01_05_26.pdf', 'one two', at: now.subtract(const Duration(minutes: 5)));
      expect((await uploader().run())!.sent, ['Research/01_05_26.pdf']);
      expect(branch.entries['Research/01_05_26.pdf']!.modified, now.subtract(const Duration(minutes: 5)));
      expect(branch.entries['Ideas.pdf'], same(before));
    });

    test('exported again without a change: nothing is sent', () async {
      pdf('Ideas.pdf', 'a');
      await uploader().run();
      pdf('Ideas.pdf', 'a', at: now.subtract(const Duration(minutes: 5)));
      expect((await uploader().run())!.sent, isEmpty);
    });

    test('a PDF still being written waits', () async {
      pdf('half.pdf', 'x', end: '');
      pdf('fresh.pdf', 'x', at: now.subtract(const Duration(seconds: 10)));
      final r = (await uploader().run())!;
      expect([r.sent, r.error, r.found, r.waiting], [isEmpty, null, 2, 2]);
    });

    test('too large: reported, and the others go out', () async {
      pdf('big.pdf', 'x');
      final f = File('${folder.path}/big.pdf').openSync(mode: FileMode.append)
        ..truncateSync(OnyxUploader.maxBytes + 1);
      f.closeSync();
      pdf('small.pdf', 'x');
      final r = (await uploader().run())!;
      expect([r.tooLarge, r.sent], [['big.pdf'], ['small.pdf']]);
      expect((await OnyxUploader.last(File('${tmp.path}/cache.json')))!.tooLarge, ['big.pdf']);
    });

    test('a refused PDF is reported, and the others go out', () async {
      pdf('a.pdf', 'x');
      pdf('longer.pdf', 'xyz');
      branch.refused = 'a.pdf';
      final r = (await uploader().run())!;
      expect([r.sent, r.error], [['longer.pdf'], 'a.pdf: GitHub answered HTTP 422']);
    });

    test('an emptied folder deletes nothing', () async {
      pdf('Ideas.pdf', 'a');
      await uploader().run();
      File('${folder.path}/Ideas.pdf').deleteSync();
      expect((await uploader().run())!.sent, isEmpty);
      expect(branch.entries.keys, ['Ideas.pdf']);
    });

    test('offline or missing folder: an error, and the next run catches up', () async {
      pdf('Ideas.pdf', 'a');
      branch.fail = const RemoteException('offline', offline: true);
      expect((await uploader().run())!.error, 'No connection to GitHub.');
      branch.fail = null;
      expect((await uploader().run())!.sent, ['Ideas.pdf']);
      folder.deleteSync(recursive: true);
      expect((await uploader().run())!.error, startsWith('The folder cannot be read'));
      folder.createSync();
    });

    test('repository out of reach: said, and nothing is sent', () async {
      pdf('Ideas.pdf', 'a');
      branch.missing = true;
      expect((await uploader().run())!.error, startsWith('The notebooks repository was not found'));
      expect(branch.puts, 0);
    });

    test('two runs at once: the second gives way', () async {
      pdf('Ideas.pdf', 'a');
      final r = await Future.wait([uploader().run(), uploader().run()]);
      expect(r.whereType<OnyxResult>().length, 1);
      expect(branch.puts, 1);
    });
  });

  group('library', () {
    OnyxLibrary library() => OnyxLibrary(Directory('${tmp.path}/lib'), () => branch);

    test('sorted, downloaded once, readable offline, old versions dropped', () async {
      await branch.put({'01_05_26.pdf': utf8.encode('v1')}, now: now);
      await branch.put({'Ideas.pdf': utf8.encode('i')}, now: DateTime(2026, 5, 3));
      await branch.put({'9_4_2026.pdf': utf8.encode('old')}, now: now);
      var l = library();
      await l.load();
      await l.refresh();
      expect([for (final e in l.entries) e.path], ['Ideas.pdf', '01_05_26.pdf', '9_4_2026.pdf']);
      expect(l.latestDated!.path, '01_05_26.pdf');
      final first = await l.open(l.latestDated!);
      await l.open(l.latestDated!);
      expect((first.readAsStringSync(), branch.fetches), ('v1', 1));

      branch.fail = const RemoteException('offline', offline: true);
      l = library();
      await l.load();
      await l.refresh();
      expect(l.entries.length, 3);
      expect((await l.open(l.latestDated!)).readAsStringSync(), 'v1');
      expect(l.open(l.entries.first), throwsA(isA<RemoteException>()));

      branch.fail = null;
      await branch.put({'01_05_26.pdf': utf8.encode('v2')}, now: now);
      await l.refresh();
      expect(first.existsSync(), isFalse);
      expect((await l.open(l.latestDated!)).readAsStringSync(), 'v2');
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
    await api.put({'a.pdf': [1]}, now: DateTime.utc(2026, 5, 1));
    await api.put({'b/c.pdf': [2, 3]}, now: DateTime.utc(2026, 5, 2));
    final l = await api.list((await api.head())!);
    expect([for (final e in l) (e.path, e.modified, e.size)],
        [('a.pdf', DateTime.utc(2026, 5, 1), 1), ('b/c.pdf', DateTime.utc(2026, 5, 2), 2)]);
    expect(await api.fetch(l.last.sha), [2, 3]);
  });
}
