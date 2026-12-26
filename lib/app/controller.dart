import 'dart:async';

import 'package:flutter/foundation.dart';

import '../format/note.dart';
import '../format/slug.dart';
import '../format/projects_board.dart';
import '../format/today_list.dart';
import '../store/local_store.dart';
import '../store/paths.dart';
import '../sync/remote_repo.dart';
import '../sync/sync_engine.dart';

/// Virtual folder listing this device's recently opened notes.
const recentFolder = '@recent';

/// Virtual folder showing [todayPath] as a board.
const todayFolder = '@today';

/// Virtual folder showing [projectsPath] as a board.
const projectsFolder = '@projects';

/// Virtual folder listing the handwritten notebooks. Their own folders are
/// below it: `@onyx/Work/2026`.
const onyxFolder = '@onyx';

bool inNotebooks(String folder) => folder == onyxFolder || isUnder(folder, onyxFolder);

bool isVirtual(String folder) =>
    folder == recentFolder || folder == todayFolder || folder == projectsFolder || inNotebooks(folder);

/// The dated to-do list, an ordinary note at the top level.
const todayPath = 'today.md';

/// The map of the current projects; a dated note with headings.
const projectsPath = 'projects.md';

class NoteSummary {
  final String path;
  final String title;
  final List<String> preview;

  /// The same items as [preview], structured, for cards that draw their own
  /// bullets and checkboxes.
  final List<NoteLine> previewLines;
  final int todoCount, doneCount;
  final String _haystack;

  NoteSummary(this.path, Note note)
      : title = displayTitle(path, note),
        preview = previewOf(note),
        previewLines = note.lines.where((l) => l.text.trim().isNotEmpty).take(6).toList(),
        todoCount = note.todoCount,
        doneCount = note.doneCount,
        _haystack = fold([note.title, for (final l in note.lines) l.text].join('\n'));

  bool get conflict => basenameOf(path).contains('.conflict-');
  String get folder => parentOf(path);
  bool matches(String foldedQuery) => _haystack.contains(foldedQuery);
}

String displayTitle(String path, Note note) {
  if (note.title.trim().isNotEmpty) return note.title.trim();
  final base = basenameOf(path);
  return base.endsWith('.md') ? base.substring(0, base.length - 3) : base;
}

enum SyncPhase { localOnly, idle, syncing, synced, pending, offline, authError, error }

class SyncStatus {
  final SyncPhase phase;
  final int pending;
  final String? message;

  /// When this began.
  final DateTime at;
  SyncStatus(this.phase, {this.pending = 0, this.message}) : at = DateTime.now();
}

/// UI-facing state: the note list, the current folder and search, and sync.
class AppController extends ChangeNotifier {
  final LocalStore store;

  /// Builds the remote from current settings; returns null when sync is not
  /// configured, in which case the app works on local files only.
  RemoteRepo? Function() remoteFactory;
  String device;

  /// `owner/repo@branch` of the configured remote; see [SyncEngine.remoteId].
  String? Function() remoteId;

  AppController({
    required this.store,
    required this.remoteFactory,
    required this.device,
    String? Function()? remoteId,
  }) : remoteId = remoteId ?? (() => null);

  final Map<String, NoteSummary> _notes = {};
  List<String> _folders = [];
  TodayList? _today;

  /// The board, or null when there is no dated list.
  TodayList? get today => _today;

  ProjectsBoard? _projects;

  /// The map of the projects, or null when there is none.
  ProjectsBoard? get projects => _projects;

  /// Where the app opens, and where Back ends.
  String get homeFolder => _today != null ? todayFolder : '';

  /// Set by an open editor: saves its text and syncs. Called before the
  /// desktop window closes.
  Future<void> Function()? flushEditor;

  /// Called after each sync that reached the remote.
  void Function()? onSynced;

  String _folder = '';
  String _query = '';
  SyncStatus status = SyncStatus(SyncPhase.idle);
  Future<SyncResult?>? _running;

  String get folder => _folder;
  String get query => _query;
  List<String> get allFolders => _folders;

  set folder(String f) {
    _folder = f;
    notifyListeners();
  }

  set query(String q) {
    _query = q;
    notifyListeners();
  }

  /// Folders directly inside [parent].
  List<String> childFolders(String parent) => [
        for (final f in _folders)
          if (parentOf(f) == parent) f,
      ];

  List<String> get subfolders =>
      _folder == recentFolder || _query.isNotEmpty ? [] : childFolders(_folder);

