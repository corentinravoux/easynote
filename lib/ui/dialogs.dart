import 'package:flutter/material.dart';

import '../look/look.dart';
import '../store/paths.dart';
import 'parts.dart';

Future<String?> askText(
  BuildContext context, {
  required String title,
  required String action,
  String initial = '',
  String? hint,
}) {
  final ctrl = TextEditingController(text: initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
  return showDialog<String>(
    context: context,
    animationStyle: context.motion,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 360,
        child: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(hintText: hint),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
      ),
      actions: [
        ElevatedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: Text(action)),
      ],
    ),
  );
}

/// Before something is deleted.
Future<bool> confirmDelete(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    animationStyle: context.motion,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 360), child: Text(body)),
      actions: [
        ElevatedButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action, style: TextStyle(color: ctx.look.bad))),
      ],
    ),
  );
  return ok ?? false;
}

/// Pick a destination folder. Returns '' for the top level, null on cancel.
Future<String?> pickFolder(
  BuildContext context, {
  required List<String> folders,
  required String current,
  String title = 'Move to folder',
  Set<String> exclude = const {},
}) {
  final options = ['', ...folders.where((f) => !exclude.any((x) => f == x || isUnder(f, x)))];
  return showDialog<String>(
    context: context,
    animationStyle: context.motion,
    builder: (ctx) {
      final row = ctx.lookTouch ? 48.0 : LookSize.menuRow;
      return SimpleDialog(
        title: Text(title),
        contentPadding: const EdgeInsets.fromLTRB(LookSpace.m, LookSpace.m, LookSpace.m, LookSpace.l),
        children: [
          SizedBox(
            width: 360,
            height: (options.length * row).clamp(row, 420),
            child: ListView(children: [
              for (final f in options)
                Semantics(
                  selected: f == current,
                  child: Press(
                    grow: 0,
                    on: f == current,
                    onTap: () => Navigator.pop(ctx, f),
                    child: Container(
                      height: row,
                      alignment: Alignment.centerLeft,
                      padding: EdgeInsets.only(
                          left: LookSpace.m + 16.0 * (f.isEmpty ? 0 : f.split('/').length - 1), right: LookSpace.m),
                      child: Text(f.isEmpty ? 'Notes (top level)' : basenameOf(f),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ctx.words.bodyLarge!.copyWith(
                              color: f == current ? ctx.look.onSelected : null,
                              fontWeight: f == current ? LookWeight.strong : null)),
                    ),
                  ),
                ),
            ]),
          ),
        ],
      );
    },
  );
}
