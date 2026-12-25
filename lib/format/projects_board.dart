/// The map of the current projects kept in `projects.md`, read as a board.
///
/// The file stays an ordinary note:
///
///     # Projects
///     - Friday 1 May 2026
///     - any other remark about the board
///     ## House
///     ### Garden
///     - Gate
///       - waiting for the painter
///       - Next: choose the colour
///       - anything else
///
/// Every line of the note is in the result, including those that do not
/// follow this layout.
library;

import 'note.dart';
import 'today_list.dart';

enum ProjectState { moving, waiting, asleep }

class Project {
  final String name;

  /// Null when nothing is known about it.
  ProjectState? state;

  /// The state as written, with what follows it: `waiting for the painter`.
  String? about;
  String? next;
  final List<String> details = [];
  Project(this.name);
}

class ProjectGroup {
  /// Null for the projects right under the heading of the area.
  final String? title;
  final List<Project> projects = [];
  ProjectGroup(this.title);
}

class ProjectArea {
  /// Null for what comes before the first heading.
  final String? title;
  final List<ProjectGroup> groups = [];
  ProjectArea(this.title);
}

class ProjectsBoard {
  final DateTime made;
  final List<String> remarks;
  final List<ProjectArea> areas;
  ProjectsBoard._(this.made, this.remarks, this.areas);

  static final _state = RegExp('^(${ProjectState.values.map((s) => s.name).join('|')})\\b', caseSensitive: false);
  static final _next = RegExp(r'^next: *', caseSensitive: false);

  /// Null when [note] has no date in its first lines or no area, for example
  /// a note that merely happens to be called "Projects".
  static ProjectsBoard? of(Note note) {
    final at = datedLine(note);
    if (at < 0 || !note.lines.any((l) => l.kind == ItemKind.plain && l.text.startsWith('## '))) return null;
    final remarks = <String>[];
    final areas = <ProjectArea>[];
    ProjectGroup? group;
    Project? project;
    void heading(String? title) {
      areas.add(ProjectArea(title));
      group = project = null;
    }

    for (final (i, l) in note.lines.indexed) {
      final text = l.text.trim();
      if (i == at || text.isEmpty) continue;
      if (l.kind == ItemKind.plain && text.startsWith('## ')) {
        heading(text.substring(3).trim());
      } else if (l.kind == ItemKind.plain && text.startsWith('### ')) {
        if (areas.isEmpty) heading(null);
        areas.last.groups.add(group = ProjectGroup(text.substring(4).trim()));
        project = null;
      } else if (areas.isEmpty && l.kind == ItemKind.bullet && l.indent == 0) {
        remarks.add(text);
      } else if (project != null && l.kind != ItemKind.plain && l.indent > 0) {
        if (project!.state == null && _state.hasMatch(text)) {
          project!
            ..state = ProjectState.values.byName(_state.firstMatch(text)![1]!.toLowerCase())
            ..about = text;
        } else if (project!.next == null && _next.hasMatch(text)) {
          project!.next = text.replaceFirst(_next, '');
        } else {
          project!.details.add(text);
        }
      } else {
        if (areas.isEmpty) heading(null);
        if (group == null) areas.last.groups.add(group = ProjectGroup(null));
        group!.projects.add(project = Project(text));
      }
    }
    return ProjectsBoard._(dateIn(note.lines[at].text), remarks, areas);
  }
}
