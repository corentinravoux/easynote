import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../look/look.dart';

ThemeData appTheme(Look look, {bool? touch}) {
  final theme = lookTheme(look, touch: touch ?? defaultTargetPlatform == TargetPlatform.android);
  if (!look.isFlat) return theme;
  // On e-ink no veil and no shadow: they come out as dots.
  return theme.copyWith(
    dialogTheme: theme.dialogTheme.copyWith(barrierColor: Colors.transparent, elevation: 0),
    popupMenuTheme: theme.popupMenuTheme.copyWith(elevation: 0),
    snackBarTheme: theme.snackBarTheme.copyWith(elevation: 0),
  );
}

extension Parts on BuildContext {
  TextTheme get words => Theme.of(this).textTheme;
  TextStyle get quiet => words.bodyMedium!.copyWith(color: look.muted);

  /// For menus, dialogs and messages: nothing moves on e-ink.
  AnimationStyle? get motion => look.isFlat ? AnimationStyle.noAnimation : null;

  /// Phones, and the tablet held upright: tabs instead of the menu.
  bool get narrow => MediaQuery.sizeOf(this).width < 700;

  /// The text of a note, in the editor.
  TextStyle get noteText => narrow ? words.titleLarge!.copyWith(fontSize: LookText.section) : words.titleLarge!;
}

/// What a page keeps free on its sides.
double pageSide(bool narrow) => narrow ? 22 : LookSize.pageSide;

void say(BuildContext context, String message) => ScaffoldMessenger.of(context)
    .showSnackBar(SnackBar(content: Text(message)), snackBarAnimationStyle: context.motion);

class Logo extends StatelessWidget {
  const Logo({super.key});

  @override
  Widget build(BuildContext context) => Image.asset('assets/icon/easynote.png',
      width: 28, height: 28, filterQuality: FilterQuality.medium, excludeFromSemantics: true);
}

/// The arrow of a page opened over the others.
class Back extends StatelessWidget {
  final String tooltip;
  const Back({super.key, this.tooltip = 'Back'});

  @override
  Widget build(BuildContext context) => Center(
      child: IconButton(
          tooltip: tooltip,
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_rounded)));
}

/// What can be pressed: grey under the pointer, a ring for the keyboard, both [grow] past the child. As LookRow,
/// but it can hold other buttons, has a menu (right click or long press), and leaves its look to [builder].
class Press extends StatefulWidget {
  final VoidCallback? onTap;

  /// Given where the menu was asked for.
  final void Function(Offset at)? onMenu;
  final double grow;

  /// Where the user is.
  final bool on;

  /// Null: the grey under the pointer. Otherwise the child says itself that the pointer is on it.
  final Widget Function(BuildContext context, bool over)? builder;
  final Widget? child;
  const Press({super.key, required this.onTap, this.onMenu, this.grow = 10, this.on = false, this.builder, this.child});

  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _over = false, _ring = false;
  Offset _at = Offset.zero;

  @override
  Widget build(BuildContext context) {
    final look = context.look, menu = widget.onMenu;
    final back = widget.on
        ? look.selected
        : _over && widget.builder == null
            ? look.hover
            : null;
    return InkWell(
      onTap: widget.onTap,
      onTapDown: menu == null ? null : (d) => _at = d.globalPosition,
      onLongPress: menu == null ? null : () => menu(_at),
      onSecondaryTapUp: menu == null ? null : (d) => menu(d.globalPosition),
      onHover: (v) => setState(() => _over = v),
      onFocusChange: (v) => setState(() => _ring = v),
      hoverColor: Colors.transparent,
      focusColor: Colors.transparent,
      highlightColor: Colors.transparent,
      splashFactory: NoSplash.splashFactory,
      child: CustomPaint(
        painter: back == null ? null : _PressPainter(back, widget.grow),
        foregroundPainter: _ring ? _PressPainter(look.select, widget.grow, ring: true) : null,
        child: widget.builder?.call(context, _over) ?? widget.child,
      ),
    );
  }
}

class _PressPainter extends CustomPainter {
  final Color color;
  final double grow;
  final bool ring;
  const _PressPainter(this.color, this.grow, {this.ring = false});

  @override
  void paint(Canvas canvas, Size size) {
    final shape =
        RRect.fromLTRBR(-grow, 0, size.width + grow, size.height, const Radius.circular(LookCorner.control));
    final paint = Paint()..color = color;
    if (ring) {
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
    }
    canvas.drawRRect(ring ? shape.deflate(1) : shape, paint);
  }

  @override
  bool shouldRepaint(_PressPainter old) => old.color != color || old.grow != grow || old.ring != ring;
}

/// A box to tick. In the list of the day, and only there, what is done takes the [mark] of the app.
class Tick extends StatelessWidget {
  final bool done, mark, over;
  final double size;
  const Tick(this.done, {super.key, required this.size, this.mark = false, this.over = false});

