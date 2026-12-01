import 'package:material_ui/material_ui.dart';

/// Cobalt (design/mockups/look-ocean.css, live since 2026-11-26) and its dark twin from the approved phone mockup
/// (~/Documents/seo-cc-mobile-mockup-2026-12-01). Rules kept: blue = you, purple = them, green/amber/red only for status
/// and always with an arrow or a word.
@immutable
class C extends ThemeExtension<C> {
  const C({
    required this.bg, required this.card, required this.sunk, required this.track, required this.line, required this.line2,
    required this.text, required this.text2, required this.muted,
    required this.blue, required this.blueText, required this.bluePale, required this.sky, required this.soft,
    required this.them, required this.themText, required this.themPale,
    required this.up, required this.upPale, required this.down, required this.downPale, required this.warn, required this.warnPale,
    required this.ink, required this.onInk, required this.prev, required this.bar, required this.logoBg,
  });

  final Color bg, card, sunk, track, line, line2, text, text2, muted;
  final Color blue, blueText, bluePale, sky, soft, them, themText, themPale;
  final Color up, upPale, down, downPale, warn, warnPale;
  final Color ink, onInk, prev, bar, logoBg;

  static const light = C(
    bg: Color(0xFFF5F6F4), card: Color(0xFFFFFFFF), sunk: Color(0xFFF8F9F7), track: Color(0xFFEEF0EC), line: Color(0xFFEAECE8), line2: Color(0xFFDDE1DB),
    text: Color(0xFF191D1A), text2: Color(0xFF4A514B), muted: Color(0xFF646B65),
    blue: Color(0xFF2F5BEA), blueText: Color(0xFF2649C7), bluePale: Color(0xFFEBF0FE), sky: Color(0xFF7CC4FF), soft: Color(0xFFC3D1FB),
    them: Color(0xFF7C4FE0), themText: Color(0xFF6A3FD0), themPale: Color(0xFFEFE9FD),
    up: Color(0xFF11753F), upPale: Color(0xFFE6F5EC), down: Color(0xFFC93B3B), downPale: Color(0xFFFDEEEE), warn: Color(0xFFA65A08), warnPale: Color(0xFFFDF3E2),
    ink: Color(0xFF191D1A), onInk: Color(0xFFFFFFFF), prev: Color(0xFFB9BFB9), bar: Color(0xF0FFFFFF), logoBg: Color(0x00FFFFFF),
  );

  static const dark = C(
    bg: Color(0xFF0E1110), card: Color(0xFF171B19), sunk: Color(0xFF1C211F), track: Color(0xFF242A27), line: Color(0xFF252B28), line2: Color(0xFF333A36),
    text: Color(0xFFECEFEC), text2: Color(0xFFBAC0BB), muted: Color(0xFF949B95),
    blue: Color(0xFF6F8FFF), blueText: Color(0xFF9DB2FF), bluePale: Color(0xFF1C2645), sky: Color(0xFF7CC4FF), soft: Color(0xFF2C3A6B),
    them: Color(0xFFA487FF), themText: Color(0xFFBCA8FF), themPale: Color(0xFF2A2242),
    up: Color(0xFF5ED39A), upPale: Color(0xFF15301F), down: Color(0xFFFF8A8A), downPale: Color(0xFF3A1C1C), warn: Color(0xFFF2B35C), warnPale: Color(0xFF36280F),
    ink: Color(0xFFECEFEC), onInk: Color(0xFF111412), prev: Color(0xFF4E5651), bar: Color(0xF0171B19), logoBg: Color(0xFFFFFFFF),
  );

  static C of(BuildContext context) => Theme.of(context).extension<C>()!;

  @override
  C copyWith() => this;

  @override
  C lerp(ThemeExtension<C>? other, double t) => t < .5 ? this : (other as C? ?? this);
}

const font = 'Geist';

