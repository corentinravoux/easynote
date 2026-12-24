import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The easynote look: French school stationery.
///
/// Every folder is a covered exercise book (see cover.dart), the shell is deep
/// violet ink, and highlighter yellow marks what is selected or important.
@immutable
class Palette extends ThemeExtension<Palette> {
  /// Background behind the cards.
  final Color desk;
  final Color card;
  final Color ink;

  /// Paper label on a cover, pale in every theme.
  final Color label;
  final Color onLabel;
  final Color labelMuted;

  /// Secondary text: previews, counts, done items.
  final Color muted;

  /// Hairlines inside a card.
  final Color rule;

  /// Text that needs attention.
  final Color accent;
  final Color border;

  /// Hovered rows, selected text.
  final Color highlight;

  /// The shell: side bar, header, app bars.
  final Color rail;
  final Color onRail;
  final Color railMuted;

  /// Highlighter: the selected row or tab.
  final Color marker;
  final Color onMarker;

  /// Highlighter behind words.
  final Color stroke;

  /// Buttons, and the cover of what is in no folder.
  final Color action;
  final Color onAction;

  /// E-ink: no animation, no translucency, no ripples.
  final bool flat;

  const Palette({
    required this.desk,
    required this.card,
    required this.ink,
    required this.label,
    required this.onLabel,
    required this.labelMuted,
    required this.muted,
    required this.rule,
    required this.accent,
    required this.border,
    required this.highlight,
    required this.rail,
    required this.onRail,
    required this.railMuted,
    required this.marker,
    required this.onMarker,
    required this.stroke,
    required this.action,
    required this.onAction,
    this.flat = false,
  });

  static const light = Palette(
    desk: Color(0xFFEDEFF7),
    card: Color(0xFFFFFFFF),
    ink: Color(0xFF1B1C3A),
    label: Color(0xFFFFFFFF),
    onLabel: Color(0xFF1B1C3A),
    labelMuted: Color(0xFF565A7C),
    muted: Color(0xFF565A7C),
    rule: Color(0xFFE3E5F0),
    accent: Color(0xFFBF2832),
    border: Color(0xFFCFD3E6),
    highlight: Color(0xFFDCDFF3),
    rail: Color(0xFF25285A),
    onRail: Color(0xFFFFFFFF),
    railMuted: Color(0xFFBDC0E4),
    marker: Color(0xFFFFE45C),
    onMarker: Color(0xFF1B1C3A),
    stroke: Color(0xFFFFE45C),
    action: Color(0xFF25285A),
    onAction: Color(0xFFFFFFFF),
  );

  static const dark = Palette(
    desk: Color(0xFF15162C),
    card: Color(0xFF212342),
    ink: Color(0xFFECEDF8),
    label: Color(0xFFDFE1F1),
    onLabel: Color(0xFF1B1C3A),
    labelMuted: Color(0xFF4A4E70),
    muted: Color(0xFFABAED0),
    rule: Color(0xFF30335A),
    accent: Color(0xFFFF9297),
    border: Color(0xFF383C68),
    highlight: Color(0xFF383C6E),
    rail: Color(0xFF0D0E1F),
    onRail: Color(0xFFECEDF8),
    railMuted: Color(0xFFABAED0),
    marker: Color(0xFFFFE45C),
    onMarker: Color(0xFF1B1C3A),
    stroke: Color(0xFFFFE45C),
    action: Color(0xFFECEDF8),
    onAction: Color(0xFF1B1C3A),
  );

  static const eink = Palette(
    desk: Color(0xFFFFFFFF),
    card: Color(0xFFFFFFFF),
    ink: Color(0xFF000000),
    label: Color(0xFFFFFFFF),
    onLabel: Color(0xFF000000),
    labelMuted: Color(0xFF000000),
    muted: Color(0xFF000000),
    rule: Color(0xFFBBBBBB),
    accent: Color(0xFF000000),
    border: Color(0xFF000000),
    highlight: Color(0xFFDDDDDD),
    rail: Color(0xFF000000),
    onRail: Color(0xFFFFFFFF),
    railMuted: Color(0xFFFFFFFF),
    marker: Color(0xFFFFFFFF),
    onMarker: Color(0xFF000000),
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

const heading = 'Bricolage';
const sans = 'Atkinson';

/// Corners of cards, tiles, buttons and fields.
const corner = 6.0;

TextStyle noteText(Palette p, {double size = 16, Color? color}) => TextStyle(
      fontFamily: sans,
      fontSize: size,
      height: lineHeight / size,
      color: color ?? p.ink,
    );

TextStyle titleText(Palette p, {double size = 18, Color? color, double weight = 700}) => TextStyle(
      fontFamily: heading,
      fontSize: size,
      height: 1.2,
      letterSpacing: size >= 28 ? -0.02 * size : -0.005 * size,
      color: color ?? p.ink,
      fontVariations: [FontVariation.weight(weight), FontVariation.opticalSize(size.clamp(12, 96))],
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
      foregroundColor: p.onRail,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: titleText(p, size: 20, color: p.onRail),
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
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
