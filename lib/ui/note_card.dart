import 'package:flutter/material.dart';

import '../app/controller.dart';
import '../format/note.dart';
import 'theme.dart';

/// A note: its title, then its first items.
class NoteCard extends StatefulWidget {
  final NoteSummary note;
  final VoidCallback onOpen;
  final bool showFolder;

  const NoteCard({super.key, required this.note, required this.onOpen, this.showFolder = false});

  static const _row = 25.0;

  /// Height estimate used to balance the masonry columns.
  static double estimate(NoteSummary n) =>
      66 + _row * n.previewLines.length + (n.todoCount > 0 || n.conflict ? 24 : 0);

  @override
  State<NoteCard> createState() => _NoteCardState();
}

class _NoteCardState extends State<NoteCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final n = widget.note;
    const body = TextStyle(fontFamily: notes, fontSize: 15, height: 1.3);
    return Semantics(
      button: true,
      label: n.title,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: Material(
          color: p.card,
                    shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(corner),
            side: BorderSide(color: _hover ? p.muted : p.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: RingInkWell(
            onTap: widget.onOpen,
            ring: p.ink,
            radius: BorderRadius.circular(corner),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 13, 16, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(n.title,
                      style: titleText(p, size: 17), maxLines: 3, overflow: TextOverflow.ellipsis),
                  if (widget.showFolder && n.folder.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(n.folder.replaceAll('/', ' / '), style: TextStyle(fontSize: 13, color: p.muted)),
                    ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 7, 16, 13),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final line in n.previewLines)
                    Container(
                      constraints: const BoxConstraints(minHeight: NoteCard._row),
                      padding: EdgeInsets.only(left: 16.0 * line.indent),
                      child: Row(children: [
                        _marker(p, line.kind),
                        Expanded(
                          child: Text(
                            line.kind == ItemKind.plain ? line.text.trim() : line.text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: line.kind == ItemKind.done
                                ? body.copyWith(
                                    color: p.muted, decoration: TextDecoration.lineThrough, decorationColor: p.muted)
                                : body.copyWith(color: p.ink),
                          ),
                        ),
                      ]),
                    ),
                  if (n.previewLines.isEmpty) Text('Empty note', style: body.copyWith(color: p.muted)),
                  if (n.todoCount > 0 || n.conflict)
                    Padding(
                      padding: const EdgeInsets.only(top: 7),
                      child: Row(children: [
                        if (n.conflict)
                          Text('Conflict copy',
                              style: TextStyle(fontSize: 13, color: p.accent, fontWeight: FontWeight.w700)),
                        const Spacer(),
                        if (n.todoCount > 0)
                          Text('${n.doneCount} of ${n.todoCount} done', style: TextStyle(fontSize: 13, color: p.muted)),
                      ]),
                    ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _marker(Palette p, ItemKind kind) => switch (kind) {
        ItemKind.bullet => SizedBox(
            width: 16,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(width: 5, height: 5, decoration: BoxDecoration(color: p.ink, shape: BoxShape.circle)),
            ),
          ),
        ItemKind.todo || ItemKind.done => SizedBox(
            width: 22,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: kind == ItemKind.done ? p.muted : Colors.transparent,
                  borderRadius: BorderRadius.circular(3.5),
                  border: Border.all(color: kind == ItemKind.done ? p.muted : p.ink, width: 1.5),
                ),
                child: kind == ItemKind.done ? Icon(Icons.check, size: 11, color: p.card) : null,
              ),
            ),
          ),
        ItemKind.plain => const SizedBox.shrink(),
      };
}
