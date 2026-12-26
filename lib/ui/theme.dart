import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The easynote look: white sheets on light grey, dark ink, and one pale yellow
/// for highlighted words.
@immutable
class Palette extends ThemeExtension<Palette> {
  /// Background behind the cards.
  final Color desk;
  final Color card;
  final Color ink;

  /// Secondary text: previews, counts, done items.
  final Color muted;

  /// Hairlines inside a card.
  final Color rule;

  /// Text that needs attention.
  final Color accent;
  final Color border;

  /// Selected text, tracks.
  final Color highlight;

  /// Side bar, header, app bars.
  final Color rail;

  /// The selected row.
  final Color marker;
  final Color onMarker;

  /// Highlighter behind words.
  final Color stroke;

  final Color action;
  final Color onAction;

  /// E-ink: no animation, no translucency, no ripples.
  final bool flat;

  const Palette({
    required this.desk,
    required this.card,
    required this.ink,
    required this.muted,
    required this.rule,
    required this.accent,
    required this.border,
    required this.highlight,
    required this.rail,
    required this.marker,
    required this.onMarker,
    required this.stroke,
    required this.action,
    required this.onAction,
    this.flat = false,
  });

  static const light = Palette(
    desk: Color(0xFFF4F4F4),
    card: Color(0xFFFFFFFF),
    ink: Color(0xFF1B1B1A),
    muted: Color(0xFF5C5B57),
    rule: Color(0xFFD6D6D6),
    accent: Color(0xFFB02E23),
    border: Color(0xFFD6D6D6),
    highlight: Color(0xFFD6D6D6),
    rail: Color(0xFFE9E9E9),
    marker: Color(0xFFD6D6D6),
    onMarker: Color(0xFF1B1B1A),
    stroke: Color(0xFFFFF0A6),
    action: Color(0xFF1B1B1A),
    onAction: Color(0xFFFFFFFF),
  );

  static const dark = Palette(
    desk: Color(0xFF1A1A1A),
    card: Color(0xFF232323),
    ink: Color(0xFFF0EFEC),
    muted: Color(0xFFA5A49F),
    rule: Color(0xFF383838),
    accent: Color(0xFFFF7A6E),
    border: Color(0xFF383838),
    highlight: Color(0xFF4C4C4C),
    rail: Color(0xFF0F0F0F),
    marker: Color(0xFF333333),
    onMarker: Color(0xFFF0EFEC),
    stroke: Color(0xFF57501F),
    action: Color(0xFFF0EFEC),
    onAction: Color(0xFF0F0F0F),
  );

  static const eink = Palette(
    desk: Color(0xFFFFFFFF),
    card: Color(0xFFFFFFFF),
    ink: Color(0xFF000000),
    muted: Color(0xFF000000),
    rule: Color(0xFFBBBBBB),
    accent: Color(0xFF000000),
    border: Color(0xFF000000),
    highlight: Color(0xFFDDDDDD),
    rail: Color(0xFFFFFFFF),
    marker: Color(0xFF000000),
    onMarker: Color(0xFFFFFFFF),
    stroke: Color(0xFFD4D4D4),
    action: Color(0xFF000000),
    onAction: Color(0xFFFFFFFF),
    flat: true,
  );

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(Palette? other, double t) => t < 0.5 ? this : (other ?? this);
}

extension PaletteOf on BuildContext {
  Palette get palette => Theme.of(this).extension<Palette>()!;

  /// Fingers and pens need larger targets than a mouse.
  bool get touch => Theme.of(this).platform == TargetPlatform.android;
}

/// Height of one line of a note, in the editor.
const lineHeight = 26.0;

const heading = 'Barlow';
const sans = 'Barlow';

/// The text of the notes: here I, l and 1 are three different signs.
const notes = 'Atkinson';

/// Corners of cards, tiles, buttons and fields.
const corner = 6.0;

TextStyle noteText(Palette p, {double size = 16, Color? color}) => TextStyle(
      fontFamily: notes,
      fontSize: size,
      height: lineHeight / size,
      color: color ?? p.ink,
    );

TextStyle titleText(Palette p, {double size = 18, Color? color, double weight = 640}) => TextStyle(
      fontFamily: heading,
      fontSize: size,
      height: 1.2,
      letterSpacing: size >= 28 ? -0.02 * size : -0.005 * size,
      color: color ?? p.ink,
      fontWeight: weight >= 550 ? FontWeight.w600 : FontWeight.w400,
    );

