import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/controller.dart';
import '../look/look.dart';
import '../onyx/onyx_branch.dart';
import '../onyx/onyx_library.dart';
import '../store/paths.dart';
import 'dialogs.dart';
import 'editor/editor_page.dart';
import 'folder_tree.dart';
import 'note_grid.dart';
import 'onyx_page.dart';
import 'parts.dart';
import 'projects_view.dart';
import 'sync_badge.dart';
import 'today_view.dart';

/// Every page, beside the menu on wide screens, under tabs on narrow ones.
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

  /// The search field is open, on a phone.
  bool _finding = false;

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
    _closeSearch();
    c.folder = folder;
  }

  void _find() {
    if (context.narrow && !_finding) setState(() => _finding = true);
    // Once the field is there.
    WidgetsBinding.instance.addPostFrameCallback((_) => _searchFocus.requestFocus());
  }

  void _closeSearch() {
    _finding = false;
    _search.clear();
    c.query = '';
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

  Future<void> _folderMenu(String folder, Offset pos) async {
    final choice = await showMenu<String>(
      context: context,
      popUpAnimationStyle: context.motion,
      position: RelativeRect.fromLTRB(pos.dx, pos.dy, pos.dx, pos.dy),
      items: [
        const PopupMenuItem(value: 'new', child: Text('New subfolder…')),
        const PopupMenuItem(value: 'rename', child: Text('Rename…')),
        const PopupMenuItem(value: 'move', child: Text('Move to…')),
        PopupMenuItem(value: 'delete', child: Text('Delete folder', style: TextStyle(color: context.look.bad))),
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
        } else if (await confirmDelete(context,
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

  void _snack(String m) => say(context, m);

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): _find,
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): () => openNote(null),
        const SingleActivator(LogicalKeyboardKey.f5): c.sync,
      },
      child: Focus(
        autofocus: true,
        child: ListenableBuilder(
          listenable: Listenable.merge([c, widget.notebooks]),
          builder: (context, _) => context.narrow ? _narrow(context) : _wide(context),
        ),
      ),
    );
  }

  Widget _searchField() => TextField(
        controller: _search,
        focusNode: _searchFocus,
        onChanged: (v) => c.query = v,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Search all notes',
          prefixIcon: const Icon(Icons.search_rounded, size: 18),
          suffixIcon: _search.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () {
                    _search.clear();
                    c.query = '';
                  },
                ),
        ),
      );

  Widget _wide(BuildContext context) => Scaffold(
        // Under the bars of Android too.
        backgroundColor: context.look.surface,
        body: SafeArea(
          bottom: false,
          child: LookApp(
            side: Container(
              // On white, nothing else parts the menu from the page.
              foregroundDecoration: context.look.isFlat
                  ? BoxDecoration(border: Border(right: BorderSide(color: context.look.line)))
                  : null,
              child: FolderTree(
                controller: c,
                onSelect: _select,
                onFolderMenu: _folderMenu,
                onNewFolder: _newFolder,
                onSettings: widget.onSettings,
                notebooks: _notebooks.length,
              ),
            ),
            page: ColoredBox(
              color: context.look.ground,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(LookSize.pageSide, LookSize.pageTop, LookSize.pageSide, 22),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Flexible(
                      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 380), child: _searchField()),
                    ),
                    const SizedBox(width: LookSpace.l),
                    FilledButton(onPressed: () => openNote(null), child: const Text('New note')),
                  ]),
                ),
                Expanded(child: _content(context)),
              ]),
            ),
          ),
        ),
      );

  void _back() {
    if (_finding || c.query.isNotEmpty) {
      setState(_closeSearch);
    } else if (c.folder.isEmpty) {
      c.folder = c.homeFolder;
    } else if (c.folder == recentFolder) {
      c.folder = '';
    } else {
      c.folder = parentOf(c.folder);
    }
  }

  Widget _narrow(BuildContext context) => PopScope(
        canPop: c.folder == c.homeFolder && c.query.isEmpty && !_finding,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _back();
        },
        child: Scaffold(
          floatingActionButton: FloatingActionButton(
            tooltip: 'New note',
            onPressed: () => openNote(null),
            child: const Icon(Icons.add_rounded, size: 26),
          ),
          body: SafeArea(
            bottom: false,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _top(context),
              if (worthSaying(c.status))
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  child: SyncBadge(status: c.status, onSync: c.sync, onSettings: widget.onSettings, full: true),
                ),
              Expanded(child: _content(context)),
            ]),
          ),
        ),
      );

  /// The top of a narrow screen: the search, or where one is, then the signs.
  Widget _top(BuildContext context) {
    final back = IconButton(tooltip: 'Back', onPressed: _back, icon: const Icon(Icons.arrow_back_rounded));
    if (_finding || c.query.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(LookSpace.xs, LookSpace.s, 22, LookSpace.s),
        child: Row(children: [back, const SizedBox(width: LookSpace.xs), Expanded(child: _searchField())]),
      );
    }
    final signs = [
      IconButton(tooltip: 'Search', onPressed: _find, icon: const Icon(Icons.search_rounded)),
      PopupMenuButton<String>(
        tooltip: 'More',
        padding: EdgeInsets.zero,
        popUpAnimationStyle: context.motion,
        icon: const Icon(Icons.more_vert_rounded),
        onSelected: (v) => switch (v) {
          'recent' => _select(recentFolder),
          'folder' => _newFolder(),
          'sync' => needsSettings(c.status) ? widget.onSettings() : c.sync(),
          'settings' => widget.onSettings(),
          _ => null,
        },
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'recent', child: Text('Recent notes')),
          const PopupMenuItem(value: 'folder', child: Text('New folder…')),
          const PopupMenuItem(value: 'settings', child: Text('Settings')),
          PopupMenuItem(
            value: 'sync',
            height: 60,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Sync now'),
              Text(syncWords(c.status, still: context.look.isFlat),
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: context.words.bodySmall),
            ]),
          ),
        ],
      ),
      const SizedBox(width: LookSpace.s),
    ];
    Widget line(List<Widget> children) => Padding(
        padding: const EdgeInsets.only(top: LookSpace.s), child: Row(children: [...children, ...signs]));

    final brand = [
      const SizedBox(width: 22),
      const Logo(),
      const SizedBox(width: 10),
      Expanded(
          child: Text('easynote',
            overflow: TextOverflow.ellipsis,
            style: context.words.bodyLarge!.copyWith(fontWeight: LookWeight.strong))),
    ];
    if (!_tabs) {
      final top = c.folder == c.homeFolder;
      return line([
        if (top) ...brand else ...[
          const SizedBox(width: LookSpace.xs),
          back,
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: SingleChildScrollView(scrollDirection: Axis.horizontal, reverse: true, child: _crumbs(context)),
            ),
          ),
        ],
      ]);
    }
    final pages = [
      if (c.today != null) ('Today', todayFolder),
      if (c.projects != null) ('Projects', projectsFolder),
      ('Notes', ''),
      if (_notebooks.isNotEmpty) ('Notebooks', onyxFolder),
    ];
    final tabs = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: LookSpace.m),
      child: Row(children: [
        for (final (label, folder) in pages) _tab(context, label, on: c.folder == folder, () => _select(folder)),
      ]),
    );
    // The four of them stand beside the signs on the tablet only.
    final letters = MediaQuery.textScalerOf(context).scale(1) * pages.fold(0, (n, t) => n + t.$1.length);
    if (letters * 8.8 + pages.length * 22 + 130 <= MediaQuery.sizeOf(context).width) return line([Expanded(child: tabs)]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      line(brand),
      tabs,
    ]);
  }

  /// As LookTabs under a finger, with the grey of the chosen one lower than what can be touched.
  Widget _tab(BuildContext context, String label, VoidCallback onTap, {required bool on}) => Semantics(
        selected: on,
        button: true,
        child: Press(
          grow: 0,
          onTap: onTap,
          builder: (context, _) => Container(
            height: 48,
            alignment: Alignment.center,
            child: Container(
              height: LookSize.menuRow,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                  color: on ? context.look.selected : null, borderRadius: BorderRadius.circular(LookCorner.control)),
              child: Text(label,
                  style: context.words.bodyLarge!.copyWith(
                      fontSize: LookText.section,
                      height: 1.2,
                      color: on ? context.look.onSelected : null,
                      fontWeight: on ? LookWeight.strong : null)),
            ),
          ),
        ),
      );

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

  Widget _content(BuildContext context) {
    if (c.folder == projectsFolder && !_searching) {
      return ProjectsView(
        board: c.projects!,
        onEdit: () => openNote(projectsPath),
        onPage: _pageOpener(c.projects!.made),
      );
    }
    if (c.folder == todayFolder && !_searching) {
      final last = widget.notebooks?.latestDated;
      return TodayView(
        controller: c,
        now: widget.now,
        onEdit: () => openNote(todayPath),
        notebookDate: last == null ? null : dateInName(last.path),
        onNotebook: last == null ? null : () => openNotebook(context, widget.notebooks!, last),
        onPage: _pageOpener(c.today?.made),
      );
    }
    if (inNotebooks(c.folder) && !_searching) {
      if (_notebooks.isEmpty) {
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: pageSide(context.narrow)),
          child: const Align(
            alignment: Alignment.topLeft,
            child: LookEmpty('No notebooks yet.',
                text: 'Those sent by a tablet appear here, in the same folders as on the tablet.'),
          ),
        );
      }
      return OnyxView(
        library: widget.notebooks!,
        folder: c.folder == onyxFolder ? '' : c.folder.substring(onyxFolder.length + 1),
        above: context.narrow ? null : _crumbs(context),
        onOpenFolder: (f) => _select(joinPath(onyxFolder, f)),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // The Notes tab already says where we are.
      if (!(context.narrow && _tabs)) _heading(context),
      Expanded(child: _grid(context)),
    ]);
  }

  /// The folders above the current one, each a link.
  Widget? _crumbs(BuildContext context) {
    if (_searching || c.folder.isEmpty || isVirtual(c.folder) && !isUnder(c.folder, onyxFolder)) return null;
    // The first part of a notebook folder is the virtual one.
    final parts = c.folder.split('/'), books = inNotebooks(c.folder);
    final crumbs = [
      books ? ('Notebooks', onyxFolder) : ('Notes', ''),
      for (var i = books ? 1 : 0; i < parts.length - 1; i++) (parts[i], parts.sublist(0, i + 1).join('/')),
    ];
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (final (label, path) in crumbs) ...[
        SizedBox(
          height: context.lookTouch ? 48 : null,
          child: TextButton(onPressed: () => _select(path), child: Text(label)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text('/', style: context.quiet),
        ),
      ],
    ]);
  }

  /// The name of the current folder, under the folders above it.
  Widget _heading(BuildContext context) {
    final String title;
    String? note;
    if (_searching) {
      final n = c.notes.length;
      title = 'Search';
      note = n == 0 ? 'No matches' : '$n match${n > 1 ? 'es' : ''}';
    } else if (c.folder == recentFolder) {
      title = 'Recent';
      note = 'Opened on this device';
    } else {
      title = c.folder.isEmpty ? 'Notes' : basenameOf(c.folder);
    }
    return PageHead(above: context.narrow ? null : _crumbs(context), child: Head(title, note: note));
  }

  Widget _grid(BuildContext context) => NoteGrid(
        controller: c,
        folders: c.subfolders,
        notes: c.notes,
        showFolders: _searching || c.folder == recentFolder,
        onOpenFolder: _select,
        onOpenNote: (path) => openNote(path),
        onFolderMenu: _folderMenu,
        empty: _searching
            ? LookEmpty('Nothing found', text: 'Nothing matches “${c.query.trim()}”.')
            : c.folder == recentFolder
                ? const LookEmpty('Nothing opened yet', text: 'Notes you open on this device appear here.')
                : LookEmpty('No notes here yet',
                    text: context.narrow ? 'Press + to start one.' : 'Press New note to start one.'),
      );
}
