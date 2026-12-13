import 'package:material_ui/material_ui.dart';

import 'destination.dart';

Color lettTubeAccent(Brightness brightness, Destination destination) {
  final dark = brightness == Brightness.dark;
  return switch (destination) {
    Destination.video => Color(dark ? 0xffc7b5ff : 0xff6142a6),
    Destination.audio => Color(dark ? 0xff9ce5c5 : 0xff22694f),
    Destination.library ||
    Destination.settings => Color(dark ? 0xffd0c8db : 0xff57505f),
  };
}

Color lettTubeAccentWash(Color surface, Color accent, {double opacity = .16}) =>
    Color.alphaBlend(accent.withValues(alpha: opacity), surface);

ThemeData lettTubeTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final background = Color(dark ? 0xff19181c : 0xfff3eff6);
  final surface = Color(dark ? 0xff242229 : 0xfffdfaff);
  final field = Color(dark ? 0xff34313b : 0xffebe6f0);
  final foreground = Color(dark ? 0xfff1ecf5 : 0xff211d28);
  final foregroundMuted = Color(dark ? 0xffc2bacb : 0xff61586b);
  final outline = Color(dark ? 0xff46404e : 0xffd9d0e0);
  final accent = lettTubeAccent(brightness, Destination.video);

  final scheme = ColorScheme.fromSeed(seedColor: accent, brightness: brightness)
      .copyWith(
        surface: surface,
        surfaceContainerLow: surface,
        onSurface: foreground,
        surfaceContainerHighest: field,
        onSurfaceVariant: foregroundMuted,
        outlineVariant: outline,
        primary: accent,
        onPrimary: dark ? const Color(0xff21182f) : Colors.white,
        secondaryContainer: field,
        onSecondaryContainer: foreground,
      );

  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: background,
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: outline),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      indicatorColor: field,
    ),
  );
}
