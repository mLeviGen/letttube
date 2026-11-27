import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_shell.dart';
import 'destination.dart';
import 'media_page.dart';
import 'mobile_shell.dart';
import 'theme.dart';

class LettTubeApp extends StatefulWidget {
  const LettTubeApp({super.key});

  @override
  State<LettTubeApp> createState() => _LettTubeAppState();
}

class _LettTubeAppState extends State<LettTubeApp> {
  ThemeMode _theme = ThemeMode.system;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LettTube',
      debugShowCheckedModeBanner: false,
      theme: lettTubeTheme(Brightness.light),
      darkTheme: lettTubeTheme(Brightness.dark),
      themeMode: _theme,
      home: _Home(
        theme: _theme,
        onThemeChanged: (theme) => setState(() => _theme = theme),
      ),
    );
  }
}

class _Home extends StatefulWidget {
  const _Home({required this.theme, required this.onThemeChanged});

  final ThemeMode theme;
  final ValueChanged<ThemeMode> onThemeChanged;

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  Destination _selected = Destination.video;

  void _select(Destination destination) {
    setState(() => _selected = destination);
  }

  @override
  Widget build(BuildContext context) {
    final page = SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: IndexedStack(
            index: _selected.index,
            alignment: Alignment.center,
            sizing: StackFit.passthrough,
            children: [
              MediaPage(kind: Destination.video.mediaKind!),
              MediaPage(kind: Destination.audio.mediaKind!),
              const Column(
                children: [
                  Text('�?��?�����'),
                  SizedBox(height: 12),
                  Text('�����⠦���� 䠩�?� ���� �����.'),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('������������', textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  ListTile(
                    title: const Text('����'),
                    trailing: DropdownButton<ThemeMode>(
                      value: widget.theme,
                      items: const [
                        DropdownMenuItem(
                          value: ThemeMode.system,
                          child: Text('���⥬��'),
                        ),
                        DropdownMenuItem(
                          value: ThemeMode.light,
                          child: Text('��?⫠'),
                        ),
                        DropdownMenuItem(
                          value: ThemeMode.dark,
                          child: Text('�����'),
                        ),
                      ],
                      onChanged: (theme) {
                        if (theme != null) widget.onThemeChanged(theme);
                      },
                    ),
                  ),
                ],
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

    final body = Center(child: page);
    return desktop
        ? DesktopShell(selected: _selected, onSelected: _select, body: body)
        : MobileShell(selected: _selected, onSelected: _select, body: body);
  }
}
