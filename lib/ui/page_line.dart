import 'package:flutter/material.dart';

import 'theme.dart';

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
  final Color? color;
  final void Function(int page)? onPage;
  const PageLine(this.text, {super.key, this.done = false, this.color, this.onPage});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = TextStyle(fontSize: 14.5, height: 1.35, color: color ?? p.muted);
    final page = onPage == null ? null : pageIn(text);
    if (page == null) {
      return Padding(
          padding: const EdgeInsets.only(top: 3), child: Text.rich(marked(p, text, done: done), style: style));
    }
    return Semantics(
      button: true,
      hint: 'Opens page $page of the notebook',
      child: RingInkWell(
        ring: p.ink,
        radius: BorderRadius.circular(corner),
        onTap: () => onPage!(page),
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.only(top: context.touch ? 6 : 3, bottom: context.touch ? 14 : 0),
          child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
            Flexible(child: Text.rich(marked(p, text, done: done), style: style)),
            const SizedBox(width: 6),
            Icon(Icons.auto_stories_outlined, size: 18, color: p.ink),
          ]),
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
TextSpan marked(Palette p, String text, {bool done = false}) {
  text = text.replaceAll(_page, 'p.\u00a0');
  final style = done ? null : TextStyle(backgroundColor: p.stroke, color: p.flat ? p.ink : p.onMarker);
  TextSpan plain(String s) => TextSpan(text: s.replaceAll('★', '').trimRight());
  if (text.startsWith('★')) {
    final t = text.replaceAll('★', '').trim();
    return TextSpan(text: t, style: style, semanticsLabel: 'highlighted: $t');
  }
  final m = _starred.firstMatch(text);
  if (m == null) return plain(text);
  return TextSpan(children: [
    TextSpan(text: text.substring(0, m.start)),
    TextSpan(text: '\u00a0${m[1]}\u00a0', style: style, semanticsLabel: '${m[1]}, highlighted'),
    plain(text.substring(m.end)),
  ]);
}
