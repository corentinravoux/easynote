import 'package:flutter/material.dart';

import '../look/look.dart';
import 'parts.dart';

final _pageNumber = RegExp(r'\bp\.\s?(\d+)');

/// The page of the notebook that [text] names.
int? pageIn(String text) {
  final m = _pageNumber.firstMatch(text);
  return m == null ? null : int.parse(m[1]!);
}

/// A line under a task or a project. When it names a page of the notebook, a
/// tap opens it.
class PageLine extends StatelessWidget {
  final String text;
  final bool done;
  final TextStyle? style;
  final void Function(int page)? onPage;
  const PageLine(this.text, {super.key, this.done = false, this.style, this.onPage});

  @override
  Widget build(BuildContext context) {
    final page = onPage == null ? null : pageIn(text);
    final words = Marked(text, done: done, link: page != null, style: style ?? context.quiet);
    if (page == null) return words;
    return Semantics(
      button: true,
      hint: 'Opens page $page of the notebook',
      child: Press(
        grow: LookSpace.xs,
        onTap: () => onPage!(page),
        child: Container(
          alignment: Alignment.topLeft,
          constraints: BoxConstraints(minHeight: context.lookTouch ? 48 : 0),
          padding: EdgeInsets.only(bottom: context.lookTouch ? LookSpace.m : 0),
          child: words,
        ),
      ),
    );
  }
}

/// A page number stays on the line of its "p.".
final _page = RegExp(r'\bp\. (?=\d)');
final _starred = RegExp(r'\(([^()]*?)\s*★\s*\)');

/// `★` stands for the highlighter of the notebook: on a whole line, or on the
/// page number it stands beside.
class Marked extends StatelessWidget {
  final String text;
  final bool done;

  /// Show the sign of a notebook after the page that is named.
  final bool link;
  final TextStyle style;
  const Marked(this.text, {super.key, this.done = false, this.link = false, required this.style});

  @override
  Widget build(BuildContext context) {
    final look = context.look;
    final text = this.text.replaceAll(_page, 'p.\u00a0');
    final whole = text.startsWith('★');
    final m = whole ? null : _starred.firstMatch(text);
    final before = whole || m == null ? '' : text.substring(0, m.start);
    final lit = whole ? text.replaceAll('★', '').trim() : m == null ? '' : '\u00a0${m[1]}\u00a0';
    var after = whole ? '' : (m == null ? text : text.substring(m.end)).replaceAll('★', '').trimRight();
    var plain = '';
    // The page that is named, outside the highlighted words.
    if (link && _pageNumber.firstMatch(lit) == null) {
      final end = _pageNumber.firstMatch(after)?.end ?? after.length;
      (plain, after) = (after.substring(0, end), after.substring(end));
    }
    final words = Text.rich(
      TextSpan(children: [
        TextSpan(text: before),
        if (lit.isNotEmpty)
          TextSpan(
              text: lit,
              style: done ? null : TextStyle(color: look.ink),
              semanticsLabel: whole ? 'highlighted: $lit' : '${lit.trim()}, highlighted'),
        TextSpan(text: plain),
        if (link)
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Icon(Icons.auto_stories_outlined, size: 17, applyTextScaling: true, color: look.ink),
            ),
          ),
        TextSpan(text: after),
      ]),
      style: style,
    );
    if (lit.isEmpty || done) return words;
    return Highlight(
      range: TextRange(start: before.length, end: before.length + lit.length),
      color: look.highlight,
      grow: whole ? LookSpace.xs : 0,
      child: words,
    );
  }
}
