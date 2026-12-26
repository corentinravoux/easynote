import 'package:flutter/material.dart';

import '../look/look.dart';
import 'parts.dart';

/// Folders, one after the other under the title of the page.
class FolderTiles extends StatelessWidget {
  final List<({String name, String about, VoidCallback onTap, void Function(Offset at)? onMenu})> folders;
  const FolderTiles(this.folders, {super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => Wrap(spacing: LookSpace.xxl, children: [
          for (final f in folders)
            Semantics(
              button: true,
              child: Press(
                onTap: f.onTap,
                onMenu: f.onMenu,
                child: ConstrainedBox(
                  constraints:
                      BoxConstraints(maxWidth: box.maxWidth, minHeight: context.lookTouch ? 48 : LookSize.menuRow),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.folder_outlined),
                    const SizedBox(width: LookSpace.s),
                    Flexible(
                        child: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.words.bodyLarge)),
                    const SizedBox(width: LookSpace.s),
                    Text(f.about, style: context.words.bodySmall),
                  ]),
                ),
              ),
            ),
        ]),
      );
}
