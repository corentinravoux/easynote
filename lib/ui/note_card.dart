import 'package:flutter/material.dart';

import '../app/controller.dart';
import '../format/note.dart';
import '../look/look.dart';
import 'parts.dart';

/// A note: its title, then its first items.
class NoteCard extends StatelessWidget {
  final NoteSummary note;
  final VoidCallback onOpen;
  final bool showFolder;

  const NoteCard({super.key, required this.note, required this.onOpen, this.showFolder = false});

  static const _row = 25.0;

  /// Height estimate used to balance the masonry columns.
  static double estimate(NoteSummary n) =>
      66 + _row * n.previewLines.length + (n.todoCount > 0 || n.conflict ? 24 : 0);

  @override
  Widget build(BuildContext context) {
    final look = context.look, n = note, body = context.words.bodyMedium!;
    return Semantics(
      button: true,
      label: n.title,
      child: Press(
        grow: 0,
        onTap: onOpen,
        builder: (context, over) => Container(
          decoration: BoxDecoration(
            color: over ? look.hover : look.surface,
            borderRadius: BorderRadius.circular(LookCorner.control),
            border: look.outline.a > 0 ? Border.all(color: look.outline, width: LookSize.outline) : null,
          ),
          padding: const EdgeInsets.fromLTRB(LookSpace.l, LookSpace.m, LookSpace.l, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(n.title, style: context.words.titleMedium, maxLines: 3, overflow: TextOverflow.ellipsis),
            if (showFolder && n.folder.isNotEmpty)
              Text(n.folder.replaceAll('/', ' / '), style: context.words.bodySmall),
            const SizedBox(height: 6),
            for (final line in n.previewLines)
              Container(
                constraints: const BoxConstraints(minHeight: _row),
                padding: EdgeInsets.only(left: 16.0 * line.indent),
                child: Row(children: [
                  if (line.kind == ItemKind.bullet)
                    const SizedBox(width: 16, child: Align(alignment: Alignment.centerLeft, child: Dot())),
                  if (line.isCheckbox)
                    SizedBox(
                      width: 22,
                      child: Align(
                          alignment: Alignment.centerLeft, child: Tick(line.kind == ItemKind.done, size: 14)),
                    ),
                  Expanded(
                    child: Text(
                      line.kind == ItemKind.plain ? line.text.trim() : line.text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: line.kind == ItemKind.done
                          ? body.copyWith(
                              color: look.muted, decoration: TextDecoration.lineThrough, decorationColor: look.muted)
                          : body,
                    ),
                  ),
                ]),
              ),
            if (n.previewLines.isEmpty) Text('Empty note', style: context.quiet),
            if (n.todoCount > 0 || n.conflict)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(children: [
                  if (n.conflict) Expanded(child: Said('Conflict copy', style: context.words.bodySmall)),
                  if (n.todoCount > 0) Text('${n.doneCount} of ${n.todoCount} done', style: context.words.bodySmall),
                ]),
              ),
          ]),
        ),
      ),
    );
  }
}
