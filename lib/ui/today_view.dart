import 'dart:math';

import 'package:flutter/material.dart';

import '../app/controller.dart';
import '../format/note.dart';
import '../format/today_list.dart';
import '../look/look.dart';
import 'page_line.dart';
import 'parts.dart';

/// The list of the day: numbered priorities, large, and the rest beside or below.
class TodayView extends StatelessWidget {
  final AppController controller;
  final VoidCallback onEdit;

  /// Opens the last dated notebook, when there is one.
  final VoidCallback? onNotebook;
  final DateTime? notebookDate;

  /// Opens the notebook the list was made from at the page a line names.
  final void Function(int page)? onPage;

  /// Set in tests and screenshots.
  final DateTime? now;

  const TodayView(
      {super.key,
      required this.controller,
      required this.onEdit,
      this.onNotebook,
      this.notebookDate,
      this.onPage,
      this.now});

  @override
  Widget build(BuildContext context) {
    final list = controller.today;
    if (list == null) return const SizedBox.shrink();
    final narrow = context.narrow, pad = pageSide(narrow);
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth - 2 * pad >= 700;
      Widget section(TodaySection s) => _Section(
            s,
            key: ValueKey(s.title),
            size: narrow
                ? _Size.finger
                : s.title == null || !wide
                    ? _Size.large
                    : _Size.small,
            onTick: (e) => controller.tickToday(e.index, e.line),
            onMove: (e) => controller.moveToday(e.index, e.line, section: s.title == null ? laterTitle : null),
            onAdd: s.title == null || s.title == laterTitle ? (text) => controller.addToday(text, section: s.title) : null,
            onPage: onPage,
          );
      final first = section(list.priorities);
      final others = [
        for (final s in list.sections)
          if (s.entries.isNotEmpty) section(s),
      ];
      final space = narrow ? LookSpace.l : 28.0;
      return ListView(
        // On a phone the arrows stand under the signs of the title.
        padding: EdgeInsets.fromLTRB(pad, 0, narrow ? LookSpace.s : pad, 96),
        children: [
          _head(context, list),
          SizedBox(height: narrow ? LookSpace.l : 24),
          Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              // A line of the list ends where the eye still finds its arrow.
              constraints: const BoxConstraints(maxWidth: 1180),
              child: wide && others.isNotEmpty
                  ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: first),
                      const SizedBox(width: 60),
                      SizedBox(
                        width: 268,
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch, spacing: space, children: others),
                      ),
                    ])
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch, spacing: space, children: [first, ...others]),
            ),
          ),
        ],
      );
    });
  }

  Widget _head(BuildContext context, TodayList list) {
    final t = now ?? DateTime.now();
    final old = list.day.isBefore(DateTime(t.year, t.month, t.day));
    final notebook = notebookDate == null ? '' : 'Notebook of ${dayMonth(notebookDate!)}';
    return Head(
      weekdayDayMonth(list.day),
      actions: context.narrow
          ? [
              if (onNotebook != null)
                IconButton(tooltip: notebook, onPressed: onNotebook, icon: const Icon(Icons.auto_stories_outlined)),
              IconButton(tooltip: 'Edit', onPressed: onEdit, icon: const Icon(Icons.edit_outlined)),
            ]
          : [
              if (onNotebook != null) ElevatedButton(onPressed: onNotebook, child: Text(notebook)),
              ElevatedButton(onPressed: onEdit, child: const Text('Edit')),
            ],
      under: [
        if (old) Said('Made on ${dayMonth(list.made)}. No newer list yet.'),
        for (final r in list.remarks) Text(r, style: context.quiet),
      ],
    );
  }
}

/// How the lines of a section are written: the text one came to read, what stands beside it, or under a finger.
enum _Size {
  large(LookText.lead, tick: 21, gap: 14, number: 14, below: 13),
  small(LookText.item, tick: 17, gap: 12, number: 14, below: 6),
  finger(LookText.section, tick: 22, gap: 11, number: 12, below: 0);

  final double text, tick, gap, number, below;
  const _Size(this.text, {required this.tick, required this.gap, required this.number, required this.below});
}

class _Section extends StatelessWidget {
  final TodaySection section;
  final _Size size;
  final void Function(TodayEntry) onTick, onMove;

  /// Null where nothing is added by hand.
  final void Function(String text)? onAdd;
  final void Function(int page)? onPage;

  const _Section(this.section,
      {super.key, required this.size, required this.onTick, required this.onMove, this.onAdd, this.onPage});

  bool get _numbered => section.title == null;

