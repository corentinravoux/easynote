import 'package:flutter/material.dart';

import '../app/controller.dart';
import '../format/note.dart';
import '../format/today_list.dart';
import 'theme.dart';

/// The day's board: numbered priorities on one card, the rest beside or below.
class TodayView extends StatelessWidget {
  final AppController controller;
  final VoidCallback onEdit;

  /// Opens the last dated notebook, when there is one.
  final VoidCallback? onNotebook;
  final DateTime? notebookDate;

  /// Set in tests and screenshots.
  final DateTime? now;

  const TodayView({super.key, required this.controller, required this.onEdit, this.onNotebook, this.notebookDate, this.now});

  @override
  Widget build(BuildContext context) {
    final list = controller.today;
    if (list == null) return const SizedBox.shrink();
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 780;
      final pad = box.maxWidth < 600 ? 12.0 : 24.0;
      final first = _SectionCard(list.priorities, numbered: true, onTick: _tick);
      final others = [
        for (final s in list.sections)
          if (s.entries.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _SectionCard(s, onTick: _tick),
            ),
      ];
      return ListView(
        padding: EdgeInsets.fromLTRB(pad, 14, pad, 96),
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
                style: titleText(p, size: compact ? 28 : 32).copyWith(height: 1.15)),
          ),
          if (old)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Made on ${dayMonth(list.made)}. No newer list yet.',
                  style: TextStyle(fontSize: 14.5, color: p.accent, fontWeight: FontWeight.w700)),
            ),
          for (final r in list.remarks)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(r, style: TextStyle(fontSize: 14.5, color: p.muted)),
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
  final void Function(TodayEntry) onTick;

  const _SectionCard(this.section, {this.numbered = false, required this.onTick});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    var n = 0;
    return Material(
      color: p.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(3),
        side: BorderSide(color: p.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 13, 18, 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Expanded(child: Text(section.title ?? 'Priorities', style: titleText(p, size: numbered ? 20 : 17))),
            if (section.todoCount > 0)
              Text('${section.doneCount} of ${section.todoCount} done', style: TextStyle(fontSize: 13, color: p.muted)),
          ]),
        ),
        Container(height: 1.5, color: p.accent.withValues(alpha: p.flat ? 1 : 0.75)),
        const SizedBox(height: 4),
        if (section.entries.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
            child: Text('Nothing on the list.', style: noteText(p, color: p.muted)),
          ),
        for (final (i, e) in section.entries.indexed) ...[
          if (i > 0) Container(height: 1, margin: const EdgeInsets.symmetric(horizontal: 18), color: p.rule),
          _row(p, e, numbered && e.line.isCheckbox && e.line.indent == 0 ? ++n : null),
        ],
        const SizedBox(height: 4),
      ]),
    );
  }

  Widget _row(Palette p, TodayEntry e, int? number) {
    final done = e.line.kind == ItemKind.done;
    final size = numbered ? 17.0 : 15.0;
    var style = noteText(p, size: size).copyWith(height: 1.4);
    if (done) {
      style = style.copyWith(
          color: p.muted, decoration: TextDecoration.lineThrough, decorationColor: p.muted);
    }
    final line = size * 1.4;
    final row = Padding(
      padding: EdgeInsets.fromLTRB(18.0 + 20 * e.line.indent, numbered ? 12 : 8, 18, numbered ? 12 : 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (number != null)
          SizedBox(
            width: 30,
            height: line,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('$number', style: titleText(p, size: 21).copyWith(height: 1, color: done ? p.muted : p.accent)),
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
            Text.rich(_withStars(p, e.line.text.trim()), style: style),
            for (final d in e.details)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text.rich(_withStars(p, d), style: TextStyle(fontSize: 14, height: 1.35, color: p.muted)),
              ),
          ]),
        ),
      ]),
    );
    if (!e.line.isCheckbox) return row;
    return Semantics(
      checked: done,
      child: InkWell(onTap: () => onTick(e), child: row),
    );
  }

  Widget _marker(Palette p, ItemKind kind) => switch (kind) {
        ItemKind.bullet => Container(
            width: 5, height: 5, decoration: BoxDecoration(color: p.ink, shape: BoxShape.circle)),
        _ => Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: kind == ItemKind.done ? p.ink : Colors.transparent,
              borderRadius: BorderRadius.circular(2.5),
              border: Border.all(color: p.ink, width: 1.6),
            ),
            child: kind == ItemKind.done ? Icon(Icons.check, size: 14, color: p.card) : null,
          ),
      };

  /// `★` marks a highlighted line; the text fonts do not have it.
  static TextSpan _withStars(Palette p, String text) {
    final parts = text.split('★');
    return TextSpan(children: [
      for (final (i, s) in parts.indexed) ...[
        if (i > 0)
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Icon(Icons.star_rounded, size: 16, color: p.accent, semanticLabel: 'highlighted'),
          ),
        if (s.isNotEmpty) TextSpan(text: s),
      ],
    ]);
  }
}
