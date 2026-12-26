import 'package:flutter/material.dart';

import '../format/projects_board.dart';
import '../format/today_list.dart';
import '../look/look.dart';
import 'page_line.dart';
import 'parts.dart';

/// The map of the projects: areas, groups inside them, and a row for each
/// project. A tap on a project shows all that is known about it.
class ProjectsView extends StatefulWidget {
  final ProjectsBoard board;
  final VoidCallback onEdit;

  /// Opens the notebook the board refers to at the page a line names.
  final void Function(int page)? onPage;
  const ProjectsView({super.key, required this.board, required this.onEdit, this.onPage});

  @override
  State<ProjectsView> createState() => _ProjectsViewState();
}

class _ProjectsViewState extends State<ProjectsView> {
  final _open = <String>{};

  @override
  Widget build(BuildContext context) {
    final narrow = context.narrow, pad = pageSide(narrow), board = widget.board;
    return LayoutBuilder(builder: (context, box) {
      // Name, state and next step beside each other.
      final columns = box.maxWidth - 2 * pad >= 700;
      return ListView(
        padding: EdgeInsets.fromLTRB(pad, 0, narrow ? LookSpace.s : pad, 96),
        children: [
          Head(
            'Projects',
            note: 'As of ${dayMonth(board.made)}',
            actions: [
              if (narrow)
                IconButton(tooltip: 'Edit', onPressed: widget.onEdit, icon: const Icon(Icons.edit_outlined))
              else
                ElevatedButton(onPressed: widget.onEdit, child: const Text('Edit')),
            ],
            under: [for (final r in board.remarks) Text(r, style: context.quiet)],
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Padding(
                padding: EdgeInsets.only(right: narrow ? 14 : 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final a in board.areas) ...[
                    SizedBox(height: narrow ? LookSpace.xl : LookSpace.xxl),
                    if (a.title != null)
                      Semantics(header: true, child: Text(a.title!, style: context.words.titleLarge!.copyWith(fontWeight: LookWeight.strong))),
                    for (final g in a.groups) ...[
                      if (g.title != null)
                        Padding(
                          padding: EdgeInsets.only(top: g == a.groups.first ? 2 : LookSpace.xl),
                          child: Text(g.title!, style: context.words.bodySmall),
                        ),
                      const SizedBox(height: LookSpace.s),
                      for (final p in g.projects) _row(context, p, columns: columns),
                    ],
                  ],
                ]),
              ),
            ),
          ),
        ],
      );
    });
  }

  Widget _row(BuildContext context, Project project, {required bool columns}) {
    final look = context.look;
    final open = _open.contains(project.name), more = project.details.isNotEmpty;
    final name = Marked(project.name,
        style: context.words.bodyLarge!.copyWith(
            fontWeight: LookWeight.medium, color: project.state == ProjectState.asleep ? look.muted : null));
    final state = switch (project.about) {
      final a? => Text(a[0].toUpperCase() + a.substring(1), style: context.quiet), // onelook: ok, first letter only
      null => null,
    };
    final next = project.next == null
        ? null
        : PageLine('Next: ${project.next}', style: context.words.bodyMedium, onPage: widget.onPage);
    final details = [for (final d in project.details) PageLine(d, onPage: widget.onPage)];
    final arrow = SizedBox(
      width: LookSize.icon + LookSpace.s,
      child: more
          ? Align(
              alignment: Alignment.centerRight,
              child: Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: look.muted))
          : null,
    );
    // Letters of 15 stand on the line of those of 16.
    Widget beside(Widget? w) => Padding(padding: const EdgeInsets.only(top: 1), child: w);

    // Under a finger, a link has its own space below.
    final last = open ? project.details.last : project.next;
    final linkLast = context.lookTouch && widget.onPage != null && last != null && pageIn(last) != null;
    final side = context.lookTouch ? 12.0 : 9.0;
    return Semantics(
      button: more,
      expanded: more ? open : null,
      child: Press(
        onTap: more ? () => setState(() => open ? _open.remove(project.name) : _open.add(project.name)) : null,
        child: Container(
          constraints: BoxConstraints(minHeight: context.lookTouch ? 48 : 0),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: look.line))),
          padding: EdgeInsets.only(top: side, bottom: linkLast ? 0 : side),
          child: columns
              ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(flex: 26, child: name),
                  const SizedBox(width: LookSpace.xl),
                  Expanded(flex: 26, child: beside(state)),
                  const SizedBox(width: LookSpace.xl),
                  Expanded(
                    flex: 48,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: LookSpace.xs, children: [
                      if (next != null) beside(next),
                      if (open) ...details,
                    ]),
                  ),
                  arrow,
                ])
              : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                      name,
                      ?state,
                      ?next,
                      if (open) ...details,
                    ]),
                  ),
                  arrow,
                ]),
        ),
      ),
    );
  }
}
