import 'package:material_ui/material_ui.dart';

ThemeData lettTubeTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final background = Color(dark ? 0xff333137 : 0xffd4d1db);
  final surface = Color(dark ? 0xff2d2b31 : 0xffc1bec7);
  final field = Color(dark ? 0xff45424c : 0xffe4e0ed);
  final foreground = Color(dark ? 0xffbfb6c9 : 0xff45424c);

  final scheme =
      ColorScheme.fromSeed(
        seedColor: foreground,
        brightness: brightness,
      ).copyWith(
        surface: surface,
        onSurface: foreground,
        surfaceContainerHighest: field,
        onSurfaceVariant: foreground,
        primary: foreground,
        onPrimary: background,
        secondaryContainer: field,
        onSecondaryContainer: foreground,
      );

  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: background,
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      indicatorColor: field,
    ),
  );
}
