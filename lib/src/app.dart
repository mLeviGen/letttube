import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:letthub_sdk/letthub_sdk.dart';
import 'package:letttube_core/letttube_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'android_downloader.dart';
import 'backdrop.dart';
import 'desktop_shell.dart';
import 'desktop_downloader.dart';
import 'destination.dart';
import 'export_options.dart';
import 'lettid_account.dart';
import 'lettid_settings.dart';
import 'library.dart';
import 'media_page.dart';
import 'mobile_shell.dart';
import 'motion.dart';
import 'theme.dart';
import 'window_theme.dart';

class LettTubeApp extends StatefulWidget {
  const LettTubeApp({
    this.preferences,
    this.downloader = const DesktopDownloader(),
    this.account,
    super.key,
  });

  final SharedPreferences? preferences;
  final DesktopDownloader downloader;
  final LettIdAccount? account;

  @override
  State<LettTubeApp> createState() => _LettTubeAppState();
}

class _LettTubeAppState extends State<LettTubeApp> with WidgetsBindingObserver {
  static const _themeKey = 'theme';
  static const _animationsKey = 'animations';
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  late final LettIdAccount _account;
  late final bool _ownsAccount;
  final _androidDownloader = AndroidDownloader.isAvailable
      ? AndroidDownloader()
      : null;
  LettTubeLibraryStore? _library;
  String? _accountId;
  int _accountGeneration = 0;

  late ThemeMode _theme = ThemeMode.values.firstWhere(
    (mode) => mode.name == widget.preferences?.getString(_themeKey),
    orElse: () => ThemeMode.system,
  );
  late bool _animations = widget.preferences?.getBool(_animationsKey) ?? true;

  @override
  void initState() {
    super.initState();
    _ownsAccount = widget.account == null;
    _account = (widget.account ?? LettIdAccount())
      ..addListener(_accountChanged);
    final preferences = widget.preferences;
    if (preferences != null) {
      final library = LettTubeLibraryStore(
        preferences,
        downloadsDirectory: () async {
          final downloader = widget.downloader;
          if (downloader.destination == null &&
              (!DesktopDownloader.isAvailable ||
                  (Platform.environment['USERPROFILE'] ?? '').isEmpty)) {
            return null;
          }
          return downloader.downloadDirectory;
        },
        remoteForUser: (userId) {
          if (_account.user?.id != userId ||
              _account.busy ||
              _account.client.currentTokens == null) {
            return null;
          }
          return _LettHubLibraryRemote(_account, userId);
        },
      );
      _library = library;
      unawaited(_runLibraryTask(library.initialize()));
    }
    WidgetsBinding.instance.addObserver(this);
    unawaited(_account.restore());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_account.revalidate());
  }

  void _accountChanged() {
    final userId = _account.user?.id;
    final library = _library;
    if (userId != _accountId) {
      final downloader = _androidDownloader;
      if (downloader != null) unawaited(downloader.clearStagedSource());
      setState(() {
        _accountId = userId;
        _accountGeneration++;
      });
      if (library != null) {
        unawaited(_runLibraryTask(library.attachAccount(userId)));
      }
    } else if (library != null &&
        userId != null &&
        !_account.busy &&
        !_account.offline) {
      unawaited(_runLibraryTask(library.sync()));
    }
  }

  Future<void> _runLibraryTask(
    Future<void> task, {
    int? accountGeneration,
  }) async {
    try {
      await task;
    } on Exception catch (error) {
      debugPrint('LettTube library operation failed: ${error.runtimeType}');
      if (!mounted ||
          (accountGeneration != null &&
              accountGeneration != _accountGeneration)) {
        return;
      }
      _messenger.currentState?.showSnackBar(
        const SnackBar(content: Text('Не вдалося оновити бібліотеку.')),
      );
    }
  }

  ExportCompletion? _startExport(MediaRequest request) {
    final library = _library;
    if (library == null) return null;
    final userId = _account.user?.id;
    final accountGeneration = _accountGeneration;
    final attachGuest = library.canAttachGuestToFirstAccount;
    return ({required displayName, required location}) async {
      final dot = displayName.lastIndexOf('.');
      final title = dot > 0 ? displayName.substring(0, dot) : displayName;
      await _runLibraryTask(
        library.recordExport(
          accountId: userId,
          attachGuestToFirstAccount: attachGuest,
          sourceUrl: request.url.toString(),
          title: title,
          localPath: location,
        ),
        accountGeneration: accountGeneration,
      );
    };
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _account.removeListener(_accountChanged);
    if (_ownsAccount) _account.dispose();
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
        downloader: widget.downloader,
        androidDownloader: _androidDownloader,
        account: _account,
        accountGeneration: _accountGeneration,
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
      ),
    );
  }
}

