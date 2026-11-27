import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'desktop_shell.dart';
import 'destination.dart';
import 'media_page.dart';
import 'mobile_shell.dart';
import 'motion.dart';
import 'theme.dart';
import 'window_theme.dart';

class LettTubeApp extends StatefulWidget {
  const LettTubeApp({this.preferences, super.key});

  final SharedPreferences? preferences;

  @override
  State<LettTubeApp> createState() => _LettTubeAppState();
}

class _LettTubeAppState extends State<LettTubeApp> {
  static const _themeKey = 'theme';
  static const _animationsKey = 'animations';
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  late ThemeMode _theme = ThemeMode.values.firstWhere(
    (mode) => mode.name == widget.preferences?.getString(_themeKey),
    orElse: () => ThemeMode.system,
  );
  late bool _animations = widget.preferences?.getBool(_animationsKey) ?? true;

  Future<void> _save(Future<bool>? write) async {
    try {
      if (await write == true) return;
    } on Exception catch (error) {
      debugPrint('Unable to save LettTube preferences: $error');
    }
    _messenger.currentState?.showSnackBar(
      const SnackBar(content: Text('Не вдалося зберегти налаштування.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LettTube',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: _messenger,
      theme: lettTubeTheme(Brightness.light),
      darkTheme: lettTubeTheme(Brightness.dark),
      themeMode: _theme,
      themeAnimationDuration: _animations
          ? LettTubeMotion.normal
          : Duration.zero,
      themeAnimationCurve: LettTubeMotion.curve,
      builder: (context, child) {
        final content = LettTubeMotion(enabled: _animations, child: child!);
        return defaultTargetPlatform == TargetPlatform.windows
            ? WindowTheme(child: content)
            : content;
      },
      home: _Home(
        theme: _theme,
        animations: _animations,
        onThemeChanged: (theme) {
          setState(() => _theme = theme);
          _save(widget.preferences?.setString(_themeKey, theme.name));
        },
        onAnimationsChanged: (enabled) {
          setState(() => _animations = enabled);
          _save(widget.preferences?.setBool(_animationsKey, enabled));
        },
      ),
    );
  }
}

class _Home extends StatefulWidget {
  const _Home({
    required this.theme,
    required this.animations,
    required this.onThemeChanged,
    required this.onAnimationsChanged,
  });

  final ThemeMode theme;
  final bool animations;
  final ValueChanged<ThemeMode> onThemeChanged;
  final ValueChanged<bool> onAnimationsChanged;

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  Destination _selected = Destination.video;

  void _select(Destination destination) {
    if (_selected == destination) return;
    FocusScope.of(context).unfocus();
    setState(() => _selected = destination);
  }

  @override
  Widget build(BuildContext context) {
    final duration = LettTubeMotion.durationOf(context, LettTubeMotion.normal);
    final pages = <Destination, Widget>{
      Destination.video: MediaPage(kind: Destination.video.mediaKind!),
      Destination.audio: MediaPage(kind: Destination.audio.mediaKind!),
      Destination.library: const Column(
        children: [
          Text('БІБЛІОТЕКА'),
          SizedBox(height: 12),
          Text('Завантажених файлів поки немає.'),
        ],
      ),
      Destination.settings: Column(
        children: [
          Text('НАЛАШТУВАННЯ', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          ListTile(
            title: const Text('Тема'),
            trailing: DropdownButton<ThemeMode>(
              value: widget.theme,
              items: const [
                DropdownMenuItem(
                  value: ThemeMode.system,
                  child: Text('Системна'),
                ),
                DropdownMenuItem(value: ThemeMode.light, child: Text('Світла')),
                DropdownMenuItem(value: ThemeMode.dark, child: Text('Темна')),
              ],
              onChanged: (theme) {
                if (theme != null) widget.onThemeChanged(theme);
              },
            ),
          ),
          SwitchListTile(
            title: const Text('Анімації'),
            value: widget.animations,
            onChanged: widget.onAnimationsChanged,
          ),
        ],
      ),
    };
    final body = Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: Stack(
            alignment: Alignment.center,
            fit: StackFit.passthrough,
            children: [
              for (final destination in [
                ...Destination.values.where((item) => item != _selected),
                _selected,
              ])
                IgnorePointer(
                  key: ValueKey(destination),
                  ignoring: destination != _selected,
                  child: ExcludeFocus(
                    excluding: destination != _selected,
                    child: ExcludeSemantics(
                      excluding: destination != _selected,
                      child: AnimatedOpacity(
                        opacity: destination == _selected ? 1 : 0,
                        duration: duration,
                        curve: LettTubeMotion.curve,
                        child: AnimatedSlide(
                          offset: destination == _selected
                              ? Offset.zero
                              : const Offset(0, 0.055),
                          duration: duration,
                          curve: LettTubeMotion.curve,
                          child: pages[destination],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    final desktop = switch (defaultTargetPlatform) {
      TargetPlatform.windows ||
      TargetPlatform.macOS ||
      TargetPlatform.linux => true,
      _ => false,
    };
    return desktop
        ? DesktopShell(selected: _selected, onSelected: _select, body: body)
        : MobileShell(selected: _selected, onSelected: _select, body: body);
  }
}
