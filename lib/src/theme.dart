import 'package:material_ui/material_ui.dart';

import 'destination.dart';

/// Page grid shared by Lett apps (see lettapps/UI_RULES.md).
const double kPageGutter = 16;
const double kTextInset = 4;
const double kCardInset = 16;
const double kSectionGap = 24;

/// Widest content column on large windows.
const double kContentMaxWidth = 620;

/// LettTube palette in the token set used across Lett apps.
@immutable
class LettTubeColors extends ThemeExtension<LettTubeColors> {
  const LettTubeColors({
    required this.ground,
    required this.surface,
    required this.raised,
    required this.hover,
    required this.edge,
    required this.ink,
    required this.dim,
    required this.quiet,
    required this.accent,
    required this.audio,
    required this.darkInk,
    required this.error,
    required this.brightness,
  });

  static const dark = LettTubeColors(
    ground: Color(0xFF121316),
    surface: Color(0xFF1B1C20),
    raised: Color(0xFF26282D),
    hover: Color(0xFF34363D),
    edge: Color(0xFF2E3037),
    ink: Color(0xFFF1F2F5),
    dim: Color(0xFFAEB2BC),
    quiet: Color(0xFF878B96),
    accent: Color(0xFF6FB1FF),
    audio: Color(0xFF6FDCC0),
    darkInk: Color(0xFF071A30),
    error: Color(0xFFF1AAA8),
    brightness: Brightness.dark,
  );

  static const light = LettTubeColors(
    ground: Color(0xFFF2F4F7),
    surface: Color(0xFFFFFFFF),
    raised: Color(0xFFE8EBF0),
    hover: Color(0xFFDADEE6),
    edge: Color(0xFFD9DDE4),
    ink: Color(0xFF14161A),
    dim: Color(0xFF4F535C),
    quiet: Color(0xFF6C707A),
    accent: Color(0xFF1F6FD6),
    audio: Color(0xFF13806A),
    darkInk: Color(0xFFFFFFFF),
    error: Color(0xFFB3261E),
    brightness: Brightness.light,
  );

  final Color ground;
  final Color surface;
  final Color raised;
  final Color hover;
  final Color edge;
  final Color ink;
  final Color dim;
  final Color quiet;
  final Color accent;
  final Color audio;
  final Color darkInk;
  final Color error;
  final Brightness brightness;

  bool get isLight => brightness == Brightness.light;

  /// Section heading: uppercase, 12, letter spacing 1.2, muted.
  TextStyle get sectionLabelStyle => TextStyle(
    fontFamily: _font,
    color: dim,
    fontSize: 12,
    letterSpacing: 1.2,
    fontWeight: FontWeight.w600,
  );

  @override
  LettTubeColors copyWith({
    Color? ground,
    Color? surface,
    Color? raised,
    Color? hover,
    Color? edge,
    Color? ink,
    Color? dim,
    Color? quiet,
    Color? accent,
    Color? audio,
    Color? darkInk,
    Color? error,
    Brightness? brightness,
  }) => LettTubeColors(
    ground: ground ?? this.ground,
    surface: surface ?? this.surface,
    raised: raised ?? this.raised,
    hover: hover ?? this.hover,
    edge: edge ?? this.edge,
    ink: ink ?? this.ink,
    dim: dim ?? this.dim,
    quiet: quiet ?? this.quiet,
    accent: accent ?? this.accent,
    audio: audio ?? this.audio,
    darkInk: darkInk ?? this.darkInk,
    error: error ?? this.error,
    brightness: brightness ?? this.brightness,
  );

