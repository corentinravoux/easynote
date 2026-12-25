import 'package:flutter/material.dart';

import '../app/controller.dart';
import '../format/note.dart';
import '../format/today_list.dart';
import 'cover.dart';
import 'theme.dart';

/// The day's board: numbered priorities on one card, the rest beside or below.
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
  final double pad;

  const TodayView({super.key, required this.controller, required this.onEdit, this.onNotebook, this.notebookDate, this.onPage, this.now, this.pad = 24});

  @override
  Widget build(BuildContext context) {
    final list = controller.today;
    if (list == null) return const SizedBox.shrink();
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 780;
      _SectionCard card(TodaySection s) => _SectionCard(
            s,
            numbered: s.title == null,
            onTick: _tick,
            onMove: (e) => controller.moveToday(e.index, e.line, section: s.title == null ? laterTitle : null),
            onAdd: s.title == null || s.title == laterTitle ? (text) => controller.addToday(text, section: s.title) : null,
            onPage: onPage,
          );
      final first = card(list.priorities);
      final others = [
        for (final s in list.sections)
          if (s.entries.isNotEmpty)
            Padding(
              key: ValueKey(s.title),
              padding: const EdgeInsets.only(bottom: 14),
              child: card(s),
            ),
      ];
      return ListView(
        padding: EdgeInsets.fromLTRB(pad, 20, pad, 96),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _header(context.palette, list, compact: box.maxWidth < 600),
                const SizedBox(height: 18),
                if (wide && others.isNotEmpty)
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(flex: 3, child: first),
                    const SizedBox(width: 14),
                    Expanded(flex: 2, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: others)),
                  ])
                else ...[
                  first,
                  const SizedBox(height: 14),
                  ...others,
                ],
              ]),
            ),
          ),
        ],
      );
    });
  }

  void _tick(TodayEntry e) => controller.tickToday(e.index, e.line);

  Widget _header(Palette p, TodayList list, {required bool compact}) {
    final t = now ?? DateTime.now();
    final old = list.day.isBefore(DateTime(t.year, t.month, t.day));
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(weekdayDayMonth(list.day),
                style: titleText(p, size: compact ? 34 : 44, weight: 800).copyWith(height: 1.1)),
          ),
          if (old)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Made on ${dayMonth(list.made)}. No newer list yet.',
                  style: TextStyle(fontSize: 15, color: p.accent, fontWeight: FontWeight.w700)),
            ),
          for (final r in list.remarks)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(r, style: TextStyle(fontSize: 15, color: p.muted)),
            ),
        ]),
      ),
      const SizedBox(width: 12),
      if (onNotebook != null)
        if (compact)
          IconButton(
              tooltip: 'Notebook of ${dayMonth(notebookDate!)}',
              onPressed: onNotebook,
              icon: Icon(Icons.auto_stories_outlined, color: p.ink))
        else
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: OutlinedButton.icon(
              onPressed: onNotebook,
              icon: const Icon(Icons.auto_stories_outlined, size: 17),
              label: Text('Notebook of ${dayMonth(notebookDate!)}'),
            ),
          ),
      if (compact)
        IconButton(tooltip: 'Edit', onPressed: onEdit, icon: Icon(Icons.edit_outlined, color: p.ink))
      else
        OutlinedButton.icon(
          onPressed: onEdit,
          icon: const Icon(Icons.edit_outlined, size: 17),
          label: const Text('Edit'),
        ),
    ]);
  }
}

class _SectionCard extends StatelessWidget {
  final TodaySection section;
  final bool numbered;
  final void Function(TodayEntry) onTick, onMove;

  /// Null where nothing is added by hand.
  final void Function(String text)? onAdd;
  final void Function(int page)? onPage;

