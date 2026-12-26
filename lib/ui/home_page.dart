import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/controller.dart';
import '../onyx/onyx_branch.dart';
import '../onyx/onyx_library.dart';
import '../store/paths.dart';
import 'dialogs.dart';
import 'editor/editor_page.dart';
import 'folder_tree.dart';
import 'note_grid.dart';
import 'onyx_page.dart';
import 'projects_view.dart';
import 'sync_badge.dart';
import 'theme.dart';
import 'today_view.dart';

/// All notes: folder tree and card grid on wide screens; tabs, folders and
/// cards on narrow ones.
class HomePage extends StatefulWidget {
  final AppController controller;
  final VoidCallback onSettings;

  /// The handwritten notebooks, if any.
  final OnyxLibrary? notebooks;

  /// Today's date, set in tests and screenshots.
  final DateTime? now;

  const HomePage({super.key, required this.controller, required this.onSettings, this.notebooks, this.now});

  @override
  State<HomePage> createState() => HomePageState();
}

class HomePageState extends State<HomePage> {
  AppController get c => widget.controller;
  final _search = TextEditingController();
  final _searchFocus = FocusNode();

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  String get _targetFolder => isVirtual(c.folder) ? '' : c.folder;

  Future<void> openNote(String? path, {String? folder}) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => EditorPage(
        controller: c,
        path: path,
        folder: folder ?? _targetFolder,
        onSettings: widget.onSettings,
      ),
    ));
  }

  void _select(String folder) {
    _search.clear();
    c.query = '';
    c.folder = folder;
  }

  Future<void> _newFolder([String? parent]) async {
    final base = parent ?? _targetFolder;
    final name = await askText(
      context,
      title: base.isEmpty ? 'New folder' : 'New folder in ${basenameOf(base)}',
      action: 'Create folder',
      hint: 'e.g. lya',
    );
    if (name == null) return;
    final path = await c.createFolder(base, name);
    if (path != null) _select(path);
  }

  Future<void> _folderMenu(String folder, Offset? at) async {
    final pos = at ?? MediaQuery.sizeOf(context).center(Offset.zero);
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(pos.dx, pos.dy, pos.dx, pos.dy),
      items: const [
        PopupMenuItem(value: 'new', child: Text('New subfolder…')),
        PopupMenuItem(value: 'rename', child: Text('Rename…')),
        PopupMenuItem(value: 'move', child: Text('Move to…')),
        PopupMenuItem(value: 'delete', child: Text('Delete folder')),
      ],
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'new':
        await _newFolder(folder);
      case 'rename':
        final name = await askText(context, title: 'Rename folder', action: 'Rename', initial: basenameOf(folder));
        final clean = name == null ? '' : AppController.cleanFolderName(name);
        if (clean.isNotEmpty && clean != basenameOf(folder)) {
          await _guard(() => c.moveFolder(folder, joinPath(parentOf(folder), clean)));
        }
      case 'move':
        final dest = await pickFolder(context,
            folders: c.allFolders, current: parentOf(folder), exclude: {folder}, title: 'Move folder to');
        if (dest != null && dest != parentOf(folder)) {
          await _guard(() => c.moveFolder(folder, joinPath(dest, basenameOf(folder))));
        }
      case 'delete':
        if (c.countUnder(folder) > 0) {
          _snack('Move or delete the notes in ${basenameOf(folder)} first.');
        } else if (await confirm(context,
            title: 'Delete ${basenameOf(folder)}?', body: 'The folder is empty.', action: 'Delete folder')) {
          await c.deleteFolder(folder);
        }
    }
  }

  Future<void> _guard(Future<void> Function() f) async {
    try {
      await f();
    } on Exception {
      _snack('A folder or note with that name already exists there.');
    }
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () => _searchFocus.requestFocus(),
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): () => openNote(null),
        const SingleActivator(LogicalKeyboardKey.f5): c.sync,
      },
      child: Focus(
        autofocus: true,
        child: ListenableBuilder(
          listenable: Listenable.merge([c, widget.notebooks]),
          builder: (context, _) => LayoutBuilder(
            builder: (context, box) => box.maxWidth >= 700 ? _wide(context) : _narrow(context),
          ),
        ),
      ),
    );
  }

  Widget _badge({bool compact = false}) => SyncBadge(
        status: c.status,
        compact: compact,
        onSync: c.sync,
        onSettings: widget.onSettings,
      );

  Widget _searchField() => TextField(
        controller: _search,
        focusNode: _searchFocus,
        onChanged: (v) => c.query = v,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Search all notes',
          prefixIcon: const Icon(Icons.search, size: 20),
          suffixIcon: _search.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () {
                    _search.clear();
                    c.query = '';
                  },
                ),
        ),
      );

  Widget _wide(BuildContext context) {
    final p = context.palette;
    final body = Row(children: [
        SizedBox(
          width: 256,
          child: FolderTree(
            controller: c,
            onSelect: _select,
            onFolderMenu: (f) => _folderMenu(f, null),
            onNewFolder: _newFolder,
            notebooks: _notebooks.length,
            footer: Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
              child: Row(children: [
                Expanded(child: Align(alignment: Alignment.centerLeft, child: _badge())),
                IconButton(
                  tooltip: 'Settings',
                  icon: Icon(Icons.settings_outlined, color: p.muted),
                  onPressed: widget.onSettings,
                ),
              ]),
            ),
          ),
        ),
        VerticalDivider(width: 1, color: p.border),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
              child: Row(children: [
                Expanded(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: _searchField())),
                const SizedBox(width: 12),
                IconButton(tooltip: 'Sync now (F5)', onPressed: c.sync, icon: const Icon(Icons.sync)),
                const SizedBox(width: 4),
                FilledButton.icon(
                  onPressed: () => openNote(null),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('New note'),
                ),
              ]),
            ),
            ..._content(context, pad: 24),
          ]),
        ),
      ]);
    return Scaffold(
      body: AnnotatedRegion(
        value: overlay(p.rail),
        child: ColoredBox(
          color: p.rail,
          child: SafeArea(bottom: false, child: ColoredBox(color: p.desk, child: body)),
        ),
      ),
    );
  }

  Widget _narrow(BuildContext context) {
    final p = context.palette;
    return PopScope(
      canPop: c.folder == c.homeFolder && c.query.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (c.query.isNotEmpty) {
          _search.clear();
          c.query = '';
        } else if (c.folder.isEmpty) {
          c.folder = c.homeFolder;
        } else if (c.folder == recentFolder) {
          c.folder = '';
        } else {
          c.folder = parentOf(c.folder);
        }
      },
      child: Scaffold(
        floatingActionButton: FloatingActionButton(
          tooltip: 'New note',
          onPressed: () => openNote(null),
          child: const Icon(Icons.add),
        ),
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AnnotatedRegion(
            value: overlay(p.rail),
            child: Material(
              color: p.rail,
              child: SafeArea(
                bottom: false,
                child: Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 2, 10),
                    child: Row(children: [
                      Expanded(child: _searchField()),
                      const SizedBox(width: 4),
                      _badge(compact: true),
                      PopupMenuButton<String>(
                        tooltip: 'More',
                        icon: Icon(Icons.more_vert, color: p.ink),
                        onSelected: (v) => switch (v) {
                          'recent' => _select(recentFolder),
                          'folder' => _newFolder(),
                          'settings' => widget.onSettings(),
                          _ => null,
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'recent', child: Text('Recent notes')),
                          PopupMenuItem(value: 'folder', child: Text('New folder…')),
                          PopupMenuItem(value: 'settings', child: Text('Settings')),
                        ],
                      ),
                    ]),
                  ),
                  _tabs ? _topTabs(p) : Divider(color: p.border),
                ]),
              ),
            ),
          ),
          ..._content(context, pad: 12),
        ]),
      ),
    );
  }

  bool get _searching => c.query.trim().isNotEmpty;

  List<OnyxEntry> get _notebooks => widget.notebooks?.entries ?? const [];

  /// On narrow screens there is no tree: Today, Notes and Notebooks are tabs.
  bool get _tabs =>
      !_searching &&
      (c.today != null || c.projects != null || _notebooks.isNotEmpty) &&
      (c.folder == todayFolder || c.folder == projectsFolder || c.folder == onyxFolder || c.folder.isEmpty);

  /// Opens the dated notebook that a board made on [day] refers to.
  void Function(int page)? _pageOpener(DateTime? day) {
    final source = widget.notebooks?.latestDatedUntil(day);
    return source == null ? null : (page) => openNotebook(context, widget.notebooks!, source, page: page);
  }

  List<Widget> _content(BuildContext context, {required double pad}) {
    if (c.folder == projectsFolder && !_searching) {
      return [
        Expanded(
          child: ProjectsView(
            board: c.projects!,
            pad: pad,
            onEdit: () => openNote(projectsPath),
            onPage: _pageOpener(c.projects!.made),
          ),
        ),
      ];
    }
    if (c.folder == todayFolder && !_searching) {
      final last = widget.notebooks?.latestDated;
      return [
        Expanded(
          child: TodayView(
            controller: c,
            now: widget.now,
            pad: pad,
            onEdit: () => openNote(todayPath),
            notebookDate: last == null ? null : dateInName(last.path),
            onNotebook: last == null ? null : () => openNotebook(context, widget.notebooks!, last),
            onPage: _pageOpener(c.today?.made),
          ),
        ),
      ];
    }
    if (inNotebooks(c.folder) && !_searching) {
      return [
        if (!_tabs || pad >= 24) _heading(context.palette, pad: pad),
        Expanded(
          child: _notebooks.isEmpty
              ? Center(child: Text('No notebooks yet.', style: noteText(context.palette, color: context.palette.muted)))
              : OnyxView(
                  library: widget.notebooks!,
                  folder: c.folder == onyxFolder ? '' : c.folder.substring(onyxFolder.length + 1),
                  onOpenFolder: (f) => _select(joinPath(onyxFolder, f)),
                  pad: pad,
                ),
        ),
      ];
    }
    return [
      // The Notes tab already says where we are.
      if (!_tabs || pad >= 24) _heading(context.palette, pad: pad),
      Expanded(child: _grid(context, pad)),
    ];
  }

  Widget _topTabs(Palette p) {
    Widget tab(String label, String folder) {
      final on = c.folder == folder;
      return Expanded(
        child: Semantics(
          selected: on,
          button: true,
          child: InkWell(
            onTap: () => _select(folder),
            child: Container(
              height: 48,
              alignment: Alignment.center,
              foregroundDecoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: on ? p.ink : p.border, width: on ? (p.flat ? 4 : 2.5) : 1)),
              ),
              child: Text(label,
                  style: TextStyle(
                    fontSize: 16,
                    color: on ? p.ink : p.muted,
                    fontWeight: on ? FontWeight.w700 : FontWeight.w400,
                  )),
            ),
          ),
        ),
      );
    }

    return Row(children: [
      if (c.today != null) tab('Today', todayFolder),
      if (c.projects != null) tab('Projects', projectsFolder),
      tab('Notes', ''),
      if (_notebooks.isNotEmpty) tab('Notebooks', onyxFolder),
    ]);
  }

  /// The current folder's name, under the folders above it.
  Widget _heading(Palette p, {required double pad}) {
    final crumbs = <(String, String)>[];
    String title;
    String? sub;
    if (c.query.trim().isNotEmpty) {
      title = 'Search';
      final n = c.notes.length;
      sub = n == 0 ? 'No matches' : '$n match${n > 1 ? 'es' : ''}';
    } else if (c.folder == recentFolder) {
      title = 'Recent';
      sub = 'Opened on this device';
    } else if (c.folder == onyxFolder) {
      title = 'Notebooks';
      sub = 'Handwritten on the tablet';
    } else if (c.folder.isEmpty) {
      title = 'Notes';
    } else {
      // The first part of a notebook folder is the virtual one.
      final parts = c.folder.split('/');
      final books = inNotebooks(c.folder);
      crumbs.add(books ? ('Notebooks', onyxFolder) : ('Notes', ''));
      for (var i = books ? 1 : 0; i < parts.length - 1; i++) {
        crumbs.add((parts[i], parts.sublist(0, i + 1).join('/')));
      }
      title = parts.last;
    }
    if (crumbs.isEmpty) {
      return Padding(
        padding: EdgeInsets.fromLTRB(pad, 10, pad, 0),
        child: Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 14, children: [
          Text(title, style: titleText(p, size: pad < 24 ? 28 : 32)),
          if (sub != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(sub, style: TextStyle(fontSize: 15, color: p.muted)),
            ),
        ]),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(pad - 4, context.touch ? 0 : 4, pad, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          for (final (label, path) in crumbs) ...[
            InkWell(
              onTap: () => _select(path),
              borderRadius: BorderRadius.circular(corner),
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: context.touch ? 14 : 5, horizontal: 4),
                child: Text(label,
                    style: TextStyle(
                        fontSize: 14.5,
                        color: p.muted,
                        decoration: TextDecoration.underline,
                        decorationColor: p.muted)),
              ),
            ),
            Text('/', style: TextStyle(fontSize: 14.5, color: p.muted)),
          ],
        ]),
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Text(title, style: titleText(p, size: pad < 24 ? 28 : 32)),
        ),
      ]),
    );
  }

  Widget _grid(BuildContext context, double pad) {
    final p = context.palette;
    final searching = c.query.trim().isNotEmpty;
    final String emptyText;
    if (searching) {
      emptyText = 'Nothing matches “${c.query.trim()}”.';
    } else if (c.folder == recentFolder) {
      emptyText = 'Notes you open on this device appear here.';
    } else {
      emptyText = 'No notes here yet. Press + to start one.';
    }
    return NoteGrid(
      controller: c,
      pad: pad,
      folders: c.subfolders,
      notes: c.notes,
      showFolders: searching || c.folder == recentFolder,
      onOpenFolder: _select,
      onOpenNote: (path) => openNote(path),
      onFolderMenu: (f) => _folderMenu(f, null),
      empty: Padding(
        padding: const EdgeInsets.only(top: 40),
        child: Text(emptyText, style: noteText(p, size: 16, color: p.muted)),
      ),
    );
  }
}