  @override
  Widget build(BuildContext context) {
    final numbers = section.entries.where((e) => e.line.isCheckbox && e.line.indent == 0).length;
    // Two figures need more room.
    final number = _numbered ? size.number + (numbers > 9 ? 9 : 0) + size.gap : 0.0;
    // Lines without a box start under the title, unless some of the others have one.
    final boxes = section.todoCount > 0;
    var n = 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Flexible(
          child: Semantics(header: true, child: Text(section.title ?? 'Priorities', style: context.words.titleMedium)),
        ),
        const SizedBox(width: LookSpace.s),
        if (boxes) Text('${section.doneCount} of ${section.todoCount} done', style: context.words.bodySmall),
      ]),
      SizedBox(height: size == _Size.finger ? 0 : LookSpace.s),
      if (section.entries.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: LookSpace.s),
          child: Text('Nothing on the list.', style: context.words.bodyLarge!.copyWith(color: context.look.muted)),
        ),
      for (final e in section.entries)
        _line(context, e, _numbered && e.line.isCheckbox && e.line.indent == 0 ? ++n : null,
            number: number, boxes: boxes),
      if (onAdd != null)
        _AddLine(_numbered ? 'Add to today' : 'Add to ${section.title}', left: number, size: size, onAdd: onAdd!),
    ]);
  }

  Widget _line(BuildContext context, TodayEntry e, int? index, {required double number, required bool boxes}) {
    final look = context.look, kind = e.line.kind, done = kind == ItemKind.done;
    final style = context.words.titleLarge!.copyWith(
      fontSize: size.text,
      height: 1.35,
      color: done ? look.muted : null,
      decoration: done ? TextDecoration.lineThrough : null,
      decorationColor: look.muted,
      decorationThickness: 1.5,
    );
    final movable = kind == ItemKind.todo && e.line.indent == 0;
    final button = context.lookTouch ? 48.0 : LookSize.controlSmall;
    final text = MediaQuery.textScalerOf(context).scale(size.text) * style.height!;
    // What stands beside the first line is centred on it.
    final first = max(text, boxes ? button : text);
    final detail = size == _Size.finger ? context.words.bodySmall! : context.quiet;
    Widget beside(double width, Widget? child) =>
        SizedBox(width: width, height: first, child: Align(alignment: Alignment.centerLeft, child: child));
    // A link has its own space below.
    final linkLast = onPage != null && e.details.isNotEmpty && pageIn(e.details.last) != null;
    final marker = switch (kind) {
      ItemKind.plain => null,
      ItemKind.bullet => boxes ? const Dot() : null,
      _ => kind,
    };

    Widget row(bool over) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (number > 0)
            beside(
                number,
                index == null
                    ? null
                    : Text('$index', style: style.copyWith(
                        fontSize: size == _Size.finger ? LookText.item : LookText.section,
                        color: look.muted,
                        decoration: TextDecoration.none))),
          SizedBox(width: 28.0 * e.line.indent),
          if (marker != null)
            beside(
                size.tick + size.gap,
                marker is Dot
                    ? Padding(padding: EdgeInsets.only(left: size.tick / 2 - 2.5), child: marker)
                    : Tick(done, size: size.tick, mark: true, over: over)),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: (first - text) / 2),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Marked(e.line.text.trim(), done: done, style: style),
                for (final d in e.details)
                  Padding(
                    padding: EdgeInsets.only(top: size == _Size.finger ? 1 : 3),
                    child: PageLine(d, done: done, onPage: onPage, style: detail),
                  ),
                if (size == _Size.finger) SizedBox(height: e.details.isEmpty ? (first - text) / 2 : linkLast ? 0 : LookSpace.xs),
              ]),
            ),
          ),
        ]);

    return Padding(
      padding: EdgeInsets.only(bottom: boxes ? size.below : 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: e.line.isCheckbox
              ? Semantics(
                  checked: done,
                  child: Press(grow: LookSpace.s, onTap: () => onTick(e), builder: (_, over) => row(over)))
              : row(false),
        ),
        if (movable)
          IconButton(
            tooltip: _numbered ? 'Move to $laterTitle' : 'Move to today',
            onPressed: () => onMove(e),
            icon: Icon(_numbered ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                size: context.lookTouch ? null : 17),
          )
        else
          SizedBox(width: boxes ? button : 0),
      ]),
    );
  }
}

/// The last row of a section: type a line, Enter adds it.
class _AddLine extends StatefulWidget {
  final String hint;

  /// Where the boxes of the lines above start.
  final double left;
  final _Size size;
  final void Function(String text) onAdd;
  const _AddLine(this.hint, {required this.left, required this.size, required this.onAdd});

  @override
  State<_AddLine> createState() => _AddLineState();
}

class _AddLineState extends State<_AddLine> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add() {
    widget.onAdd(_text.text);
    _text.clear();
    // Ready for the next line.
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size, button = context.lookTouch ? 48.0 : LookSize.controlSmall;
    final style = context.words.titleLarge!.copyWith(fontSize: size == _Size.large ? LookText.section : size.text);
    // The plus is centred on the boxes; under a finger it goes a little past them.
    final left = widget.left + (size.tick - button) / 2;
    return Row(children: [
      SizedBox(
        width: widget.left + size.tick + size.gap,
        height: button,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(
            left: left,
            child: IconButton(
              tooltip: widget.hint,
              onPressed: _add,
              icon: Icon(Icons.add_rounded, size: size == _Size.small ? 18 : LookSize.icon),
            ),
          ),
        ]),
      ),
      Expanded(
        child: TextField(
          controller: _text,
          focusNode: _focus,
          style: style,
          textInputAction: TextInputAction.done,
          onEditingComplete: _add,
          decoration: bareField(
            hint: widget.hint,
            hintStyle: size == _Size.finger ? style : context.words.bodyMedium!.copyWith(fontSize: LookText.body),
            padding: EdgeInsets.symmetric(vertical: max(0, (button - style.fontSize! * style.height!) / 2)),
          ).copyWith(
              focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: context.look.select, width: 2))),
        ),
      ),
      SizedBox(width: context.lookTouch ? 14 : button),
    ]);
  }
}
