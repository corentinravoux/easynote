import 'dart:convert';
import 'dart:isolate';

import '../store/blob_sha.dart';
import '../sync/github_remote.dart';
import '../sync/remote_repo.dart';

/// A handwritten notebook, as a PDF, in the notebooks repository.
class OnyxEntry {
  final String path, sha;
  final DateTime modified;
  final int size;
  const OnyxEntry(this.path, this.sha, this.modified, this.size);

  Map<String, dynamic> toJson() =>
      {'sha': sha, 'modified': modified.toUtc().toIso8601String(), 'size': size};

  static OnyxEntry fromJson(String path, Map<String, dynamic> j) => OnyxEntry(
      path, j['sha'] as String, DateTime.parse(j['modified'] as String), j['size'] as int);
}

/// The repository holding the latest version of each notebook, without
/// history: kept apart from the notes, so that these stay light to sync.
abstract class OnyxBranch {
  /// Commit of the branch, or null when it is not found: wrong name, deleted,
  /// or out of the token's reach.
  Future<String?> head();

  Future<List<OnyxEntry>> list(String head);

  Future<List<int>> fetch(String sha);

  /// Add or replace [files] and drop the paths in [remove]; the other
  /// notebooks stay.
  Future<void> put(Map<String, OnyxFile> files, {Set<String> remove = const {}});
}

typedef OnyxFile = ({List<int> bytes, DateTime modified});

/// Lists the notebooks with their dates, which git itself does not keep.
const _indexPath = 'index.json';

class GithubOnyxBranch implements OnyxBranch {
  final GithubRemote _api;
  GithubOnyxBranch(this._api);

  @override
  Future<String?> head() async {
    try {
      return await _api.headSha();
    } on RemoteException catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  @override
  Future<List<OnyxEntry>> list(String head) async {
    final j = await _api.send('GET', '/git/trees/$head?recursive=1');
    if (j['truncated'] == true) throw const RemoteException('too many notebooks to list');
    final blobs = [
      for (final e in j['tree'] as List)
        if (e['type'] == 'blob') e,
    ];
    var dates = const <String, dynamic>{};
    for (final e in blobs) {
      if (e['path'] != _indexPath) continue;
      try {
        dates = (jsonDecode(utf8.decode(await fetch(e['sha'] as String))) as Map)['files'] as Map<String, dynamic>;
      } on FormatException {
        // The dates come back with the next upload.
      }
    }
    return [
      for (final e in blobs)
        if ((e['path'] as String).toLowerCase().endsWith('.pdf'))
          OnyxEntry(
            e['path'] as String,
            e['sha'] as String,
            DateTime.tryParse('${dates[e['path']]?['modified']}') ?? DateTime.utc(1970),
            e['size'] as int? ?? 0,
          ),
    ];
  }

  @override
  Future<List<int>> fetch(String sha) => _api.blob(sha);

  /// Encoded in another isolate: a long notebook would freeze the app.
  Future<String> _blob(List<int> bytes) async {
    final body = await Isolate.run(() => jsonEncode({'content': base64.encode(bytes), 'encoding': 'base64'}));
    return (await _api.send('POST', '/git/blobs', body: body))['sha'] as String;
  }

  @override
  Future<void> put(Map<String, OnyxFile> files, {Set<String> remove = const {}}) async {
    final shas = {for (final e in files.entries) e.key: await _blob(e.value.bytes)};
    // Read after the long uploads, so that the list is as fresh as possible.
    final at = await _api.headSha();
    final all = {
      for (final e in await list(at))
        if (!remove.contains(e.path)) e.path: e,
      for (final e in files.entries) e.key: OnyxEntry(e.key, shas[e.key]!, e.value.modified, e.value.bytes.length),
    };
    final index = await _blob(utf8.encode(const JsonEncoder.withIndent(' ')
        .convert({'files': {for (final e in all.values) e.path: e.toJson()}})));
    final tree = await _api.send('POST', '/git/trees', body: {
      'tree': [
        for (final e in all.values) {'path': e.path, 'mode': '100644', 'type': 'blob', 'sha': e.sha},
        {'path': _indexPath, 'mode': '100644', 'type': 'blob', 'sha': index},
      ],
    });
    // No parent: old versions are dropped, and the repository stays small.
    final commit = await _api.send('POST', '/git/commits',
        body: {'message': 'notebooks: ${files.keys.join(', ')}', 'tree': tree['sha'], 'parents': <String>[]});
    await _api.send('PATCH', '/git/refs/heads/${_api.branch}', body: {'sha': commit['sha'], 'force': true});
  }
}

/// In-memory [OnyxBranch], for tests.
class FakeOnyxBranch implements OnyxBranch {
  final entries = <String, OnyxEntry>{};
  final blobs = <String, List<int>>{};
  int puts = 0, fetches = 0;
  Object? fail;
  bool missing = false;

  /// A path that GitHub does not accept.
  String? refused;

  void _call() {
    if (fail != null) throw fail!;
  }

  @override
  Future<String?> head() async {
    _call();
    return missing ? null : 'c$puts';
  }

  @override
  Future<List<OnyxEntry>> list(String head) async {
    _call();
    return entries.values.toList();
  }

  @override
  Future<List<int>> fetch(String sha) async {
    _call();
    fetches++;
    return blobs[sha]!;
  }

  @override
  Future<void> put(Map<String, OnyxFile> files, {Set<String> remove = const {}}) async {
    _call();
    if (files.containsKey(refused)) throw const RemoteException('GitHub answered HTTP 422');
    puts++;
    entries.removeWhere((path, _) => remove.contains(path));
    files.forEach((path, f) {
      final sha = gitBlobSha(f.bytes);
      blobs[sha] = f.bytes;
      entries[path] = OnyxEntry(path, sha, f.modified, f.bytes.length);
    });
  }
}