ThemeData buildTheme(C c, Brightness b) {
  final scheme = ColorScheme(
    brightness: b,
    primary: c.blue, onPrimary: Colors.white, secondary: c.ink, onSecondary: c.onInk,
    error: c.down, onError: Colors.white, surface: c.card, onSurface: c.text,
    surfaceContainerLowest: c.bg, surfaceContainerLow: c.sunk, surfaceContainer: c.card, surfaceContainerHigh: c.card, surfaceContainerHighest: c.track,
    outline: c.line2, outlineVariant: c.line,
    primaryContainer: c.bluePale, onPrimaryContainer: c.text, secondaryContainer: c.bluePale, onSecondaryContainer: c.text,
  );
  final text = TextTheme(
    headlineLarge: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -.84, height: 1.15, color: c.text),
    headlineSmall: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, letterSpacing: -.4, height: 1.2, color: c.text),
    titleMedium: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: -.15, color: c.text),
    titleSmall: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: c.text),
    bodyMedium: TextStyle(fontSize: 14, height: 1.45, color: c.text),
    bodySmall: TextStyle(fontSize: 12.5, height: 1.4, color: c.text2),
    labelLarge: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.text),
    labelMedium: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: c.text2),
    labelSmall: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: c.muted),
  );
  OutlinedBorder r(double v) => RoundedRectangleBorder(borderRadius: BorderRadius.circular(v));
  return ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: scheme,
    fontFamily: font,
    textTheme: text,
    scaffoldBackgroundColor: c.bg,
    extensions: [c],
    splashFactory: InkSparkle.splashFactory,
    dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
    textSelectionTheme: TextSelectionThemeData(cursorColor: c.blue, selectionColor: c.soft, selectionHandleColor: c.blue),
    appBarTheme: AppBarTheme(backgroundColor: c.bg, foregroundColor: c.text, elevation: 0, scrolledUnderElevation: 0, surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(fontFamily: font, fontSize: 17, fontWeight: FontWeight.w600, color: c.text)),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(backgroundColor: c.ink, foregroundColor: c.onInk, minimumSize: const Size(0, 44),
        shape: r(10), textStyle: const TextStyle(fontFamily: font, fontSize: 14, fontWeight: FontWeight.w600))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(foregroundColor: c.text, minimumSize: const Size(0, 40), side: BorderSide(color: c.line2),
        shape: r(10), textStyle: const TextStyle(fontFamily: font, fontSize: 13, fontWeight: FontWeight.w600))),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: c.blueText, minimumSize: const Size(44, 40),
        textStyle: const TextStyle(fontFamily: font, fontSize: 13, fontWeight: FontWeight.w600))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: c.card, hoverColor: Colors.transparent, focusColor: Colors.transparent, isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      hintStyle: TextStyle(color: c.muted), labelStyle: TextStyle(color: c.text2),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c.line2)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c.line2)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c.blue, width: 2)),
      errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c.down)),
    ),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: c.card, surfaceTintColor: Colors.transparent, showDragHandle: true, dragHandleColor: c.line2,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20)))),
    snackBarTheme: SnackBarThemeData(backgroundColor: c.ink, contentTextStyle: TextStyle(fontFamily: font, color: c.onInk, fontSize: 14), behavior: SnackBarBehavior.floating,
        shape: r(12), actionTextColor: c.sky),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.bar, surfaceTintColor: Colors.transparent, elevation: 0, height: 68, indicatorColor: c.ink,
      indicatorShape: const StadiumBorder(),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(fontFamily: font, fontSize: 11.5, fontWeight: FontWeight.w600, color: s.contains(WidgetState.selected) ? c.text : c.muted)),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(size: 21, color: s.contains(WidgetState.selected) ? c.onInk : c.muted)),
    ),
    tabBarTheme: TabBarThemeData(labelColor: c.text, unselectedLabelColor: c.muted, indicatorColor: c.ink, dividerColor: c.line, indicatorSize: TabBarIndicatorSize.label,
        labelStyle: const TextStyle(fontFamily: font, fontSize: 14, fontWeight: FontWeight.w600), unselectedLabelStyle: const TextStyle(fontFamily: font, fontSize: 14, fontWeight: FontWeight.w500),
        tabAlignment: TabAlignment.start),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: c.card, surfaceTintColor: Colors.transparent, headerBackgroundColor: c.card, headerForegroundColor: c.text,
      rangePickerBackgroundColor: c.card, rangePickerHeaderBackgroundColor: c.card, rangePickerHeaderForegroundColor: c.text,
      rangeSelectionBackgroundColor: c.bluePale, // the days between: pale blue under readable text in both modes
      dayForegroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : c.text),
      dayBackgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.blue : null),
      todayForegroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : c.blueText),
      todayBorder: BorderSide(color: c.blue),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.blue, linearTrackColor: c.track),
    listTileTheme: ListTileThemeData(iconColor: c.text2, textColor: c.text, minTileHeight: 52),
    switchTheme: SwitchThemeData(thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : c.muted),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.blue : c.track)),
  );
}