  @override
  Widget build(BuildContext context) {
    final look = context.look, fill = mark ? look.markFill : look.ink;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: done ? fill : null,
        borderRadius: BorderRadius.circular(size < 16 ? 3.5 : LookCorner.check),
        border: Border.all(color: done ? fill : over ? look.ink : look.muted, width: size < 16 ? 1.5 : 1.75),
      ),
      child: done
          ? CustomPaint(painter: _TickPainter(!mark ? look.ground : look.isDark || look.isFlat ? look.onAction : look.ink))
          : null,
    );
  }
}

class _TickPainter extends CustomPainter {
  final Color color;
  const _TickPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    Offset at(double x, double y) => Offset(x * size.width, y * size.height);
    canvas.drawPath(
        Path()
          ..addPolygon([at(.15, .52), at(.4, .77), at(.86, .22)], false),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.width * .13
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_TickPainter old) => old.color != color;
}

class Dot extends StatelessWidget {
  const Dot({super.key});

  @override
  Widget build(BuildContext context) =>
      Container(width: 5, height: 5, decoration: BoxDecoration(color: context.look.ink, shape: BoxShape.circle));
}

/// Something is wrong, or to be known: a sign, then what it is in words.
class Said extends StatelessWidget {
  final String text;
  final bool bad;
  final TextStyle? style;
  const Said(this.text, {super.key, this.bad = false, this.style});

  @override
  Widget build(BuildContext context) {
    final color = bad ? context.look.bad : context.look.warning;
    final style = (this.style ?? context.words.bodyMedium!).copyWith(color: color);
    final line = MediaQuery.textScalerOf(context).scale(style.fontSize!) * style.height!;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        height: line,
        child: Icon(bad ? Icons.error_outline_rounded : Icons.warning_amber_rounded,
            size: 18, applyTextScaling: true, color: color),
      ),
      const SizedBox(width: LookSpace.s),
      Flexible(child: Text(text, style: style)),
    ]);
  }
}

/// The top of a page. On a computer, all on one line, or the buttons under the title when they do not fit; on a phone,
/// the title as long as it is with the signs beside it, then the note.
class Head extends StatelessWidget {
  final String title;
  final String? note;
  final List<Widget> actions;

  /// What is said under the title.
  final List<Widget> under;
  const Head(this.title, {super.key, this.note, this.actions = const [], this.under = const []});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final narrow = context.narrow, one = !narrow && (actions.isEmpty || box.maxWidth >= 640);
        final name = Text(title, style: context.words.headlineMedium);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Semantics(
            header: true,
            child: one
                ? LookHead(title, note: note, actions: actions)
                : narrow
                    ? ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Row(children: [Expanded(child: name), ...actions]),
                      )
                    : name,
          ),
          if (!one && note != null) Text(note!, style: context.quiet),
          if (!one && !narrow)
            Padding(
              padding: const EdgeInsets.only(top: LookSpace.m),
              child: Wrap(spacing: LookSpace.s, runSpacing: LookSpace.s, children: actions),
            ),
          for (final u in under) Padding(padding: const EdgeInsets.only(top: LookSpace.xs), child: u),
        ]);
      });
}

/// The head of a page that does not scroll with it, under the way that leads there.
class PageHead extends StatelessWidget {
  final Widget? above;
  final Widget child;
  const PageHead({super.key, this.above, required this.child});

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(pageSide(context.narrow), 0, pageSide(context.narrow), context.narrow ? LookSpace.s : 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [?above, child]),
      );
}

/// Words, some of them highlighted by hand in the notebook: their background follows the lines, with round corners.
class Highlight extends SingleChildRenderObjectWidget {
  final TextRange range;
  final Color color;

  /// How far the colour goes past the words.
  final double grow;
  const Highlight({super.key, required this.range, required this.color, this.grow = 0, required Text super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderHighlight(range, color, grow);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) => (renderObject as _RenderHighlight)
    ..range = range
    ..color = color
    ..grow = grow
    ..markNeedsPaint();
}

class _RenderHighlight extends RenderProxyBox {
  TextRange range;
  Color color;
  double grow;
  _RenderHighlight(this.range, this.color, this.grow);

  @override
  void paint(PaintingContext context, Offset offset) {
    RenderObject? words = child;
    while (words is! RenderParagraph && words != null) {
      RenderObject? inside;
      words.visitChildren((c) => inside = c);
      words = inside;
    }
    if (words is RenderParagraph) {
      final paint = Paint()..color = color;
      for (final box in words.getBoxesForSelection(TextSelection(baseOffset: range.start, extentOffset: range.end))) {
        context.canvas.drawRRect(
            RRect.fromLTRBR(box.left - grow, box.top, box.right + grow, box.bottom, const Radius.circular(3))
                .shift(offset),
            paint);
      }
    }
    super.paint(context, offset);
  }
}

/// A text field that is just text on the page: no box, no padding.
InputDecoration bareField({String? hint, TextStyle? hintStyle, EdgeInsets padding = EdgeInsets.zero}) =>
    InputDecoration(
      isCollapsed: true,
      filled: false,
      constraints: const BoxConstraints(),
      hintText: hint,
      hintStyle: hintStyle,
      contentPadding: padding,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
    );