  /// Notes for the current view: search results across all folders, the
  /// recent list, or the notes of the current folder sorted by title.
  List<NoteSummary> get notes {
    if (_query.trim().isNotEmpty) {
      final q = fold(_query.trim());
      return _sorted(_notes.values.where((n) => n.matches(q)));
    }
    if (_folder == recentFolder) {
      return [
        for (final p in store.recentPaths(limit: 30))
          if (_notes[p] != null) _notes[p]!,
      ];
    }
    return _sorted(_notes.values.where((n) =>
        n.folder == _folder &&
        !(n.path == todayPath && _today != null) &&
        !(n.path == projectsPath && _projects != null)));
  }

  List<NoteSummary> recent({int limit = 10}) => [
        for (final p in store.recentPaths(limit: limit))
          if (_notes[p] != null) _notes[p]!,
      ];

  NoteSummary? summary(String path) => _notes[path];

  int countUnder(String folder) =>
      _notes.keys.where((p) => isUnder(p, folder)).length;

  List<NoteSummary> _sorted(Iterable<NoteSummary> it) => it.toList()
    ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

  /// Re-read every note from disk.
  Future<void> reload() async {
    _notes.clear();
    _today = null;
    _projects = null;
    for (final p in await store.notePaths()) {
      final text = await store.readNote(p);
      if (text != null) _index(p, parseNote(text));
    }
    _folders = await store.folders();
    if (_boardGone ||
        !isVirtual(_folder) && _folder.isNotEmpty && !_folders.contains(_folder)) {
      _folder = '';
    }
    notifyListeners();
  }

  void _index(String path, Note note) {
    _notes[path] = NoteSummary(path, note);
    if (path == todayPath) _today = TodayList.of(note);
    if (path == projectsPath) _projects = ProjectsBoard.of(note);
  }

  /// The board on screen is an ordinary note again, or was deleted.
  bool get _boardGone =>
      _folder == todayFolder && _today == null || _folder == projectsFolder && _projects == null;

  Future<void> _ticks = Future.value();

  /// Tick or untick a line of the board, then sync.
  Future<void> tickToday(int index, NoteLine line) => _changeToday((note) {
        final at = _lineAt(note, index, line);
        if (at < 0) return false;
        note.lines[at] = line.copyWith(kind: line.kind == ItemKind.done ? ItemKind.todo : ItemKind.done);
        return true;
      });

  /// Move a line of the board, and what is under it, to the end of [section]
  /// (null: the priorities), then sync.
  Future<void> moveToday(int index, NoteLine line, {String? section}) => _changeToday((note) {
        final at = _lineAt(note, index, line);
        if (at < 0) return false;
        moveTodayLine(note, at, section: section);
        return true;
      });

  /// Add a line to do to the board, then sync.
  Future<void> addToday(String text, {String? section}) async {
    final line = text.trim();
    if (line.isEmpty) return;
    await _changeToday((note) {
      addTodayLine(note, line, section: section);
      return true;
    });
  }

  static int _lineAt(Note note, int index, NoteLine line) =>
      index < note.lines.length && note.lines[index] == line ? index : note.lines.indexOf(line);

  /// [change] is given the list as it is in the file now, so a list renewed by
  /// a sync in between is never overwritten. It returns false when its line is
  /// no longer there.
  Future<void> _changeToday(bool Function(Note) change) async {
    final saved = _ticks.then((_) => _rewriteToday(change));
    _ticks = saved.then((_) {}, onError: (_) {});
    if (await saved) await sync();
  }

  Future<bool> _rewriteToday(bool Function(Note) change) async {
    while (true) {
      final text = await store.readNote(todayPath);
      if (text == null) return false;
      final note = parseNote(text);
      if (!change(note)) {
        await reload();
        return false;
      }
      // False when a sync has just brought another list: look again.
      if (await store.replaceNote(todayPath, text, serializeNote(note))) {
        _index(todayPath, note);
        notifyListeners();
        return true;
      }
    }
  }

  Future<Note?> load(String path) async {
    final text = await store.readNote(path);
    if (text == null) return null;
    store.touch(path);
    await store.saveState();
    return parseNote(text);
  }

  bool _again = false;

  /// Sync now. A call made while a sync runs is not lost: one more sync
  /// follows, so a note saved mid-sync is still pushed.
  Future<SyncResult?> sync() {
    if (_running != null) {
      _again = true;
      return _running!;
    }
    return _running = () async {
      SyncResult? r;
      do {
        _again = false;
        r = await _guardedSync();
      } while (_again);
      return r;
    }()
        .whenComplete(() => _running = null);
  }

  Future<SyncResult?> _guardedSync() async {
    try {
      return await _sync();
    } catch (e) {
      status = SyncStatus(SyncPhase.error, message: 'sync failed: $e');
      notifyListeners();
      return null;
    }
  }

