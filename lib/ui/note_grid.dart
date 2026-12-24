import 'dart:math';

import 'package:flutter/material.dart';

import '../app/controller.dart';
import '../store/paths.dart';
import 'cover.dart';
import 'note_card.dart';

/// Subfolders as covered books, then notes as a masonry of cards.
class NoteGrid extends StatelessWidget {
  final AppController controller;
  final List<String> folders;
  final List<NoteSummary> notes;
  final void Function(String folder) onOpenFolder;
  final void Function(String path) onOpenNote;
  final void Function(String folder)? onFolderMenu;
  final bool showFolders;
  final Widget empty;
  final Covers covers;
  final double pad;

  const NoteGrid({
    super.key,
    required this.controller,
    required this.folders,
    required this.notes,
    required this.onOpenFolder,
    required this.onOpenNote,
    required this.empty,
    required this.covers,
    required this.pad,
    this.onFolderMenu,
    this.showFolders = false,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final width = box.maxWidth - 2 * pad;
      const gap = 14.0;
      // One full-width column on phones, so previews are readable.
      final cols = width < 500 ? 1 : max(2, (width / 250).floor());
      final colWidth = (width - gap * (cols - 1)) / cols;

      final columns = List.generate(cols, (_) => <NoteSummary>[]);
      final heights = List.filled(cols, 0.0);
      for (final n in notes) {
        var k = 0;
        for (var i = 1; i < cols; i++) {
          if (heights[i] < heights[k] - 1) k = i;
        }
        columns[k].add(n);
        heights[k] += NoteCard.estimate(n) + gap;
      }

      return ListView(
        padding: EdgeInsets.fromLTRB(pad, 18, pad, 96),
        children: [
          if (folders.isNotEmpty) ...[
            FolderTiles([
              for (final f in folders)
                (
                  name: basenameOf(f),
                  about: switch (controller.countUnder(f)) { 0 => 'Empty', 1 => '1 note', final n => '$n notes' },
                  cover: covers[f],
                  onTap: () => onOpenFolder(f),
                  onMenu: onFolderMenu == null ? null : () => onFolderMenu!(f),
                ),
            ]),
            const SizedBox(height: 20),
          ],
          if (notes.isEmpty && folders.isEmpty) empty,
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < cols; i++) ...[
              if (i > 0) const SizedBox(width: gap),
              SizedBox(
                width: colWidth,
                child: Column(children: [
                  for (final n in columns[i])
                    Padding(
                      padding: const EdgeInsets.only(bottom: gap),
                      child: NoteCard(
                        key: ValueKey(n.path),
                        note: n,
                        cover: covers[n.folder],
                        showFolder: showFolders,
                        onOpen: () => onOpenNote(n.path),
                      ),
                    ),
                ]),
              ),
            ],
          ]),
        ],
      );
    });
  }
}
