import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../format/note.dart';
import '../../look/look.dart';
import '../parts.dart';

/// Keys the editor handles itself instead of the text field.
class RowKeys {
  final VoidCallback onEnter;
  final VoidCallback onBackspaceAtStart;
  final VoidCallback onIndent;
  final VoidCallback onOutdent;
  final VoidCallback onToggleCheckbox;
  final VoidCallback onUp;
  final VoidCallback onDown;

  const RowKeys({
    required this.onEnter,
    required this.onBackspaceAtStart,
    required this.onIndent,
    required this.onOutdent,
    required this.onToggleCheckbox,
    required this.onUp,
    required this.onDown,
  });
}

/// One item of the editor: indent, marker (bullet or checkbox), text.
class ItemRow extends StatelessWidget {
  final NoteLine line;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final ValueChanged<bool> onChecked;
  final RowKeys keys;

  const ItemRow({
    super.key,
    required this.line,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onChecked,
    required this.keys,
  });

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final sel = controller.selection;
    if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter) {
      if (shift) return KeyEventResult.ignored;
      ctrl ? keys.onToggleCheckbox() : keys.onEnter();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.tab) {
      shift ? keys.onOutdent() : keys.onIndent();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.backspace && sel.isCollapsed && sel.baseOffset == 0) {
      keys.onBackspaceAtStart();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp && !shift && _onFirstLine()) {
      keys.onUp();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowDown && !shift && _onLastLine()) {
      keys.onDown();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // Up leaves the item from its start, Down from its end, so arrows still
  // move within a long wrapped item.
  bool _onFirstLine() => controller.selection.baseOffset <= 0;
  bool _onLastLine() => controller.selection.baseOffset >= controller.text.length;

  @override
  Widget build(BuildContext context) {
    final look = context.look, touch = context.lookTouch;
    final done = line.kind == ItemKind.done;
    final style = context.noteText.copyWith(
      color: done ? look.muted : null,
      decoration: done ? TextDecoration.lineThrough : null,
      decorationColor: look.muted,
      decorationThickness: 1.5,
    );
    final height = MediaQuery.textScalerOf(context).scale(style.fontSize!) * style.height!;
    // On a touch screen the lines stand apart, a box more, so that it can be hit.
    final apart = !touch
        ? 2.0
        : line.isCheckbox
            ? (48 - height).clamp(0, 48) / 2
            : 6.0;
    return Padding(
      padding: EdgeInsets.only(left: 28.0 * line.indent),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 36,
          height: height + 2 * apart,
          child: switch (line.kind) {
            ItemKind.bullet => const Align(
                alignment: Alignment.centerLeft, child: Padding(padding: EdgeInsets.only(left: 8), child: Dot())),
            ItemKind.todo || ItemKind.done => InkBox(checked: done, onChanged: onChecked),
            ItemKind.plain => null,
          },
        ),
        Expanded(
          child: Focus(
            onKeyEvent: _onKey,
            skipTraversal: true,
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              style: style,
              maxLines: null,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.sentences,
              onEditingComplete: keys.onEnter,
              onChanged: onChanged,
              decoration: bareField(padding: EdgeInsets.symmetric(vertical: apart)),
            ),
          ),
        ),
      ]),
    );
  }
}

/// The box of a line, at the left of the room it has: all of this room can be pressed.
class InkBox extends StatelessWidget {
  final bool checked;
  final ValueChanged<bool> onChanged;
  const InkBox({super.key, required this.checked, required this.onChanged});

  @override
  Widget build(BuildContext context) => Semantics(
        checked: checked,
        button: true,
        child: Press(
          grow: LookSpace.xs,
          onTap: () => onChanged(!checked),
          builder: (_, over) =>
              Align(alignment: Alignment.centerLeft, child: Tick(checked, size: 21, over: over)),
        ),
      );
}
