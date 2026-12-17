import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:letttube_core/letttube_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'android_downloader.dart';
import 'backdrop.dart';
import 'desktop_downloader.dart';
import 'desktop_shell.dart';
import 'destination.dart';
import 'export_options.dart';
import 'l10n.dart';
import 'library.dart';
import 'media_page.dart';
import 'mobile_shell.dart';
import 'motion.dart';
import 'settings_page.dart';
import 'theme.dart';
import 'ui.dart';
import 'window_theme.dart';

class LettTubeApp extends StatefulWidget {
  const LettTubeApp({
    this.preferences,
    this.downloader = const DesktopDownloader(),
    super.key,
  });

  final SharedPreferences? preferences;
  final DesktopDownloader downloader;

  @override
  State<LettTubeApp> createState() => _LettTubeAppState();
}

class _LettTubeAppState extends State<LettTubeApp> {
  static const _themeKey = 'theme';
  static const _animationsKey = 'animations';
  static const _languageKey = 'language';
  static const _vibrationKey = 'vibration';
  static const _railCenteredKey = 'railCentered';
  static const _downloadFolderKey = 'downloadFolder';
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  final _androidDownloader = AndroidDownloader.isAvailable
      ? AndroidDownloader()
      : null;
  LettTubeLibraryStore? _library;

  late ThemeMode _theme = ThemeMode.values.firstWhere(
    (mode) => mode.name == widget.preferences?.getString(_themeKey),
    orElse: () => ThemeMode.system,
  );
  late bool _animations = widget.preferences?.getBool(_animationsKey) ?? true;
  late bool _railCentered =
      widget.preferences?.getBool(_railCenteredKey) ?? false;
  late String? _downloadFolder = widget.preferences?.getString(
    _downloadFolderKey,
  );

  /// The downloader with the folder chosen in settings, if any.
  DesktopDownloader get _downloader {
    final folder = _downloadFolder;
    final base = widget.downloader;
    if (folder == null ||
        folder.isEmpty ||
        base.destination != null ||
        base.runtimeType != DesktopDownloader) {
      return base;
    }
    return DesktopDownloader(destination: Directory(folder));
  }

  @override
  void initState() {
    super.initState();
    LettTubeL10n.setMode(
      LettTubeL10n.normalize(widget.preferences?.getString(_languageKey)),
    );
    LettTubeHaptics.level = LettTubeHaptics.normalize(
      widget.preferences?.getString(_vibrationKey),
    );
    final preferences = widget.preferences;
    if (preferences != null) {
      final library = LettTubeLibraryStore(
        preferences,
        downloadsDirectory: () async {
          final downloader = _downloader;
          if (downloader.destination == null &&
              (!DesktopDownloader.isAvailable ||
                  (Platform.environment['USERPROFILE'] ?? '').isEmpty)) {
            return null;
          }
          return downloader.downloadDirectory;
        },
        remoteForUser: (_) => null,
      );
      _library = library;
      unawaited(_runLibraryTask(library.initialize()));
    }
  }

  Future<void> _runLibraryTask(Future<void> task) async {
    try {
      await task;
    } on Exception catch (error) {
      debugPrint('LettTube library operation failed: ${error.runtimeType}');
      if (!mounted) return;
      _messenger.currentState?.showSnackBar(
        SnackBar(content: Text(tr('Не вдалося оновити бібліотеку.'))),
      );
    }
  }

  ExportCompletion? _startExport(MediaRequest request) {
    final library = _library;
    if (library == null) return null;
    return ({required displayName, required location}) async {
      final dot = displayName.lastIndexOf('.');
      final title = dot > 0 ? displayName.substring(0, dot) : displayName;
      await _runLibraryTask(
        library.recordExport(
          accountId: null,
          attachGuestToFirstAccount: false,
          sourceUrl: request.url.toString(),
          title: title,
          localPath: location,
        ),
      );
    };
  }

  @override
  void dispose() {
    final downloader = _androidDownloader;
    if (downloader != null) unawaited(downloader.dispose());
    _library?.dispose();
    super.dispose();
  }

