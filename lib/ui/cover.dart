import 'dart:math';

import 'package:flutter/material.dart';

import 'theme.dart';

enum CoverPattern { solid, diagonal, dots, bands, stripes, lattice, checks, zigzag, confetti }

/// The cover of one folder: a colour, and a pattern that says the same thing
/// where there is no colour.
@immutable
class Cover {
  final Color? _color;
  final CoverPattern pattern;
  const Cover._(this._color, this.pattern);

  /// What is in no folder.
  static const loose = Cover._(null, CoverPattern.confetti);

  static const _all = [
    Cover._(Color(0xFF2F5BD0), CoverPattern.diagonal),
    Cover._(Color(0xFFF2B705), CoverPattern.dots),
    Cover._(Color(0xFFCB323A), CoverPattern.lattice),
    Cover._(Color(0xFF1B7F53), CoverPattern.stripes),
    Cover._(Color(0xFFEA7A35), CoverPattern.checks),
    Cover._(Color(0xFF7A4FC0), CoverPattern.bands),
    Cover._(Color(0xFF127A85), CoverPattern.zigzag),
    Cover._(Color(0xFFC63F7C), CoverPattern.solid),
  ];

  /// The ground of a band with a title on it; paper on e-ink.
  Color band(Palette p) =>
      p.flat ? p.card : _color ?? (p.action == p.ink ? p.border : p.action);

  /// Text on [band].
  Color onBand(Palette p) =>
      p.flat ? p.ink : (band(p).computeLuminance() > 0.3 ? const Color(0xFF1B1C3A) : const Color(0xFFFFFFFF));
}

/// Which cover each top folder has. It follows from the names alone, so every
/// device shows the same ones.
class Covers {
  final _of = <String, Cover>{};

  /// Notes and notebooks together, so that two subjects never look the same.
  Covers(Iterable<String> topFolders) {
    const n = 8;
    final taken = <int>{};
    for (final name in topFolders.toSet()) {
      // Every colour is out: again, each with another pattern.
      final round = _of.length ~/ n;
      if (taken.length == n) taken.clear();
      var i = name.codeUnits.fold(7, (h, c) => (h * 31 + c) & 0xFFFFFF) % n;
      while (!taken.add(i)) {
        i = (i + 1) % n;
      }
      _of[name] = Cover._(Cover._all[i]._color, Cover._all[(i + 3 * round) % n].pattern);
    }
  }

  /// The cover of a folder, or of anything inside it.
  Cover operator [](String folder) => _of[folder.split('/').first] ?? Cover.loose;
}

/// The covering paper: tone on tone, or black on white on e-ink.
class CoverPaint extends CustomPainter {
  final Cover cover;
  final Palette p;

  /// Size of the pattern.
  final double scale;
  CoverPaint(this.cover, this.p, {this.scale = 1});

  @override
  void paint(Canvas canvas, Size size) {
    final solid = cover.pattern == CoverPattern.solid;
    final ground = p.flat ? (solid ? p.ink : p.card) : cover.band(p);
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = ground);
    if (solid) return;
    final light = ground.computeLuminance() > 0.3;
    final thin = p.flat ? 0.45 : 1.0;
    final paint = Paint()
      ..color = p.flat
          ? p.ink
          : light
              ? Color.lerp(ground, const Color(0xFFB04A00), 0.22)!
              : Color.lerp(ground, Colors.white, 0.17)!;
    final w = size.width, h = size.height;
    void lines(double step, double width, {bool across = false}) {
      paint.strokeWidth = width;
      for (var v = step / 2; v < (across ? h : w); v += step) {
        across
            ? canvas.drawLine(Offset(0, v), Offset(w, v), paint)
            : canvas.drawLine(Offset(v, 0), Offset(v, h), paint);
      }
    }

    void slanted(double step, double width, {bool back = false}) {
      paint.strokeWidth = width;
      for (var v = -h; v < w; v += step) {
        back
            ? canvas.drawLine(Offset(v, 0), Offset(v + h, h), paint)
            : canvas.drawLine(Offset(v, h), Offset(v + h, 0), paint);
      }
    }

