import 'dart:math';

import 'package:flutter/material.dart';

import '../format/projects_board.dart';
import '../format/today_list.dart';
import 'cover.dart';
import 'page_line.dart';
import 'theme.dart';

/// The map of the projects: areas as cards, groups as frames inside them, one
/// box per project. A tap on a project shows all that is known about it.
class ProjectsView extends StatefulWidget {
  final ProjectsBoard board;
  final VoidCallback onEdit;

  /// Opens the notebook the board refers to at the page a line names.
  final void Function(int page)? onPage;
  final double pad;
  const ProjectsView({super.key, required this.board, required this.onEdit, this.onPage, this.pad = 24});

  @override
  State<ProjectsView> createState() => _ProjectsViewState();
}

class _ProjectsViewState extends State<ProjectsView> {
  final _open = <String>{};

  static const _gap = 12.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return LayoutBuilder(builder: (context, box) {
      final compact = box.maxWidth < 600;
      final inset = compact ? 12.0 : 16.0;
      final width = min(box.maxWidth - 2 * widget.pad, 1180.0) - 2 * inset;
      final columns = (width / 250).floor().clamp(1, 4);
      return ListView(
        padding: EdgeInsets.fromLTRB(widget.pad, 20, widget.pad, 96),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _header(p, compact: compact),
                for (final a in widget.board.areas) ...[
                  const SizedBox(height: 16),
                  _area(p, a, columns: columns, inset: inset),
                ],
              ]),
            ),
          ),
        ],
      );
    });
  }

  Widget _header(Palette p, {required bool compact}) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Projects', style: titleText(p, size: compact ? 34 : 44, weight: 800).copyWith(height: 1.1)),
            for (final r in ['As of ${dayMonth(widget.board.made)}', ...widget.board.remarks])
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(r, style: TextStyle(fontSize: 15, color: p.muted)),
              ),
          ]),
        ),
        const SizedBox(width: 12),
        if (compact)
          IconButton(tooltip: 'Edit', onPressed: widget.onEdit, icon: Icon(Icons.edit_outlined, color: p.ink))
        else
          OutlinedButton.icon(
              onPressed: widget.onEdit, icon: const Icon(Icons.edit_outlined, size: 17), label: const Text('Edit')),
      ]);

  Widget _area(Palette p, ProjectArea area, {required int columns, required double inset}) {
    // Side by side while there is room; the last one of a row takes what is left.
    final rows = <List<(ProjectGroup, int)>>[];
    var left = 0;
    for (final g in area.groups) {
      final span = (g.projects.length / 2).ceil().clamp(1, columns);
      if (span > left) {
        rows.add([]);
        left = columns;
      }
      rows.last.add((g, span));
      left -= span;
    }
    return Material(
      color: p.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(corner),
        side: p.flat ? BorderSide(color: p.border) : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (area.title != null)
          CardBand(
            cover: Cover.loose,
            padding: const EdgeInsets.fromLTRB(18, 11, 18, 12),
            child: Text(area.title!, style: titleText(p, size: 22, color: Cover.loose.onBand(p))),
          ),
        Padding(
          padding: EdgeInsets.all(inset),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: _gap + 4, children: [
            for (final row in rows)
              Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: _gap + 4, children: [
                for (final (i, (g, span)) in row.indexed)
                  () {
                    final taken = row.fold(0, (n, e) => n + e.$2);
                    final wide = i == row.length - 1 ? span + columns - taken : span;
                    return Expanded(flex: wide, child: _group(p, g, columns: wide));
                  }(),
              ]),
          ]),
        ),
      ]),
    );
  }

  Widget _group(Palette p, ProjectGroup g, {required int columns}) {
    final boxes = Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: _gap, children: [
      for (var c = 0; c < columns; c++)
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: _gap, children: [
            for (var i = c; i < g.projects.length; i += columns) _box(p, g.projects[i]),
          ]),
        ),
    ]);
    if (g.title == null) return boxes;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
        child: Text(g.title!, style: titleText(p, size: 18)),
      ),
      boxes,
    ]);
  }

  Widget _box(Palette p, Project project) {
    final open = _open.contains(project.name);
    final more = project.details.isNotEmpty;
    final about = project.about;
    return Semantics(
      button: more,
      expanded: more ? open : null,
      child: RingInkWell(
        ring: p.ink,
        radius: BorderRadius.circular(corner),
        onTap: more ? () => setState(() => open ? _open.remove(project.name) : _open.add(project.name)) : null,
        child: Container(
          constraints: BoxConstraints(minHeight: context.touch ? 48 : 0),
          decoration: BoxDecoration(
            border: Border.all(color: p.flat ? p.ink : p.border),
            borderRadius: BorderRadius.circular(corner),
          ),
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Text.rich(marked(p, project.name),
                    style: TextStyle(fontSize: 16.5, height: 1.3, color: p.ink, fontWeight: FontWeight.w700)),
              ),
              if (more) Icon(open ? Icons.expand_less : Icons.expand_more, size: 20, color: p.muted),
            ]),
            if (about != null)
              Padding(
                padding: const EdgeInsets.only(top: 3, right: 6),
                child: Text.rich(
                  TextSpan(children: [
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 5),
                        child: Icon(
                            switch (project.state!) {
                              ProjectState.moving => Icons.trending_up,
                              ProjectState.waiting => Icons.hourglass_empty,
                              ProjectState.asleep => Icons.bedtime_outlined,
                            },
                            size: 15,
                            color: p.ink),
                      ),
                    ),
                    TextSpan(text: about[0].toUpperCase() + about.substring(1)),
                  ]),
                  style: TextStyle(fontSize: 14, height: 1.35, color: p.muted),
                ),
              ),
            if (project.next != null)
              Padding(
                padding: const EdgeInsets.only(top: 4, right: 6),
                child: PageLine('Next: ${project.next}', color: p.ink, onPage: widget.onPage),
              ),
            if (open) ...[
              Padding(padding: const EdgeInsets.fromLTRB(0, 8, 6, 5), child: Container(height: 1, color: p.rule)),
              for (final d in project.details)
                Padding(padding: const EdgeInsets.only(right: 6), child: PageLine(d, onPage: widget.onPage)),
            ],
          ]),
        ),
      ),
    );
  }
}