  Future<SyncResult?> _sync() async {
    final remote = remoteFactory();
    if (remote == null) {
      status = SyncStatus(SyncPhase.localOnly);
      notifyListeners();
      return null;
    }
    status = SyncStatus(SyncPhase.syncing);
    notifyListeners();
    final engine = SyncEngine(store, remote,
        device: device.isEmpty ? 'device' : device, remoteId: remoteId());
    final r = await engine.sync();
    await reload();
    final pending = await engine.pendingCount();
    if (r.authError) {
      status = SyncStatus(SyncPhase.authError, pending: pending, message: r.error);
    } else if (r.offline) {
      status = SyncStatus(SyncPhase.offline, pending: pending);
    } else if (r.error != null) {
      status = SyncStatus(SyncPhase.error, pending: pending, message: r.error);
    } else if (pending > 0) {
      status = SyncStatus(SyncPhase.pending, pending: pending);
    } else {
      status = SyncStatus(SyncPhase.synced,
          message: r.conflicts.isEmpty
              ? null
              : '${r.conflicts.length} conflict${r.conflicts.length > 1 ? 's' : ''}: both versions kept');
    }
    notifyListeners();
    if (!r.offline && !r.authError) onSynced?.call();
    return r;
  }

  /// Write [note] to [path] if its text changed, then optionally sync.
  ///
  /// [basedOn] is the file text the editor started from. If the file changed
  /// on disk since (a sync brought another device's version), [note] is
  /// written to a conflict copy instead, so neither version is lost. Returns
  /// the path actually written.
  Future<String> saveNote(String path, Note note,
      {bool push = true, String? basedOn}) async {
    final text = serializeNote(note);
    final onDisk = await store.readNote(path);
    var target = path;
    if (basedOn != null && onDisk != null && onDisk != basedOn && onDisk != text) {
      target = await conflictCopyPath(store, path, device.isEmpty ? 'device' : device, DateTime.now());
      notice = 'This note changed on another device. Your version is saved as a copy next to it.';
    }
    if (target != path || onDisk != text) {
      if (target != path || onDisk == null) {
        await store.writeNote(target, text);
      } else if (!await store.replaceNote(path, onDisk, text)) {
        // Changed on disk since it was read, a moment ago.
        return saveNote(path, note, push: push, basedOn: basedOn ?? onDisk);
      }
      _index(target, note);
      if (_boardGone) _folder = '';
    }
    store.touch(target);
    await store.saveState();
    notifyListeners();
    if (push) await sync();
    return target;
  }

  /// A one-off message for the user; the UI shows it and clears it.
  String? notice;

  /// Save a note that has no file yet. Returns its new path, or null when
  /// the note is empty and was discarded.
  Future<String?> saveNewNote(String folder, Note note, {bool push = true}) async {
    final hasText = note.title.trim().isNotEmpty ||
        note.lines.any((l) => l.text.trim().isNotEmpty);
    if (!hasText) return null;
    final seed = note.title.trim().isNotEmpty
        ? note.title
        : note.lines.firstWhere((l) => l.text.trim().isNotEmpty).text;
    final path = uniquePath(isVirtual(folder) ? '' : folder, seed, _notes.keys.toSet());
    return saveNote(path, note, push: push);
  }

  /// Rename a note's file after its title and/or move it to [toFolder].
  Future<String> moveNote(String from, String toFolder) async {
    final note = await load(from);
    final others = _notes.keys.where((p) => p != from).toSet();
    final to = uniquePath(toFolder, displayTitle(from, note!), others);
    if (to != from) {
      await store.move(from, to);
      await reload();
      await sync();
    }
    return to;
  }

  Future<void> deleteNote(String path) async {
    await store.delete(path);
    _notes.remove(path);
    await store.saveState();
    await reload();
    await sync();
  }

  static String cleanFolderName(String name) => name
      .trim()
      .replaceAll(RegExp(r'[/\\]'), '-')
      .replaceAll(RegExp(r'^\.+'), '')
      .trim();

  Future<String?> createFolder(String parent, String name) async {
    final clean = cleanFolderName(name);
    if (clean.isEmpty) return null;
    final path = joinPath(parent, clean);
    await store.createFolder(path);
    await reload();
    await sync();
    return path;
  }

  Future<void> moveFolder(String from, String to) async {
    await store.move(from, to);
    if (isUnder(_folder, from) || _folder == from) {
      _folder = to + _folder.substring(from.length);
    }
    await reload();
    await sync();
  }

  /// Delete a folder that holds no notes (subfolders included).
  Future<bool> deleteFolder(String folder) async {
    if (countUnder(folder) > 0) return false;
    await store.deleteFolder(folder);
    if (isUnder(_folder, folder) || _folder == folder) _folder = parentOf(folder);
    await reload();
    await sync();
    return true;
  }
}