    switch (cover.pattern) {
      case CoverPattern.solid:
        break;
      case CoverPattern.diagonal:
        slanted(14 * scale, 5 * scale * thin);
      case CoverPattern.bands:
        lines(12 * scale, 5 * scale * thin, across: true);
      case CoverPattern.stripes:
        lines(12 * scale, 5 * scale * thin);
      case CoverPattern.lattice:
        slanted(15 * scale, 2 * scale * max(thin, 0.6));
        slanted(15 * scale, 2 * scale * max(thin, 0.6), back: true);
      case CoverPattern.confetti:
        final step = 17 * scale;
        paint
          ..strokeWidth = 2.6 * scale * max(thin, 0.6)
          ..strokeCap = StrokeCap.round;
        for (var (y, row) = (step / 2, 0); y < h + step; y += step, row++) {
          for (var (x, col) = (step / 2, 0); x < w + step; x += step, col++) {
            // Turned and shifted as if by chance, the same at every paint.
            final k = (row * 7 + col * 5 + row * col * 3) % 8;
            final at = Offset(x + (k % 3 - 1) * step * 0.2, y + (k % 5 - 2) * step * 0.1);
            final d = Offset.fromDirection(k * pi / 8, step * 0.17);
            canvas.drawLine(at - d, at + d, paint);
          }
        }
      case CoverPattern.zigzag:
        final step = 9 * scale;
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4 * scale * thin;
        for (var y = 0.0; y < h + step; y += 14 * scale) {
          final path = Path()..moveTo(0, y);
          for (var (x, up) = (step, true); x < w + step; x += step, up = !up) {
            path.lineTo(x, up ? y - step * 0.75 : y);
          }
          canvas.drawPath(path, paint);
        }
      case CoverPattern.dots:
        final step = 14 * scale;
        for (var (y, odd) = (0.0, false); y < h + step; y += step / 2, odd = !odd) {
          for (var x = odd ? step / 2 : 0.0; x < w + step; x += step) {
            canvas.drawCircle(Offset(x, y), (p.flat ? 1.8 : 2.6) * scale, paint);
          }
        }
      case CoverPattern.checks:
        final step = (p.flat ? 7 : 11) * scale;
        for (var (y, odd) = (0.0, false); y < h; y += step, odd = !odd) {
          for (var x = odd ? step : 0.0; x < w; x += 2 * step) {
            canvas.drawRect(Rect.fromLTWH(x, y, step, step), paint);
          }
        }
    }
  }

  @override
  bool shouldRepaint(CoverPaint old) => old.cover != cover || old.p != p || old.scale != scale;
}

/// A small covered book, where other apps draw a folder icon.
class CoverSwatch extends StatelessWidget {
  final Cover cover;

  /// On the side bar, not on paper.
  final bool onRail;
  const CoverSwatch(this.cover, {super.key, this.onRail = false});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: 15,
      height: 19,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(3)),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(3),
        border: p.flat ? Border.all(color: onRail ? p.onRail : p.ink) : null,
      ),
      child: CustomPaint(painter: CoverPaint(cover, p, scale: 0.42)),
    );
  }
}

/// The white label of an exercise book: a name, a line, and what it holds.
class CoverLabel extends StatelessWidget {
  final String name;
  final String? about;
  final double size;
  final int maxLines;
  const CoverLabel(this.name, {super.key, this.about, this.size = 16, this.maxLines = 2});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: p.label,
        borderRadius: BorderRadius.circular(3),
        border: p.flat ? Border.all(color: p.ink) : null,
      ),
      padding: const EdgeInsets.fromLTRB(11, 7, 11, 7),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(name, style: titleText(p, size: size, color: p.onLabel), maxLines: maxLines, overflow: TextOverflow.ellipsis),
        if (about != null && about!.isNotEmpty) ...[
          Container(height: 1, margin: const EdgeInsets.symmetric(vertical: 5), color: p.labelMuted.withValues(alpha: p.flat ? 1 : 0.35)),
          Text(about!,
              style: TextStyle(fontSize: 13, height: 1.2, color: p.labelMuted), maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ]),
    );
  }
}

/// Anything with a cover that opens when pressed.
class CoverButton extends StatelessWidget {
  final Cover cover;
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onMenu;
  final Widget child;
  const CoverButton(
      {super.key, required this.cover, required this.label, required this.onTap, this.onMenu, required this.child});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: p.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(corner),
          side: p.flat ? BorderSide(color: p.ink) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: CustomPaint(
          painter: CoverPaint(cover, p),
          child: Stack(fit: StackFit.expand, children: [
            child,
            Material(
              type: MaterialType.transparency,
              child: RingInkWell(
                hoverColor: Colors.white.withValues(alpha: 0.12),
                ring: p.ink,
                radius: BorderRadius.circular(corner),
                onTap: onTap,
                onMenu: onMenu,
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Folders as covered books, side by side.
class FolderTiles extends StatelessWidget {
  final List<({String name, String about, Cover cover, VoidCallback onTap, VoidCallback? onMenu})> folders;
  const FolderTiles(this.folders, {super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        const gap = 12.0;
        final cols = max(2, (box.maxWidth / 215).floor());
        final width = (box.maxWidth - gap * (cols - 1)) / cols;
        final height = MediaQuery.textScalerOf(context).scale(112);
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (final f in folders)
            SizedBox(
              width: width,
              height: height,
              child: CoverButton(
                cover: f.cover,
                label: '${f.name}, ${f.about}',
                onTap: f.onTap,
                onMenu: f.onMenu,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: ExcludeSemantics(child: CoverLabel(f.name, about: f.about)),
                  ),
                ),
              ),
            ),
        ]);
      });
}

/// The top of a card: its title on the colour of its folder, or under a strip
/// of its pattern on e-ink.
class CardBand extends StatelessWidget {
  final Cover cover;
  final EdgeInsets padding;

  /// Not at the top of a card: something ends above it.
  final bool below;
  final Widget child;
  const CardBand({super.key, required this.cover, required this.padding, this.below = false, required this.child});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (p.flat)
        Container(
          height: 16,
          foregroundDecoration: below ? BoxDecoration(border: Border(top: BorderSide(color: p.ink))) : null,
          child: CustomPaint(painter: CoverPaint(cover, p, scale: 0.7)),
        ),
      Container(
        padding: padding,
        decoration: BoxDecoration(
          color: cover.band(p),
          border: p.flat ? Border(top: BorderSide(color: p.ink), bottom: BorderSide(color: p.ink)) : null,
        ),
        child: child,
      ),
    ]);
  }
}
