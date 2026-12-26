import 'package:flutter/material.dart';

import '../app/controller.dart';
import '../look/look.dart';
import '../store/paths.dart';
import 'parts.dart';
import 'sync_badge.dart';

/// The menu of a wide window: the pages, the folders, and at the bottom the
/// settings and the state of the sync.
class FolderTree extends StatefulWidget {
  final AppController controller;
  final void Function(String folder) onSelect;
  final void Function(String folder, Offset at) onFolderMenu;
  final VoidCallback onNewFolder, onSettings;

  /// Number of handwritten notebooks; no entry when zero.
  final int notebooks;

  const FolderTree({
    super.key,
    required this.controller,
    required this.onSelect,
    required this.onFolderMenu,
    required this.onNewFolder,
    required this.onSettings,
    this.notebooks = 0,
  });

  @override
  State<FolderTree> createState() => _FolderTreeState();
}

class _FolderTreeState extends State<FolderTree> {
  final Set<String> _collapsed = {};

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final selected = c.query.isEmpty ? c.folder : null;

    // Keep the selected folder's ancestors open.
    for (var f = selected ?? ''; f.isNotEmpty; f = parentOf(f)) {
      if (f != selected) _collapsed.remove(f);
    }

    final rows = <Widget>[];
    void addChildren(String parent, int depth) {
      for (final f in c.childFolders(parent)) {
        final hasKids = c.childFolders(f).isNotEmpty;
        final open = !_collapsed.contains(f);
        rows.add(_FolderRow(
          basenameOf(f),
          depth: depth,
          on: selected == f,
          open: hasKids ? open : null,
          onFold: () => setState(() => open ? _collapsed.add(f) : _collapsed.remove(f)),
          onTap: () => widget.onSelect(f),
          onMenu: (at) => widget.onFolderMenu(f, at),
          count: c.countUnder(f),
        ));
        if (hasKids && open) addChildren(f, depth + 1);
      }
    }

    addChildren('', 0);

    Widget page(String label, String folder, {bool? on, int? count}) =>
        LookMenu(label, on: on ?? selected == folder, count: count, onTap: () => widget.onSelect(folder));

    return LookSide(
      logo: const Logo(),
      name: 'easynote',
      last: [
        const SizedBox(height: LookSpace.s),
        LookMenu('Settings', onTap: widget.onSettings),
        Padding(
          padding: const EdgeInsets.fromLTRB(LookSpace.m, 2, LookSpace.xs, 0),
          child: Row(children: [
            Expanded(child: SyncBadge(status: c.status, onSync: c.sync, onSettings: widget.onSettings)),
            const SizedBox(width: LookSpace.s),
            IconButton(tooltip: 'Sync now (F5)', onPressed: c.sync, icon: const Icon(Icons.sync_rounded, size: 18)),
          ]),
        ),
      ],
      children: [
        if (c.today != null) page('Today', todayFolder),
        page('Recent', recentFolder),
        page('Notes', ''),
        if (c.projects != null) page('Projects', projectsFolder),
        if (widget.notebooks > 0)
          page('Notebooks', onyxFolder, on: selected != null && inNotebooks(selected), count: widget.notebooks),
        LookGroup('Folders',
            end: IconButton(
                tooltip: 'New folder', onPressed: widget.onNewFolder, icon: const Icon(Icons.add_rounded, size: 18))),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(LookSpace.m, LookSpace.xs, LookSpace.m, 0),
            child: Text('No folders yet.', style: context.words.bodySmall),
          ),
        ...rows,
      ],
    );
  }
}

/// As LookMenu, at any depth, with a sign that folds what is inside and a menu of its own.
class _FolderRow extends StatelessWidget {
  final String label;
  final int depth, count;
  final bool on;

  /// Null when nothing is inside.
  final bool? open;
  final VoidCallback onTap, onFold;
  final void Function(Offset at) onMenu;

  const _FolderRow(
    this.label, {
    required this.depth,
    required this.count,
    required this.on,
    required this.open,
    required this.onTap,
    required this.onFold,
    required this.onMenu,
  });

  @override
  Widget build(BuildContext context) {
    final look = context.look, color = on ? look.onSelected : null;
    return Semantics(
      selected: on,
      child: Press(
        grow: 0,
        on: on,
        onTap: onTap,
        onMenu: onMenu,
        child: Container(
          height: context.lookTouch ? 48 : LookSize.menuRow,
          padding: EdgeInsets.only(left: LookSpace.m + 16 * depth, right: LookSpace.m),
          child: Row(children: [
            Expanded(
              child: Row(children: [
                Flexible(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.words.bodyLarge!
                          .copyWith(color: color, fontWeight: on ? LookWeight.strong : LookWeight.normal)),
                ),
                if (open case final open?)
                  IconButton(
                    tooltip: open ? 'Fold' : 'Unfold',
                    onPressed: onFold,
                    icon: Icon(open ? Icons.expand_more_rounded : Icons.chevron_right_rounded,
                        size: 18, color: color ?? look.muted),
                  ),
              ]),
            ),
            if (count > 0) Text('$count', style: context.words.bodySmall!.copyWith(color: color)),
          ]),
        ),
      ),
    );
  }
}
