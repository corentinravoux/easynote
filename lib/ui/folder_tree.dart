import 'package:flutter/material.dart';

import '../app/controller.dart';
import '../store/paths.dart';
import 'cover.dart';
import 'theme.dart';

/// Desktop sidebar: Today, Recent, the top level, and the folder tree.
class FolderTree extends StatefulWidget {
  final AppController controller;
  final void Function(String folder) onSelect;
  final void Function(String folder) onFolderMenu;
  final VoidCallback onNewFolder;
  final Widget footer;

  /// Number of handwritten notebooks; no entry when zero.
  final int notebooks;
  final Covers covers;

  const FolderTree({
    super.key,
    required this.controller,
    required this.onSelect,
    required this.onFolderMenu,
    required this.onNewFolder,
    required this.footer,
    this.notebooks = 0,
    required this.covers,
  });

  @override
  State<FolderTree> createState() => _FolderTreeState();
}

class _FolderTreeState extends State<FolderTree> {
  final Set<String> _collapsed = {};

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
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
        rows.add(_TreeRow(
          label: basenameOf(f),
          leading: CoverSwatch(widget.covers[f], onRail: selected != f),
          depth: depth,
          selected: selected == f,
          expanded: hasKids ? open : null,
          onToggle: () => setState(() => open ? _collapsed.add(f) : _collapsed.remove(f)),
          onTap: () => widget.onSelect(f),
          onMenu: () => widget.onFolderMenu(f),
          count: c.countUnder(f),
        ));
        if (hasKids && open) addChildren(f, depth + 1);
      }
    }

    addChildren('', 0);

    return Container(
      color: p.rail,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 16, 20, 12),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.asset('assets/icon/easynote.png', width: 44, height: 44,
                  filterQuality: FilterQuality.medium),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text('easynote',
                  style: titleText(p, size: 23, color: p.onRail), overflow: TextOverflow.ellipsis),
            ),
          ]),
        ),
        if (c.today != null)
          _TreeRow(
            label: 'Today',
            icon: Icons.today_outlined,
            depth: 0,
            selected: selected == todayFolder,
            onTap: () => widget.onSelect(todayFolder),
          ),
        if (c.projects != null)
          _TreeRow(
            label: 'Projects',
            icon: Icons.account_tree_outlined,
            depth: 0,
            selected: selected == projectsFolder,
            onTap: () => widget.onSelect(projectsFolder),
          ),
        _TreeRow(
          label: 'Recent',
          icon: Icons.history,
          depth: 0,
          selected: selected == recentFolder,
          onTap: () => widget.onSelect(recentFolder),
        ),
        _TreeRow(
          label: 'Notes',
          icon: Icons.inbox_outlined,
          depth: 0,
          selected: selected == '',
          onTap: () => widget.onSelect(''),
        ),
        if (widget.notebooks > 0)
          _TreeRow(
            label: 'Notebooks',
            icon: Icons.auto_stories_outlined,
            depth: 0,
            selected: selected != null && inNotebooks(selected),
            onTap: () => widget.onSelect(onyxFolder),
            count: widget.notebooks,
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 8, 4),
          child: Row(children: [
            Text('Folders', style: TextStyle(fontSize: 13, color: p.railMuted, fontWeight: FontWeight.w700)),
            const Spacer(),
            IconButton(
              tooltip: 'New folder',
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              color: p.railMuted,
              onPressed: widget.onNewFolder,
              icon: const Icon(Icons.create_new_folder_outlined),
            ),
          ]),
        ),
        Expanded(
          child: rows.isEmpty
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                  child: Text('No folders yet.', style: TextStyle(fontSize: 13, color: p.railMuted)),
                )
              : ListView(padding: const EdgeInsets.only(bottom: 12), children: rows),
        ),
        Divider(color: p.railMuted.withValues(alpha: p.flat ? 1 : 0.25)),
        widget.footer,
      ]),
    );
  }
}

class _TreeRow extends StatelessWidget {
  final String label;
  final IconData? icon;

  /// Instead of [icon].
  final Widget? leading;
  final int depth;
  final bool selected;
  final bool? expanded;
  final VoidCallback onTap;
  final VoidCallback? onToggle;
  final VoidCallback? onMenu;
  final int? count;

  const _TreeRow({
    required this.label,
    this.icon,
    this.leading,
    required this.depth,
    required this.selected,
    required this.onTap,
    this.expanded,
    this.onToggle,
    this.onMenu,
    this.count,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final on = selected ? p.onMarker : p.onRail;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
      child: Material(
        color: selected ? p.marker : Colors.transparent,
        borderRadius: BorderRadius.circular(corner),
        child: RingInkWell(
          radius: BorderRadius.circular(corner),
          ring: selected ? p.onRail : p.marker,
          hoverColor: p.onRail.withValues(alpha: 0.09),
          onTap: onTap,
          onMenu: onMenu,
          child: Container(
            height: context.touch ? 48 : 36,
            padding: EdgeInsets.only(left: 4.0 + 16 * depth, right: 10),
            child: Row(children: [
              SizedBox(
                width: context.touch ? 40 : 24,
                child: expanded == null
                    ? null
                    : InkResponse(
                        radius: 16,
                        onTap: onToggle,
                        child: Center(
                          child: Icon(expanded! ? Icons.expand_more : Icons.chevron_right,
                              size: 19, color: selected ? on : p.railMuted),
                        ),
                      ),
              ),
              SizedBox(
                  width: 20,
                  child: Align(alignment: Alignment.centerLeft, child: leading ?? Icon(icon, size: 19, color: on))),
              const SizedBox(width: 9),
              Expanded(
                child: Text(label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      color: on,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                    )),
              ),
              if (count != null && count! > 0)
                Text('$count', style: TextStyle(fontSize: 13, color: selected ? on : p.railMuted)),
            ]),
          ),
        ),
      ),
    );
  }
}
