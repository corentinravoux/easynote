import 'dart:math';

import 'package:flutter/material.dart';

import 'theme.dart';

/// A white sheet that opens when pressed.
class Tile extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onMenu;
  final Widget child;
  const Tile({super.key, required this.label, required this.onTap, this.onMenu, required this.child});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final radius = BorderRadius.circular(corner);
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: p.card,
        shape: RoundedRectangleBorder(borderRadius: radius, side: BorderSide(color: p.border)),
        clipBehavior: Clip.antiAlias,
        child: Stack(children: [
          child,
          // Above the child, so that a page does not hide it.
          Positioned.fill(
            child: Material(
              type: MaterialType.transparency,
              child: RingInkWell(
                hoverColor: p.ink.withValues(alpha: 0.05),
                ring: p.ink,
                radius: radius,
                onTap: onTap,
                onMenu: onMenu,
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Folders, side by side.
class FolderTiles extends StatelessWidget {
  final List<({String name, String about, VoidCallback onTap, VoidCallback? onMenu})> folders;
  const FolderTiles(this.folders, {super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final p = context.palette;
        const gap = 12.0;
        final cols = max(2, (box.maxWidth / 230).floor());
        final width = (box.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (final f in folders)
            SizedBox(
              width: width,
              child: Tile(
                label: '${f.name}, ${f.about}',
                onTap: f.onTap,
                onMenu: f.onMenu,
                child: ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 11, 12, 12),
                    child: Row(children: [
                      Icon(Icons.folder_outlined, size: 21, color: p.muted),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(f.name,
                              style: titleText(p, size: 16), maxLines: 1, overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 2),
                          Text(f.about,
                              style: TextStyle(fontSize: 13, height: 1.2, color: p.muted),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
        ]);
      });
}