  Future<void> _save(Future<bool>? write) async {
    try {
      if (await write == true) return;
    } on Exception catch (error) {
      debugPrint('Unable to save LettTube preferences: $error');
    }
    _messenger.currentState?.showSnackBar(
      SnackBar(content: Text(tr('Не вдалося зберегти налаштування.'))),
    );
  }

  void _setLanguage(String mode) {
    LettTubeL10n.setMode(mode);
    setState(() {});
    LettTubeL10n.rebuildAll(context);
    _save(widget.preferences?.setString(_languageKey, LettTubeL10n.mode));
  }

  void _setVibration(String level) {
    setState(() => LettTubeHaptics.level = LettTubeHaptics.normalize(level));
    LettTubeHaptics.tap();
    _save(widget.preferences?.setString(_vibrationKey, LettTubeHaptics.level));
  }

  void _setRailCentered(bool centered) {
    setState(() => _railCentered = centered);
    _save(widget.preferences?.setBool(_railCenteredKey, centered));
  }

  void _setDownloadFolder(String? folder) {
    setState(() => _downloadFolder = folder);
    final preferences = widget.preferences;
    if (preferences == null) return;
    _save(
      folder == null
          ? preferences.remove(_downloadFolderKey)
          : preferences.setString(_downloadFolderKey, folder),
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
        downloader: _downloader,
        customDownloadsFolder: _downloadFolder != null,
        onDownloadFolderChanged: _setDownloadFolder,
        railCentered: _railCentered,
        onRailCenteredChanged: _setRailCentered,
        androidDownloader: _androidDownloader,
        library: _library,
        onExportStarted: _startExport,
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
        language: LettTubeL10n.mode,
        onLanguageChanged: _setLanguage,
        vibration: LettTubeHaptics.level,
        onVibrationChanged: _setVibration,
      ),
    );
  }
}

class _Home extends StatefulWidget {
  const _Home({
    required this.downloader,
    required this.androidDownloader,
    required this.library,
    required this.onExportStarted,
    required this.theme,
    required this.animations,
    required this.onThemeChanged,
    required this.onAnimationsChanged,
    required this.language,
    required this.onLanguageChanged,
    required this.vibration,
    required this.onVibrationChanged,
    required this.customDownloadsFolder,
    required this.onDownloadFolderChanged,
    required this.railCentered,
    required this.onRailCenteredChanged,
  });

  final ThemeMode theme;
  final DesktopDownloader downloader;
  final AndroidDownloader? androidDownloader;
  final LettTubeLibraryStore? library;
  final ExportCompletion? Function(MediaRequest request) onExportStarted;
  final bool animations;
  final ValueChanged<ThemeMode> onThemeChanged;
  final ValueChanged<bool> onAnimationsChanged;
  final String language;
  final ValueChanged<String> onLanguageChanged;
  final String vibration;
  final ValueChanged<String> onVibrationChanged;
  final bool customDownloadsFolder;
  final ValueChanged<String?> onDownloadFolderChanged;
  final bool railCentered;
  final ValueChanged<bool> onRailCenteredChanged;

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  final _videoPage = GlobalKey<MediaPageState>();
  Destination _selected = Destination.video;
  AudioDraft? _audioDraft;

  void _openAudio(AudioDraft draft) {
    lettTubeSelectionFeedback();
    FocusScope.of(context).unfocus();
    setState(() {
      _audioDraft = draft;
      _selected = Destination.audio;
    });
  }

  void _select(Destination destination) {
    if (_selected == destination) return;
    lettTubeSelectionFeedback();
    FocusScope.of(context).unfocus();
    setState(() => _selected = destination);
  }

  Future<void> _openLink(String url) async {
    _videoPage.currentState!.openLink(url);
    _select(Destination.video);
  }

  Future<void> _openLocalFile(String path) async {
    final androidDownloader = widget.androidDownloader;
    if (androidDownloader != null && Uri.tryParse(path)?.scheme == 'content') {
      await AndroidDownloader.open(path);
      return;
    }
    final file = File(path);
    if (!await file.exists()) {
      throw const DownloadFailure('Файл недоступний на цьому пристрої.');
    }
    if (!DesktopDownloader.isAvailable) {
      throw const DownloadFailure(
        'Не вдалося відкрити файл на цьому пристрої.',
      );
    }
    await Process.start('explorer.exe', [
      file.absolute.path,
    ], mode: ProcessStartMode.detached);
  }