  const _SectionCard(this.section,
      {required this.numbered, required this.onTick, required this.onMove, this.onAdd, this.onPage});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final on = Cover.loose.onBand(p);
    var n = 0;
    return Material(
      color: p.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(corner),
        side: p.flat ? BorderSide(color: p.border) : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CardBand(
          cover: Cover.loose,
          padding: const EdgeInsets.fromLTRB(18, 11, 18, 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Expanded(child: Text(section.title ?? 'Priorities', style: titleText(p, size: numbered ? 22 : 18, color: on))),
            if (section.todoCount > 0)
              Text('${section.doneCount} of ${section.todoCount} done', style: TextStyle(fontSize: 14, color: on)),
          ]),
        ),
        const SizedBox(height: 4),
        if (section.entries.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
            child: Text('Nothing on the list.', style: noteText(p, color: p.muted)),
          ),
        for (final (i, e) in section.entries.indexed) ...[
          if (i > 0) Container(height: 1, margin: const EdgeInsets.symmetric(horizontal: 18), color: p.rule),
          _row(p, e, numbered && e.line.isCheckbox && e.line.indent == 0 ? ++n : null, touch: context.touch),
        ],
        if (onAdd != null) ...[
          Container(height: 1, margin: const EdgeInsets.symmetric(horizontal: 18), color: p.rule),
          _AddLine(numbered ? 'Add to today' : 'Add to ${section.title}', left: numbered ? 54 : 18, onAdd: onAdd!),
        ] else
          const SizedBox(height: 4),
      ]),
    );
  }

  Widget _row(Palette p, TodayEntry e, int? number, {required bool touch}) {
    final done = e.line.kind == ItemKind.done;
    final size = numbered ? 17.0 : 15.0;
    var style = noteText(p, size: size).copyWith(height: 1.4);
    if (done) {
      style = style.copyWith(
          color: p.muted, decoration: TextDecoration.lineThrough, decorationColor: p.muted);
    }
    final line = size * 1.4;
    final linkLast = touch && e.details.isNotEmpty && _pageIn(e.details.last) != null;
    final movable = e.line.kind == ItemKind.todo && e.line.indent == 0;
    final row = Padding(
      padding: EdgeInsets.fromLTRB(18.0 + 20 * e.line.indent, numbered ? 12 : 8, movable ? 4 : 18,
          // A link ends with its own space, to be easier to touch.
          linkLast ? 0 : (numbered ? 12 : 8)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (number != null)
          SizedBox(
            width: 36,
            height: line,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('$number',
                  style: titleText(p, size: 28, weight: 800, color: done ? p.muted : p.ink).copyWith(height: 1)),
            ),
          ),
        if (e.line.kind != ItemKind.plain)
          SizedBox(
            width: e.line.isCheckbox ? 30 : 18,
            height: line,
            child: Align(alignment: Alignment.centerLeft, child: _marker(p, e.line.kind)),
          ),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(_marked(p, e.line.text.trim(), done), style: style),
            for (final d in e.details) _detail(p, d, done, touch: touch),
          ]),
        ),
      ]),
    );
    if (!e.line.isCheckbox) return row;
    return Semantics(
      checked: done,
      child: RingInkWell(
        ring: p.ink,
        radius: BorderRadius.circular(corner),
        onTap: () => onTick(e),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: touch ? 48 : 0),
          child: !movable
              ? Align(alignment: Alignment.centerLeft, heightFactor: 1, child: row)
              : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: row),
                  Padding(
                    padding: EdgeInsets.only(top: numbered && !touch ? 5 : 0, right: 8),
                    child: IconButton(
                      tooltip: numbered ? 'Move to $laterTitle' : 'Move to today',
                      constraints: BoxConstraints.tightFor(width: touch ? 48 : 36, height: touch ? 48 : 36),
                      padding: EdgeInsets.zero,
                      style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                      onPressed: () => onMove(e),
                      icon: Icon(numbered ? Icons.arrow_downward : Icons.arrow_upward, size: 18, color: p.muted),
                    ),
                  ),
                ]),
        ),
      ),
    );
  }

  static final _pageNumber = RegExp(r'\bp\.\s?(\d+)');

  RegExpMatch? _pageIn(String text) => onPage == null ? null : _pageNumber.firstMatch(text);

  /// Why the line is there. When it names a page of the notebook, it opens it.
  Widget _detail(Palette p, String text, bool done, {required bool touch}) {
    final style = TextStyle(fontSize: 14.5, height: 1.35, color: p.muted);
    final page = _pageIn(text);
    if (page == null) {
      return Padding(padding: const EdgeInsets.only(top: 3), child: Text.rich(_marked(p, text, done), style: style));
    }
    return Semantics(
      button: true,
      hint: 'Opens page ${page[1]} of the notebook',
      child: RingInkWell(
        ring: p.ink,
        radius: BorderRadius.circular(corner),
        onTap: () => onPage!(int.parse(page[1]!)),
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.only(top: touch ? 6 : 3, bottom: touch ? 14 : 0),
          child: Text.rich(
            TextSpan(children: [
              _marked(p, text, done),
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Icon(Icons.auto_stories_outlined, size: 16, color: p.ink),
                ),
              ),
            ]),
            style: style,
          ),
        ),
      ),
    );
  }

  Widget _marker(Palette p, ItemKind kind) => switch (kind) {
        ItemKind.bullet => Container(
            width: 5, height: 5, decoration: BoxDecoration(color: p.ink, shape: BoxShape.circle)),
        _ => Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: kind == ItemKind.done ? p.ink : Colors.transparent,
              borderRadius: BorderRadius.circular(4.5),
              border: Border.all(color: p.ink, width: 1.6),
            ),
            child: kind == ItemKind.done ? Icon(Icons.check, size: 14, color: p.card) : null,
          ),
      };

  /// A page number stays on the line of its "p.".
  static final _page = RegExp(r'\bp\. (?=\d)');
  static final _starred = RegExp(r'\(([^()]*?)\s*★\s*\)');

  /// `★` stands for the highlighter of the notebook: on a whole line, or on the
  /// page number it stands beside.
  static TextSpan _marked(Palette p, String text, bool done) {
    text = text.replaceAll(_page, 'p.\u00a0');
    final style = done ? null : TextStyle(backgroundColor: p.stroke, color: p.flat ? p.ink : p.onMarker);
    TextSpan plain(String s) => TextSpan(text: s.replaceAll('★', '').trimRight());
    if (text.startsWith('★')) {
      return TextSpan(text: text.replaceAll('★', '').trim(), style: style, semanticsLabel: 'highlighted: ${text.replaceAll('★', '').trim()}');
    }
    final m = _starred.firstMatch(text);
    if (m == null) return plain(text);
    return TextSpan(children: [
      TextSpan(text: text.substring(0, m.start)),
      TextSpan(text: '\u00a0${m[1]}\u00a0', style: style, semanticsLabel: '${m[1]}, highlighted'),
      plain(text.substring(m.end)),
    ]);
  }
}

/// The last row of a section: type a line, Enter adds it.
class _AddLine extends StatefulWidget {
  final String hint;

  /// Where the boxes of the lines above start.
  final double left;
  final void Function(String text) onAdd;
  const _AddLine(this.hint, {required this.left, required this.onAdd});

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
    final p = context.palette;
    final size = context.touch ? 48.0 : 40.0;
    return Padding(
      // The plus is centred on the boxes, 20 wide.
      padding: EdgeInsets.fromLTRB(widget.left + 10 - size / 2, 2, 18, 2),
      child: Row(children: [
        SizedBox.square(
          dimension: size,
          child: IconButton(
            tooltip: widget.hint,
            padding: EdgeInsets.zero,
            onPressed: _add,
            icon: Icon(Icons.add, size: 22, color: p.ink),
          ),
        ),
        SizedBox(width: (20 - size / 2).clamp(0, 20)),
        Expanded(
          child: TextField(
            controller: _text,
            focusNode: _focus,
            style: noteText(p, size: 15),
            textInputAction: TextInputAction.done,
            onEditingComplete: _add,
            decoration: InputDecoration(
              hintText: widget.hint,
              filled: false,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
            ),
          ),
        ),
      ]),
    );
  }
}
