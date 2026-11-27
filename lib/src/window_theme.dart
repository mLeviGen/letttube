import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class WindowTheme extends StatefulWidget {
  const WindowTheme({required this.child, super.key});

  final Widget child;

  @override
  State<WindowTheme> createState() => _WindowThemeState();
}

class _WindowThemeState extends State<WindowTheme> {
  static const _channel = MethodChannel('letttube/window');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final theme = Theme.of(context);
    _setCaption(
      theme.scaffoldBackgroundColor.toARGB32() & 0xffffff,
      theme.colorScheme.onSurface.toARGB32() & 0xffffff,
      theme.brightness == Brightness.dark,
    );
  }

  Future<void> _setCaption(int background, int foreground, bool dark) async {
    try {
      await _channel.invokeMethod<void>('setCaptionColors', [
        background,
        foreground,
        dark,
      ]);
    } on MissingPluginException {
      // The native channel is registered by the Windows runner.
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