class _LettHubLibraryRemote implements LibraryRemote {
  const _LettHubLibraryRemote(this.account, this.userId);

  static const _document = 'library';
  final LettIdAccount account;
  final String userId;

  @override
  Future<LibraryRemoteDocument?> read() =>
      account.withConfirmedSession(userId, (client) async {
        try {
          final result = await client.getDoc(_document);
          final data = result.doc;
          if (data is! Map<String, dynamic>) {
            throw const FormatException('Invalid LettTube library document.');
          }
          return LibraryRemoteDocument(
            etag: result.version.toString(),
            data: data,
          );
        } on ApiException catch (error) {
          if (error.statusCode == 404) return null;
          rethrow;
        }
      });

  @override
  Future<LibraryRemoteDocument> write(
    Map<String, dynamic> data, {
    required String? expectedEtag,
  }) => account.withConfirmedSession(userId, (client) async {
    try {
      final version = await client.putDoc(
        name: _document,
        doc: data,
        ifMatchVersion: expectedEtag == null ? 0 : int.parse(expectedEtag),
      );
      return LibraryRemoteDocument(etag: version.toString(), data: data);
    } on ApiException catch (error) {
      if (error.statusCode == 409 || error.statusCode == 412) {
        throw const LibraryConflict();
      }
      rethrow;
    }
  });
}

class _Home extends StatefulWidget {
  const _Home({
    required this.downloader,
    required this.androidDownloader,
    required this.account,
    required this.accountGeneration,
    required this.library,
    required this.onExportStarted,
    required this.theme,
    required this.animations,
    required this.onThemeChanged,
    required this.onAnimationsChanged,
  });

  final ThemeMode theme;
  final DesktopDownloader downloader;
  final AndroidDownloader? androidDownloader;
  final LettIdAccount account;
  final int accountGeneration;
  final LettTubeLibraryStore? library;
  final ExportCompletion? Function(MediaRequest request) onExportStarted;
  final bool animations;
  final ValueChanged<ThemeMode> onThemeChanged;
  final ValueChanged<bool> onAnimationsChanged;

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

  @override
  Widget build(BuildContext context) {
    final duration = LettTubeMotion.durationOf(context, LettTubeMotion.normal);
    final theme = Theme.of(context);
    final accent = lettTubeAccent(theme.brightness, _selected);
    final background = theme.scaffoldBackgroundColor;
    final library = widget.library;
    final pages = <Destination, Widget>{
      Destination.video: MediaPage(
        key: _videoPage,
        kind: Destination.video.mediaKind!,
        downloader: widget.downloader,
        androidDownloader: widget.androidDownloader,
        onOpenAudio: _openAudio,
        accountGeneration: widget.accountGeneration,
        onExportStarted: widget.onExportStarted,
      ),
      Destination.audio: MediaPage(
        kind: Destination.audio.mediaKind!,
        downloader: widget.downloader,
        androidDownloader: widget.androidDownloader,
        audioDraft: _audioDraft,
        accountGeneration: widget.accountGeneration,
        onExportStarted: widget.onExportStarted,
      ),
      Destination.library: library == null
          ? const Center(child: Text('Не вдалося завантажити бібліотеку.'))
          : LettTubeLibraryPage(
              store: library,
              onOpenLink: _openLink,
              onOpenLocalFile: _openLocalFile,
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
          const Divider(),
          LettIdSettings(account: widget.account),
        ],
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
                      child: Center(
                        child: destination == Destination.library
                            ? ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 540,
                                ),
                                child: pages[destination],
                              )
                            : SingleChildScrollView(
                                primary: false,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 24,
                                ),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 540,
                                  ),
                                  child: pages[destination],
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

    final desktop = switch (defaultTargetPlatform) {
      TargetPlatform.windows ||
      TargetPlatform.macOS ||
      TargetPlatform.linux => true,
      _ => false,
    };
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
          DesktopShell(selected: _selected, onSelected: _select, body: body)
        else
          MobileShell(selected: _selected, onSelected: _select, body: body),
      ],
    );
  }
}
