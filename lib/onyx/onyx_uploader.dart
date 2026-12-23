import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

import '../store/blob_sha.dart';
import '../sync/remote_repo.dart';
import 'onyx_branch.dart';

class OnyxResult {
  final DateTime at;
  final int found;
  final List<String> sent, tooLarge;
  final String? error;

  /// PDFs still being written, left for the next run.
  final int waiting;
  const OnyxResult(this.at,
      {this.found = 0, this.sent = const [], this.tooLarge = const [], this.waiting = 0, this.error});

  Map<String, dynamic> toJson() =>
      {'at': at.toIso8601String(), 'found': found, 'sent': sent, 'tooLarge': tooLarge, 'waiting': waiting, 'error': error};

  static OnyxResult fromJson(Map<String, dynamic> j) => OnyxResult(
        DateTime.parse(j['at'] as String),
        found: j['found'] as int,
        sent: (j['sent'] as List).cast(),
        tooLarge: (j['tooLarge'] as List).cast(),
        waiting: j['waiting'] as int? ?? 0,
        error: j['error'] as String?,
      );
}

/// Sends the PDFs of [folder] that are new or changed. Never deletes
/// anything, neither in the folder nor on the branch.
class OnyxUploader {
  /// GitHub refuses larger files through its API.
  static const maxBytes = 40 * 1024 * 1024;

  final Directory folder;

  /// Size, date and hash of the PDFs already read, and the last result.
  final File cache;
  final OnyxBranch branch;
  final DateTime Function() clock;

  /// Asked before each file, so that a run can be stopped.
  final bool Function() cancelled;

  OnyxUploader({required this.folder, required this.cache, required this.branch, DateTime Function()? clock, bool Function()? cancelled})
      : clock = clock ?? DateTime.now,
        cancelled = cancelled ?? (() => false);

  File get _lock => File('${cache.path}.lock');

  /// Null when another run, in the app or in the background, is under way.
  Future<OnyxResult?> run() async {
    await cache.parent.create(recursive: true);
    try {
      if (await _lock.exists() && DateTime.now().difference(await _lock.lastModified()).inMinutes >= 2) {
        await _lock.delete(); // left by a run that was killed
      }
      await _lock.create(exclusive: true);
    } on FileSystemException {
      return null;
    }
    final alive = Timer.periodic(const Duration(seconds: 20), (_) {
      _lock.setLastModified(DateTime.now()).ignore();
    });
    try {
      final state = await _readCache(cache);
      final known = (state['files'] as Map?)?.cast<String, dynamic>() ?? {};
      final r = await _run(known);
      final tmp = File('${cache.path}.tmp');
      await tmp.writeAsString(jsonEncode({'files': known, 'last': r.toJson()}));
      await tmp.rename(cache.path);
      return r;
    } finally {
      alive.cancel();
      await _lock.delete();
    }
  }

  static Future<Map<String, dynamic>> _readCache(File cache) async {
    try {
      return jsonDecode(await cache.readAsString()) as Map<String, dynamic>;
    } on FileSystemException {
      return {};
    } on FormatException {
      return {};
    }
  }

  static Future<OnyxResult?> last(File cache) async {
    final j = (await _readCache(cache))['last'];
    return j == null ? null : OnyxResult.fromJson(j as Map<String, dynamic>);
  }

  /// The PDFs under [folder], by path relative to it.
  static Future<Map<String, File>> pdfs(Directory folder) async => {
        await for (final f in folder.list(recursive: true, followLinks: false))
          if (f is File && f.path.toLowerCase().endsWith('.pdf'))
            p.posix.joinAll(p.split(p.relative(f.path, from: folder.path))): f,
      };

  Future<OnyxResult> _run(Map<String, dynamic> known) async {
    final sent = <String>[], tooLarge = <String>[];
    var found = 0, waiting = 0;
    String? error;
    try {
      final files = await pdfs(folder);
      found = files.length;
      final at = await branch.head();
      if (at == null) {
        return OnyxResult(clock(),
            found: found, error: 'The notebooks repository was not found: check its name and the access of the token.');
      }
      final remote = {for (final e in await branch.list(at)) e.path: e.sha};
      // Smallest first: a slow connection then only holds back large ones.
      final stats = {for (final e in files.entries) e.key: await e.value.stat()};
      for (final path in files.keys.toList()..sort((a, b) => stats[a]!.size.compareTo(stats[b]!.size))) {
        if (cancelled()) break;
        final stat = stats[path]!;
        if (stat.size > maxBytes) {
          tooLarge.add(path);
          continue;
        }
        final seen = known[path];
        final ms = stat.modified.millisecondsSinceEpoch;
        if (seen != null && seen['size'] == stat.size && seen['modified'] == ms && remote[path] == seen['sha']) {
          continue;
        }
        // Still being written: next time.
        if (clock().difference(stat.modified).inSeconds < 60) {
          waiting++;
          continue;
        }
        try {
          final bytes = await files[path]!.readAsBytes();
          if (!_complete(bytes)) {
            waiting++;
            continue;
          }
          final sha = await Isolate.run(() => gitBlobSha(bytes));
          if (remote[path] != sha) {
            // One at a time: an interrupted run keeps what it has sent.
            await branch.put({path: bytes}, now: stat.modified);
            sent.add(path);
          }
          known[path] = {'size': stat.size, 'modified': ms, 'sha': sha};
        } on RemoteException catch (e) {
          if (e.offline) rethrow;
          error = '$path: ${e.message}';
        } on FileSystemException catch (e) {
          error = '$path cannot be read: ${e.osError?.message ?? e.message}';
        }
      }
    } on AuthException {
      error = 'GitHub refused the token.';
    } on RemoteException catch (e) {
      error = e.offline ? 'No connection to GitHub.' : e.message;
    } on FileSystemException catch (e) {
      error = 'The folder cannot be read: ${e.osError?.message ?? e.message}';
    }
    return OnyxResult(clock(), found: found, sent: sent, tooLarge: tooLarge, waiting: waiting, error: error);
  }

  static bool _complete(List<int> bytes) {
    final tail = bytes.sublist(bytes.length > 1024 ? bytes.length - 1024 : 0);
    return latin1.decode(tail).contains('%%EOF');
  }
}