  @override
  LettTubeColors lerp(ThemeExtension<LettTubeColors>? other, double t) {
    if (other is! LettTubeColors) return this;
    return LettTubeColors(
      ground: Color.lerp(ground, other.ground, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      raised: Color.lerp(raised, other.raised, t)!,
      hover: Color.lerp(hover, other.hover, t)!,
      edge: Color.lerp(edge, other.edge, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      dim: Color.lerp(dim, other.dim, t)!,
      quiet: Color.lerp(quiet, other.quiet, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      audio: Color.lerp(audio, other.audio, t)!,
      darkInk: Color.lerp(darkInk, other.darkInk, t)!,
      error: Color.lerp(error, other.error, t)!,
      brightness: t < .5 ? brightness : other.brightness,
    );
  }
}

extension LettTubeColorsContext on BuildContext {
  LettTubeColors get lt =>
      Theme.of(this).extension<LettTubeColors>() ?? LettTubeColors.dark;
}

LettTubeColors lettTubeColors(Brightness brightness) =>
    brightness == Brightness.dark ? LettTubeColors.dark : LettTubeColors.light;

/// Accent of a destination: audio has its own tint, everything else uses the
/// LettTube blue from the app icon.
Color lettTubeAccent(Brightness brightness, Destination destination) {
  final colors = lettTubeColors(brightness);
  return destination == Destination.audio ? colors.audio : colors.accent;
}

Color lettTubeAccentWash(Color surface, Color accent, {double opacity = .16}) =>
    Color.alphaBlend(accent.withValues(alpha: opacity), surface);

const _font = 'Nunito';

ThemeData lettTubeTheme(Brightness brightness) {
  final t = lettTubeColors(brightness);
  final scheme = ColorScheme(
    brightness: brightness,
    primary: t.accent,
    onPrimary: t.darkInk,
    primaryContainer: t.raised,
    onPrimaryContainer: t.ink,
    secondary: t.accent,
    onSecondary: t.darkInk,
    secondaryContainer: t.raised,
    onSecondaryContainer: t.ink,
    tertiary: t.audio,
    onTertiary: t.darkInk,
    error: t.error,
    onError: t.isLight ? Colors.white : t.ground,
    surface: t.surface,
    onSurface: t.ink,
    onSurfaceVariant: t.dim,
    surfaceContainerLowest: t.ground,
    surfaceContainerLow: t.surface,
    surfaceContainer: t.surface,
    surfaceContainerHigh: t.raised,
    surfaceContainerHighest: t.raised,
    outline: t.edge,
    outlineVariant: t.edge,
    shadow: Colors.black,
    scrim: Colors.black,
    inverseSurface: t.ink,
    onInverseSurface: t.ground,
    inversePrimary: t.accent,
  );
  final fieldBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: BorderSide.none,
  );

  return ThemeData(
    useMaterial3: true,
    fontFamily: _font,
    brightness: brightness,
    colorScheme: scheme,
    splashFactory: InkRipple.splashFactory,
    splashColor: t.ink.withValues(alpha: .08),
    highlightColor: t.ink.withValues(alpha: .06),
    hoverColor: t.hover.withValues(alpha: .55),
    scaffoldBackgroundColor: t.ground,
    canvasColor: t.ground,
    dividerColor: t.edge,
    appBarTheme: AppBarTheme(
      backgroundColor: t.ground,
      foregroundColor: t.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    cardTheme: CardThemeData(
      color: t.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: t.isLight ? BorderSide(color: t.edge) : BorderSide.none,
      ),
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: kCardInset),
      minTileHeight: 56,
      iconColor: t.dim,
      subtitleTextStyle: TextStyle(
        fontFamily: _font,
        color: t.dim,
        fontSize: 13,
      ),
    ),
    expansionTileTheme: ExpansionTileThemeData(
      tilePadding: const EdgeInsets.symmetric(horizontal: kCardInset),
      shape: const Border(),
      collapsedShape: const Border(),
      iconColor: t.dim,
      collapsedIconColor: t.dim,
    ),
    dividerTheme: DividerThemeData(
      color: t.edge,
      space: 1,
      indent: kCardInset,
      endIndent: kCardInset,
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: t.raised,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: kCardInset,
        vertical: 14,
      ),
      hintStyle: TextStyle(fontFamily: _font, color: t.quiet),
      labelStyle: TextStyle(fontFamily: _font, color: t.dim),
      floatingLabelStyle: TextStyle(fontFamily: _font, color: t.dim),
      border: fieldBorder,
      enabledBorder: fieldBorder.copyWith(
        borderSide: BorderSide(color: t.edge.withValues(alpha: .4)),
      ),
      disabledBorder: fieldBorder,
      focusedBorder: fieldBorder.copyWith(
        borderSide: BorderSide(color: t.accent, width: 1.5),
      ),
      errorBorder: fieldBorder.copyWith(borderSide: BorderSide(color: t.error)),
      focusedErrorBorder: fieldBorder.copyWith(
        borderSide: BorderSide(color: t.error, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: t.accent,
        foregroundColor: t.darkInk,
        disabledBackgroundColor: t.raised,
        disabledForegroundColor: t.quiet,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: TextStyle(
          fontFamily: _font,
          fontWeight: FontWeight.w700,
          fontSize: 14,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: t.ink,
        side: BorderSide(color: t.edge),
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: TextStyle(
          fontFamily: _font,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: t.accent,
        minimumSize: const Size(0, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: TextStyle(
          fontFamily: _font,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: t.dim),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? t.darkInk : t.dim,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? t.accent : t.raised,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? Colors.transparent : t.edge,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: t.raised,
        foregroundColor: t.dim,
        selectedBackgroundColor: t.accent,
        selectedForegroundColor: t.darkInk,
        side: BorderSide(color: t.edge),
        textStyle: TextStyle(
          fontFamily: _font,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: t.accent,
      linearTrackColor: t.raised,
      borderRadius: BorderRadius.circular(999),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: t.accent,
      inactiveTrackColor: t.raised,
      thumbColor: t.accent,
      overlayColor: t.accent.withValues(alpha: .16),
      trackHeight: 4,
      tickMarkShape: SliderTickMarkShape.noTickMark,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: t.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: t.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: t.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: t.edge),
      ),
      textStyle: TextStyle(fontFamily: _font, color: t.ink, fontSize: 13.5),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(t.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: t.edge),
          ),
        ),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: t.raised.withValues(alpha: .96),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: t.edge),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: t.isLight ? .14 : .36),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      textStyle: TextStyle(
        fontFamily: _font,
        color: t.ink,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      waitDuration: const Duration(milliseconds: 450),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: t.accent,
      selectionColor: t.accent.withValues(alpha: .28),
      selectionHandleColor: t.accent,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(t.edge),
      radius: const Radius.circular(999),
      thickness: const WidgetStatePropertyAll(6),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: t.raised,
      contentTextStyle: TextStyle(fontFamily: _font, color: t.ink),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    extensions: [t],
  );
}
