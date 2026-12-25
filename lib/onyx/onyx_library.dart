import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../store/paths.dart';
import '../sync/remote_repo.dart';
import 'onyx_branch.dart';

/// `28_4_26.pdf`: a notebook named after the day it was written.
final _dated = RegExp(r'^(\d{1,2})_(\d{1,2})_(\d{4}|\d{2})\.pdf$', caseSensitive: false);

DateTime? dateInName(String path) {
  final m = _dated.firstMatch(path.split('/').last);
  if (m == null) return null;
  final day = int.parse(m[1]!), month = int.parse(m[2]!);
  final year = int.parse(m[3]!) + (m[3]!.length == 2 ? 2000 : 0);
  final d = DateTime(year, month, day);
  return d.day == day && d.month == month ? d : null;
}

/// The notebooks as seen from any device: the list, and the PDFs already
/// opened here, which stay readable offline.
class OnyxLibrary extends ChangeNotifier {
  final Directory dir;
  OnyxBranch? Function() branch;

  OnyxLibrary(this.dir, this.branch);

  List<OnyxEntry> _entries = [];
  String? _head;
  Set<String> _here = {};

  /// Latest first.
  List<OnyxEntry> get entries => _entries;

  /// The notebooks directly inside [folder], as on the tablet.
  List<OnyxEntry> entriesIn(String folder) => [
        for (final e in _entries)
          if (parentOf(e.path) == folder) e,
      ];

  /// Folders directly inside [parent].
  List<String> foldersIn(String parent) {
    final found = <String>{};
    for (final e in _entries) {
      for (var f = parentOf(e.path); f.isNotEmpty; f = parentOf(f)) {
        if (parentOf(f) == parent) found.add(f);
      }
    }
    return found.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  int countUnder(String folder) => _entries.where((e) => isUnder(e.path, folder)).length;

  /// The notebook with the latest date in its name.
  OnyxEntry? get latestDated => latestDatedUntil(null);

  /// The same as it was on [day]: the one a list made then refers to.
  OnyxEntry? latestDatedUntil(DateTime? day) {
    OnyxEntry? best;
    for (final e in _entries) {
      final d = dateInName(e.path);
      if (d != null && (day == null || !d.isAfter(day)) && (best == null || d.isAfter(dateInName(best.path)!))) best = e;
    }
    return best;
  }

  File get _list => File('${dir.path}/list.json');
  File get _pages => File('${dir.path}/pages.json');
  Map<String, int> _read = {};
  Future<void> _saving = Future.value();

  /// The page where the reading of [e] stopped on this device. By name, so
  /// that a notebook that has grown since opens there too.
  int pageOf(OnyxEntry e) => _read[e.path] ?? 1;

  Future<void> setPage(OnyxEntry e, int page) {
    if (pageOf(e) == page) return _saving;
    _read[e.path] = page;
    return _saving = _saving.then((_) => _pages.writeAsString(jsonEncode(_read))).then((_) {}, onError: (_) {});
  }
  File _file(OnyxEntry e) => File('${dir.path}/${e.sha}.pdf');

  /// The PDF of [e] if it is on this device.
  File? local(OnyxEntry e) => _here.contains(e.sha) ? _file(e) : null;

  /// The notebooks not on this device yet.
  List<OnyxEntry> get missing => [
        for (final e in _entries)
          if (local(e) == null) e,
      ];

  /// Set while [downloadAll] runs.
  ({int done, int total})? get progress => _progress;
  ({int done, int total})? _progress;

  /// Why the last [downloadAll] ended early.
  Exception? get downloadError => _downloadError;
  Exception? _downloadError;
  bool _stop = false;

  /// Asked to stop, once the notebook under way is here.
  bool get stopping => _progress != null && _stop;

  /// Bring every notebook to this device, latest first. A later call goes on
  /// from where the last one ended.
  Future<void> downloadAll() async {
    if (_progress != null) return;
    _stop = false;
    _downloadError = null;
    var done = 0;
    try {
      for (var left = missing; left.isNotEmpty && !_stop; left = missing) {
        _progress = (done: done, total: done + left.length);
        notifyListeners();
        await open(left.first);
        done++;
      }
    } on Exception catch (e) {
      _downloadError = e;
    }
    _progress = null;
    notifyListeners();
  }

  /// End [downloadAll] after the notebook under way.
  void stopDownload() {
    _stop = true;
    notifyListeners();
  }

  /// The list of the last time, for a start without connection.
  Future<void> load() async {
    await dir.create(recursive: true);
    try {
      final j = jsonDecode(await _list.readAsString()) as Map<String, dynamic>;
      _set(j['head'] as String?, [
        for (final e in (j['files'] as Map<String, dynamic>).entries)
          OnyxEntry.fromJson(e.key, e.value as Map<String, dynamic>),
      ]);
    } on FileSystemException {
      // First start.
    } on FormatException {
      // Read again from GitHub.
    }
    try {
      _read = (jsonDecode(await _pages.readAsString()) as Map<String, dynamic>).cast<String, int>();
    } on FileSystemException {
      // Nothing read yet.
    } on FormatException {
      // Every notebook opens on its first page.
    }
    _here = {
      await for (final f in dir.list())
        if (f.path.endsWith('.pdf')) f.uri.pathSegments.last.replaceAll('.pdf', ''),
    };
    notifyListeners();
  }

  void _set(String? head, List<OnyxEntry> entries) {
    _head = head;
    _entries = entries..sort((a, b) => (dateInName(b.path) ?? b.modified).compareTo(dateInName(a.path) ?? a.modified));
  }

  /// Read the list again if the branch moved. Failures are silent: the sync
  /// badge already tells about the connection.
  Future<void> refresh() async {
    final b = branch();
    if (b == null) return;
    try {
      final head = await b.head();
      if (head == _head) return;
      // Null when the repository was deleted, to remove the notebooks everywhere.
      final entries = head == null ? <OnyxEntry>[] : await b.list(head);
      _set(head, entries);
      await _list.writeAsString(jsonEncode({'head': head, 'files': {for (final e in entries) e.path: e.toJson()}}));
      // PDFs replaced by a newer version.
      final current = {for (final e in entries) e.sha};
      for (final old in _here.difference(current)) {
        await File('${dir.path}/$old.pdf').delete();
      }
      _here = _here.intersection(current);
      notifyListeners();
    } on RemoteException {
      return;
    } on AuthException {
      return;
    }
  }

  final _opening = <String, Future<File>>{};

  /// The PDF of [e], downloaded the first time.
  Future<File> open(OnyxEntry e) async {
    if (local(e) != null) return _file(e);
    return _opening[e.sha] ??= _download(e).whenComplete(() {
      _opening.remove(e.sha);
    });
  }

  Future<File> _download(OnyxEntry e) async {
    final f = _file(e);
    final b = branch();
    if (b == null) throw const RemoteException('offline', offline: true);
    final tmp = File('${f.path}.part');
    await tmp.writeAsBytes(await b.fetch(e.sha));
    await tmp.rename(f.path);
    _here.add(e.sha);
    notifyListeners();
    return f;
  }
}