ThemeData buildTheme(Palette p, Brightness brightness) {
  final scheme = ColorScheme.fromSeed(
    seedColor: p.ink,
    brightness: brightness,
  ).copyWith(
    primary: p.action,
    onPrimary: p.onAction,
    secondary: p.accent,
    surface: p.card,
    onSurface: p.ink,
    onSurfaceVariant: p.muted,
    outline: p.border,
    error: p.flat ? p.ink : p.accent,
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    brightness: brightness,
    fontFamily: sans,
    scaffoldBackgroundColor: p.desk,
    extensions: [p],
  );
  return base.copyWith(
    splashFactory: p.flat ? NoSplash.splashFactory : InkSparkle.splashFactory,
    highlightColor: p.flat ? Colors.transparent : null,
    hoverColor: p.highlight.withValues(alpha: 0.5),
    appBarTheme: AppBarTheme(
      backgroundColor: p.rail,
      foregroundColor: p.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: titleText(p, size: 19),
      systemOverlayStyle: overlay(p.rail),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: p.action, linearTrackColor: p.highlight),
    dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: p.ink,
      selectionColor: p.highlight,
      selectionHandleColor: p.ink,
    ),
    pageTransitionsTheme: p.flat
        ? const PageTransitionsTheme(builders: {
            TargetPlatform.android: _NoTransition(),
            TargetPlatform.linux: _NoTransition(),
          })
        : const PageTransitionsTheme(builders: {
            TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
            TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
          }),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: p.card,
      hintStyle: TextStyle(color: p.muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(corner),
        borderSide: BorderSide(color: p.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(corner),
        borderSide: BorderSide(color: Color.lerp(p.border, p.muted, 0.6)!),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(corner),
        borderSide: BorderSide(color: p.ink, width: 1.5),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: p.action,
      foregroundColor: p.onAction,
      elevation: p.flat ? 0 : 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.action,
        foregroundColor: p.onAction,
        textStyle: const TextStyle(fontFamily: sans, fontSize: 15, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(corner)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.ink,
        side: BorderSide(color: Color.lerp(p.border, p.muted, 0.6)!),
        textStyle: const TextStyle(fontFamily: sans, fontSize: 15, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(corner)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: p.ink),
    ),
    dialogTheme: DialogThemeData(
      barrierColor: p.flat ? Colors.transparent : null,
      backgroundColor: p.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: p.flat ? BorderSide(color: p.ink) : BorderSide.none,
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(corner),
        side: BorderSide(color: p.border),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: p.ink,
      contentTextStyle: TextStyle(fontFamily: sans, color: p.card),
      behavior: SnackBarBehavior.floating,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.onAction : p.muted),
      trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.action : p.desk),
    ),
  );
}

/// Status bar icons that can be read on [ground].
SystemUiOverlayStyle overlay(Color ground) =>
    (ground.computeLuminance() < 0.4 ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
        .copyWith(statusBarColor: Colors.transparent);

class _NoTransition extends PageTransitionsBuilder {
  const _NoTransition();
  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context,
          Animation<double> a, Animation<double> b, Widget child) =>
      child;
}

/// A text field that is just text on the card: no box, no padding.
InputDecoration bareField({String? hint, TextStyle? hintStyle}) => InputDecoration(
      isCollapsed: true,
      filled: false,
      hintText: hint,
      hintStyle: hintStyle,
      contentPadding: EdgeInsets.zero,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
    );

/// An [InkWell] that draws a ring when the keyboard is on it.
class RingInkWell extends StatefulWidget {
  final VoidCallback? onTap;
  final VoidCallback? onMenu;
  final Color? hoverColor;
  final Color ring;
  final BorderRadius radius;
  final Widget? child;
  const RingInkWell(
      {super.key, required this.onTap, this.onMenu, this.hoverColor, required this.ring, required this.radius, this.child});

  @override
  State<RingInkWell> createState() => _RingInkWellState();
}

class _RingInkWellState extends State<RingInkWell> {
  bool _on = false;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: widget.radius,
        hoverColor: widget.hoverColor,
        focusColor: Colors.transparent,
        onFocusChange: (on) => setState(() => _on = on),
        onTap: widget.onTap,
        onLongPress: widget.onMenu,
        onSecondaryTap: widget.onMenu,
        child: Container(
          foregroundDecoration: BoxDecoration(
            borderRadius: widget.radius,
            border: _on ? Border.all(color: widget.ring, width: 2.5) : null,
          ),
          child: widget.child,
        ),
      );
}
