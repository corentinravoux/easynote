/// The dated to-do list kept in `today.md`, read as a board.
///
/// The file stays an ordinary note:
///
///     # Today
///     - Friday 1 May 2026, list for Monday 4 May
///     - any other remark about the list
///     - [ ] what to do
///       - why
///     ## Later
///     - [ ] ...
///
/// Every line of the note is in the result, including those that do not
/// follow this layout.
library;

import 'note.dart';

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];
const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

/// `4 May`
String dayMonth(DateTime d) => '${d.day} ${_months[d.month - 1]}';

/// `Monday 4 May`
String weekdayDayMonth(DateTime d) => '${_days[d.weekday - 1]} ${dayMonth(d)}';

final _made = RegExp('(?:(?:${_days.join('|')}) )?(\\d{1,2}) (${_months.join('|')}) (\\d{4})');

/// Which of the first three lines gives the date of a board; -1 when none does.
int datedLine(Note note) => note.lines
    .take(3)
    .toList()
    .indexWhere((l) => l.kind == ItemKind.bullet && l.indent == 0 && _made.hasMatch(l.text));

/// The date in the text of [datedLine].
DateTime dateIn(String text) {
  final m = _made.firstMatch(text)!;
  return DateTime(int.parse(m[3]!), _months.indexOf(m[2]!) + 1, int.parse(m[1]!));
}

class TodayEntry {
  /// Position in [Note.lines].
  final int index;
  final NoteLine line;

  /// The bullets under the line: why it is on the list.
  final List<String> details = [];
  TodayEntry(this.index, this.line);
}

class TodaySection {
  /// Null for the priorities, which come before the first `## ` heading.
  final String? title;
  final List<TodayEntry> entries = [];
  TodaySection(this.title);

  int get todoCount => entries.where((e) => e.line.isCheckbox).length;
  int get doneCount => entries.where((e) => e.line.kind == ItemKind.done).length;
}

class TodayList {
  final DateTime made;

  /// The day the list is for; equal to [made] unless the list says otherwise.
  final DateTime day;
  final List<String> remarks;
  final TodaySection priorities;
  final List<TodaySection> sections;

  TodayList._(this.made, this.day, this.remarks, this.priorities, this.sections);

  static final _for = RegExp('^,? *list for (?:(?:${_days.join('|')}) )?(\\d{1,2}) (${_months.join('|')})(?: (\\d{4}))?');

  /// Null when [note] is not a dated list, for example a note that merely
  /// happens to be called "Today".
  static TodayList? of(Note note) {
    final at = datedLine(note);
    if (at < 0) return null;
    final text = note.lines[at].text;
    final m = _made.firstMatch(text)!;
    DateTime date(Match m, int year) => DateTime(year, _months.indexOf(m[2]!) + 1, int.parse(m[1]!));
    final made = date(m, int.parse(m[3]!));
    var day = made;
    var rest = text.substring(m.end);
    final f = _for.firstMatch(rest);
    if (f != null) {
      day = date(f, f[3] != null ? int.parse(f[3]!) : made.year);
      // A list made at the end of December for the first days of January.
      if (f[3] == null && day.isBefore(made)) day = date(f, made.year + 1);
      rest = rest.substring(f.end);
    }
    rest = (text.substring(0, m.start) + rest).replaceAll(RegExp(r'^[ ,.;:]+|[ ,;:]+$'), '');

    final remarks = [if (rest.isNotEmpty) rest];
    final priorities = TodaySection(null);
    final sections = <TodaySection>[];
    var current = priorities;
    var head = true;
    for (final (i, l) in note.lines.indexed) {
      if (i == at || l.text.trim().isEmpty && l.kind == ItemKind.plain) continue;
      if (head && l.kind == ItemKind.bullet && l.indent == 0) {
        remarks.add(l.text);
        continue;
      }
      head = false;
      if (l.kind == ItemKind.plain && l.text.startsWith('## ')) {
        sections.add(current = TodaySection(l.text.substring(3).trim()));
      } else if (l.kind == ItemKind.bullet &&
          current.entries.isNotEmpty &&
          l.indent > current.entries.last.line.indent) {
        current.entries.last.details.add(l.text);
      } else {
        current.entries.add(TodayEntry(i, l));
      }
    }
    return TodayList._(made, day, remarks, priorities, sections);
  }
}

/// The section where what can wait is kept.
const laterTitle = 'Later';

bool _heading(NoteLine l) => l.kind == ItemKind.plain && l.text.startsWith('## ');

/// The position after the last line of a section: the priorities when [section]
/// is null. The heading is written when it is missing, before the others.
int _endOf(Note note, String? section) {
  final lines = note.lines;
  var from = 0;
  if (section != null) {
    from = lines.indexWhere((l) => _heading(l) && l.text.substring(3).trim() == section) + 1;
    if (from == 0) {
      from = _endOf(note, null);
      lines.insert(from++, NoteLine(ItemKind.plain, '## $section'));
    }
  }
  var end = lines.indexWhere(_heading, from);
  if (end < 0) end = lines.length;
  while (end > from && lines[end - 1].text.trim().isEmpty) {
    end--;
  }
  return end;
}

/// Add a line to do at the end of a section.
void addTodayLine(Note note, String text, {String? section}) =>
    note.lines.insert(_endOf(note, section), NoteLine(ItemKind.todo, text));

/// Move the line at [index], with the lines under it, to the end of a section.
void moveTodayLine(Note note, int index, {String? section}) {
  final lines = note.lines;
  var end = index + 1;
  while (end < lines.length && lines[end].kind != ItemKind.plain && lines[end].indent > lines[index].indent) {
    end++;
  }
  final block = lines.sublist(index, end);
  lines.removeRange(index, end);
  lines.insertAll(_endOf(note, section), block);
}
