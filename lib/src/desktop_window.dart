import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Window controls for the frameless Windows runner (see
/// windows/runner/flutter_window.cpp). Calls are ignored elsewhere.
abstract final class DesktopWindow {
  static const _channel = MethodChannel('letttube/window');

  /// Whether the native caption is hidden and Flutter draws the title bar.
  static bool get customFrame =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  static final maximized = ValueNotifier<bool>(false);
  static bool _listening = false;

  static void listen() {
    if (_listening || !customFrame) return;
    _listening = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'maximizedChanged' && call.arguments is bool) {
        maximized.value = call.arguments as bool;
      }
    });
    _invoke<bool>('isMaximized').then((value) {
      if (value != null) maximized.value = value;
    });
  }

  static Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (error) {
      debugPrint('LettTube window call $method failed: ${error.message}');
      return null;
    }
  }

  static Future<void> minimize() => _invoke<void>('minimize');
  static Future<void> maximizeToggle() => _invoke<void>('maximizeToggle');
  static Future<void> close() => _invoke<void>('close');
  static Future<void> startDrag() => _invoke<void>('startDrag');
  static Future<void> setAlwaysOnTop(bool enabled) =>
      _invoke<void>('setAlwaysOnTop', enabled);
  static Future<String?> pickFolder(String? start) =>
      _invoke<String>('pickFolder', start);
  static Future<void> openFolder(String path) =>
      _invoke<void>('openFolder', path);
}
