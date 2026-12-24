import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import '../store/blob_sha.dart';
import '../sync/remote_repo.dart';
import 'onyx_branch.dart';
import 'onyx_notes.dart';
import 'onyx_pdf.dart';

class OnyxResult {
  final DateTime at;
  final int found;
  final List<String> sent;
  final String? error;

  /// Notebooks being written in, left for the next run.
  final int waiting;
  const OnyxResult(this.at,
      {this.found = 0, this.sent = const [], this.waiting = 0, this.error});

  Map<String, dynamic> toJson() =>
      {'at': at.toIso8601String(), 'found': found, 'sent': sent, 'waiting': waiting, 'error': error};

  static OnyxResult fromJson(Map<String, dynamic> j) => OnyxResult(
        DateTime.parse(j['at'] as String),
        found: j['found'] as int,
        sent: (j['sent'] as List).cast(),
        waiting: j['waiting'] as int? ?? 0,
        error: j['error'] as String?,
      );
}

/// Draws the notebooks that are new or changed and sends them. Never writes on
/// the tablet; a notebook deleted there stays online.
class OnyxUploader {
  /// Sent together, to spare GitHub's hourly limits.
  static const _group = 8;

  /// The notebooks as the Notes app lists them, null without this app.
  final Future<List<OnyxNotebook>?> Function() notebooks;

  /// Where their pen strokes are.
  final Directory strokes;

  /// What was sent of each notebook, and the last result.
  final File cache;
  final OnyxBranch branch;
  final DateTime Function() clock;

  /// Asked before each notebook, so that a run can be stopped.
  final bool Function() cancelled;

  OnyxUploader({
    required this.notebooks,
    required this.strokes,
    required this.cache,
    required this.branch,
    DateTime Function()? clock,
    bool Function()? cancelled,
  })  : clock = clock ?? DateTime.now,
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
      final known = (state['notebooks'] as Map?)?.cast<String, dynamic>() ?? {};
      Future<void> save(Object? last) async {
        final tmp = File('${cache.path}.tmp');
        await tmp.writeAsString(jsonEncode({'notebooks': known, 'last': last}));
        await tmp.rename(cache.path);
      }

      // Saved after each group: an interrupted run keeps what it has done.
      final r = await _run(known, () => save(state['last']));
      await save(r.toJson());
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

  /// In another isolate: a long notebook would freeze the app.
  static Future<(List<int>, String)?> _draw(Directory strokes, OnyxNotebook n) => Isolate.run(() {
        final bytes = notebookPdf(strokes, n);
        return bytes == null ? null : (bytes, gitBlobSha(bytes));
      });

  Future<OnyxResult> _run(Map<String, dynamic> known, Future<void> Function() save) async {
    final sent = <String>[];
    var found = 0, waiting = 0;
    String? error;
    try {
      final all = await notebooks();
      if (all == null) return OnyxResult(clock(), error: 'The Onyx Notes app was not found on this device.');
      found = all.length;
      final at = await branch.head();
      if (at == null) {
        return OnyxResult(clock(),
            found: found, error: 'The notebooks repository was not found: check its name and the access of the token.');
      }
      final remote = {for (final e in await branch.list(at)) e.path: e.sha};
      final names = {for (final n in all) n.path};
      final stamps = {for (final n in all) n: notebookStamp(strokes, n)};

      // What a group changes in [known] once it is sent.
      final group = <String, OnyxFile>{}, remove = <String>{}, done = <String, dynamic>{};
      Future<void> send() async {
        if (group.isEmpty) return;
        try {
          await branch.put({...group}, remove: {...remove});
          sent.addAll(group.keys);
          known.addAll(done);
        } on RemoteException catch (e) {
          if (e.offline || group.length == 1) {
            if (e.offline) rethrow;
            error = '${group.keys.single}: ${e.message}';
          } else {
            // One of them is refused: the others still go out.
            for (final MapEntry(key: id, value: d) in done.entries) {
              final path = d['path'] as String;
              try {
                await branch.put({path: group[path]!}, remove: {if (remove.contains(known[id]?['path'])) known[id]['path'] as String});
                sent.add(path);
                known[id] = d;
              } on RemoteException catch (e) {
                if (e.offline) rethrow;
                error = '$path: ${e.message}';
              }
            }
          }
        }
        group.clear();
        remove.clear();
        done.clear();
        await save();
      }

      // Smallest first: a slow connection then only holds back large ones.
      for (final n in all..sort((a, b) => stamps[a]!.$2.compareTo(stamps[b]!.$2))) {
        if (cancelled()) break;
        final (stamp, _, last) = stamps[n]!;
        final before = known[n.id];
        if (before != null && before['stamp'] == stamp && before['path'] == n.path && remote[n.path] == before['sha']) {
          continue;
        }
        // The pen may still be on the page: next time.
        if (clock().difference(last).inSeconds < 60) {
          waiting++;
          continue;
        }
        try {
          final pdf = await _draw(strokes, n);
          final state = {'path': n.path, 'stamp': stamp, 'sha': pdf?.$2};
          if (pdf == null || remote[n.path] == pdf.$2) {
            known[n.id] = state;
            continue;
          }
          group[n.path] = (bytes: pdf.$1, modified: last);
          done[n.id] = state;
          // Renamed or moved on the tablet.
          if (before != null && before['path'] != n.path && !names.contains(before['path'])) {
            remove.add(before['path'] as String);
          }
          if (group.length == _group) await send();
        } on FileSystemException catch (e) {
          error = '${n.path} cannot be read: ${e.osError?.message ?? e.message}';
        } on FormatException catch (e) {
          error = '${n.path} cannot be read: ${e.message}';
        } on RangeError {
          error = '${n.path} cannot be read: its file is damaged.';
        }
      }
      await send();
    } on AuthException {
      error = 'GitHub refused the token.';
    } on RemoteException catch (e) {
      error = e.offline ? 'No connection to GitHub.' : e.message;
    } on FileSystemException catch (e) {
      error = 'The notebooks cannot be read: ${e.osError?.message ?? e.message}';
    }
    return OnyxResult(clock(), found: found, sent: sent, waiting: waiting, error: error);
  }
}