  /// The downloads folder, or null where it cannot be resolved. Never throw
  /// from build: on Android there is no USERPROFILE, and an exception here
  /// leaves the app on a blank screen.
  Directory? _downloadsFolderOrNull() {
    if (!DesktopDownloader.isAvailable) return null;
    try {
      return widget.downloader.downloadDirectory;
    } on DownloadFailure {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final duration = LettTubeMotion.durationOf(context, LettTubeMotion.normal);
    final theme = Theme.of(context);
    final accent = lettTubeAccent(theme.brightness, _selected);
    final background = theme.scaffoldBackgroundColor;
    final library = widget.library;
    final desktop = switch (defaultTargetPlatform) {
      TargetPlatform.windows ||
      TargetPlatform.macOS ||
      TargetPlatform.linux => true,
      _ => false,
    };
    final pages = <Destination, Widget>{
      Destination.video: MediaPage(
        key: _videoPage,
        kind: Destination.video.mediaKind!,
        downloader: widget.downloader,
        androidDownloader: widget.androidDownloader,
        onOpenAudio: _openAudio,
        onExportStarted: widget.onExportStarted,
      ),
      Destination.audio: MediaPage(
        kind: Destination.audio.mediaKind!,
        downloader: widget.downloader,
        androidDownloader: widget.androidDownloader,
        audioDraft: _audioDraft,
        onExportStarted: widget.onExportStarted,
      ),
      Destination.library: library == null
          ? SectionHint(tr('Не вдалося завантажити бібліотеку.'))
          : LettTubeLibraryPage(
              store: library,
              onOpenLink: _openLink,
              onOpenLocalFile: _openLocalFile,
            ),
      Destination.settings: LettTubeSettingsPage(
        theme: widget.theme,
        onThemeChanged: widget.onThemeChanged,
        animations: widget.animations,
        onAnimationsChanged: widget.onAnimationsChanged,
        language: widget.language,
        onLanguageChanged: widget.onLanguageChanged,
        vibration: widget.vibration,
        onVibrationChanged: widget.onVibrationChanged,
        downloadsFolder: desktop ? _downloadsFolderOrNull() : null,
        customDownloadsFolder: widget.customDownloadsFolder,
        onDownloadFolderChanged: widget.onDownloadFolderChanged,
        railCentered: desktop ? widget.railCentered : null,
        onRailCenteredChanged: widget.onRailCenteredChanged,
      ),
    };
    final body = Stack(
      fit: StackFit.expand,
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
                        : Offset(
                            destination.index < _selected.index ? -.04 : .04,
                            0,
                          ),
                    duration: duration,
                    curve: LettTubeMotion.curve,
                    child: TickerMode(
                      enabled: destination == _selected,
                      // The scroll view spans the whole page so its
                      // scrollbar sits at the right edge of the window.
                      child: SingleChildScrollView(
                        primary: false,
                        padding: EdgeInsets.fromLTRB(
                          kPageGutter,
                          desktop ? 8 : 16,
                          kPageGutter,
                          desktop ? 32 : 24,
                        ),
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              maxWidth: kContentMaxWidth,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                PageHeader(
                                  title: tr(destination.label),
                                  subtitle: _subtitle(destination),
                                ),
                                pages[destination]!,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: LettTubeBackdrop(
            background: background,
            glow: lettTubeAccentWash(background, accent, opacity: .08),
          ),
        ),
        if (desktop)
          DesktopShell(
            selected: _selected,
            onSelected: _select,
            body: body,
            railCentered: widget.railCentered,
          )
        else
          MobileShell(selected: _selected, onSelected: _select, body: body),
      ],
    );
  }
}

String? _subtitle(Destination destination) => switch (destination) {
  Destination.video => tr('Вставте посилання, оберіть фрагмент і формат.'),
  Destination.audio => tr('Збережіть звукову доріжку з відео чи аудіо.'),
  Destination.library => tr('Історія експорту та плейлисти.'),
  Destination.settings => null,
};
