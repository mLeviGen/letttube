import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:letttube_core/letttube_core.dart';

import 'android_downloader.dart';
import 'desktop_downloader.dart';
import 'destination.dart';
import 'export_options.dart';
import 'motion.dart';
import 'theme.dart';

typedef ExportCompletion = Future<void> Function({
  required String displayName,
  required String location,
});

class MediaPage extends StatefulWidget {
  const MediaPage({
    required this.kind,
    required this.downloader,
    this.androidDownloader,
    this.audioDraft,
    this.onOpenAudio,
    this.accountGeneration = 0,
    this.onExportStarted,
    super.key,
  });

  final MediaKind kind;
  final DesktopDownloader downloader;
  final AndroidDownloader? androidDownloader;
  final AudioDraft? audioDraft;
  final ValueChanged<AudioDraft>? onOpenAudio;
  final int accountGeneration;
  final ExportCompletion? Function(MediaRequest request)? onExportStarted;

  @override
  State<MediaPage> createState() => MediaPageState();
}

class MediaPageState extends State<MediaPage> {
  final _controller = TextEditingController();
  MediaTrim _trim = const MediaTrim();
  Duration? _duration;
  bool _lookingUpDuration = false;
  late ExportFormat _format = ExportOptions.defaults(widget.kind).format;
  int _height = 0;
  VideoQuality _quality = VideoQuality.balanced;
  int _videoKbps = 4000;
  int _audioKbps = 192;
  bool _mute = false;
  AudioDraft? _appliedDraft;
  String? _error;
  MediaRequest? _request;
  bool _downloading = false;
  ({String name, String location})? _savedFile;
  String? _downloadError;

  bool get _canExport =>
      widget.androidDownloader != null || DesktopDownloader.isAvailable;

  ExportFormat get _androidFormat =>
      widget.kind == MediaKind.video ? ExportFormat.mp4 : ExportFormat.m4a;

  void _clearStagedSource() {
    final downloader = widget.androidDownloader;
    if (downloader != null && _request != null) {
      unawaited(downloader.clearStagedSource());
    }
  }

  @override
  void didUpdateWidget(covariant MediaPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.accountGeneration != oldWidget.accountGeneration) {
      _savedFile = null;
      _downloadError = null;
      _lookingUpDuration = false;
    }
    _acceptAudioDraft();
  }

  void openLink(String link) {
    if (_downloading) {
      throw const DownloadFailure('Дочекайтеся завершення завантаження відео.');
    }
    _controller.text = link;
    _submit();
  }

  void _acceptAudioDraft() {
    final draft = widget.audioDraft;
    if (draft == null || identical(draft, _appliedDraft) || _downloading) {
      return;
    }
    _appliedDraft = draft;
    _controller.text = draft.url.toString();
    final request = MediaRequest.parse(_controller.text, kind: widget.kind);
    if (_request?.url != request.url) _clearStagedSource();
    _request = request;
    _trim = draft.trim;
    _duration = draft.duration;
    _lookingUpDuration = false;
    _error = null;
    _downloadError = null;
    _savedFile = null;
    if (_duration == null && _canExport) {
      _lookingUpDuration = true;
      _lookupDuration(request);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit({bool provideFeedback = false}) {
    try {
      final request = MediaRequest.parse(_controller.text, kind: widget.kind);
      if (request.url == _request?.url &&
          (_duration != null || _lookingUpDuration)) {
        return;
      }
      if (provideFeedback) {
        lettTubeSelectionFeedback();
        if (widget.androidDownloader != null) {
          FocusScope.of(context).unfocus();
        }
      }
      if (_request?.url != request.url) _clearStagedSource();
      setState(() {
        _error = null;
        _request = request;
        _duration = null;
        _trim = const MediaTrim();
        _lookingUpDuration = _canExport;
        _savedFile = null;
        _downloadError = null;
      });
      if (_lookingUpDuration) _lookupDuration(request);
    } on FormatException {
      _clearStagedSource();
      setState(() {
        _request = null;
        _lookingUpDuration = false;
        _error = 'Введіть повне посилання з http:// або https://.';
      });
    }
  }

  Future<void> _lookupDuration(MediaRequest request) async {
    final accountGeneration = widget.accountGeneration;
    Duration? duration;
    try {
      final androidDownloader = widget.androidDownloader;
      duration = androidDownloader == null
          ? await widget.downloader.lookupDuration(request)
          : await androidDownloader.lookupDuration(request);
    } on Exception catch (error) {
      debugPrint('LettTube duration lookup failed: $error');
    }
    if (!mounted ||
        !identical(request, _request) ||
        widget.accountGeneration != accountGeneration) {
      return;
    }
    setState(() {
      _duration = duration;
      _lookingUpDuration = false;
    });
  }

  Future<void> _download(MediaRequest request) async {
    if (_downloading || _lookingUpDuration) return;
    final accountGeneration = widget.accountGeneration;
    final recordExport = widget.onExportStarted?.call(request);
    lettTubeSelectionFeedback();
    final androidDownloader = widget.androidDownloader;
    final options = androidDownloader == null
        ? ExportOptions(
            format: _format,
            trim: _trim,
            height: _height == 0 ? null : _height,
            quality: _quality,
            videoKbps: _videoKbps,
            audioKbps: _audioKbps,
            mute: _mute,
          )
        : ExportOptions(format: _androidFormat, trim: _trim, mute: _mute);
    setState(() {
      _downloading = true;
      _downloadError = null;
      _savedFile = null;
    });
    try {
      final ({String name, String location}) saved;
      if (androidDownloader == null) {
        final file = await widget.downloader.download(
          request,
          options: options,
        );
        saved = (
          name: file.uri.pathSegments.last,
          location: file.absolute.path,
        );
      } else {
        final file = await androidDownloader.download(
          request,
          options: options,
        );
        saved = (name: file.name, location: file.location);
      }
      if (mounted && widget.accountGeneration == accountGeneration) {
        setState(() => _savedFile = saved);
      }
      await recordExport?.call(
        displayName: saved.name,
        location: saved.location,
      );
    } on DownloadFailure catch (error) {
      if (mounted && widget.accountGeneration == accountGeneration) {
        setState(() => _downloadError = error.message);
      }
    } on Exception catch (error) {
      debugPrint('LettTube download failed: $error');
      if (mounted && widget.accountGeneration == accountGeneration) {
        setState(() => _downloadError = 'Не вдалося завантажити файл.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _downloading = false;
          _acceptAudioDraft();
        });
      }
    }
  }

  Widget _choice<T>(
    String label,
    T selected,
    Map<T, String> values,
    ValueChanged<T> onChanged,
  ) => DropdownButtonFormField<T>(
    initialValue: selected,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
    ),
    isExpanded: true,
    items: [
      for (final entry in values.entries)
        DropdownMenuItem(value: entry.key, child: Text(entry.value)),
    ],
    onChanged: _downloading
        ? null
        : (value) {
            if (value != null) setState(() => onChanged(value));
          },
  );

  Widget _trimSlider() {
    final duration = _duration;
    if (duration == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text(
          _lookingUpDuration
              ? widget.androidDownloader == null
                    ? 'Визначаємо тривалість…'
                    : 'Завантажуємо джерело для визначення тривалості…'
              : 'Тривалість невідома. Доступне завантаження без обрізки.',
        ),
      );
    }

    final end = _trim.end ?? duration;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          children: [
            const Text('Обрізка'),
            Text('${_timestamp(_trim.start)} – ${_timestamp(end)}'),
          ],
        ),
        RangeSlider(
          key: const ValueKey('media-trim'),
          max: duration.inMilliseconds.toDouble(),
          values: RangeValues(
            _trim.start.inMilliseconds.toDouble(),
            end.inMilliseconds.toDouble(),
          ),
          semanticFormatterCallback: (value) =>
              _timestamp(Duration(milliseconds: value.round())),
          onChanged: _downloading
              ? null
              : (values) {
                  final start = Duration(milliseconds: values.start.round());
                  final finish = Duration(milliseconds: values.end.round());
                  if (finish <= start) return;
                  setState(() {
                    _trim = MediaTrim(
                      start: start,
                      end: finish == duration ? null : finish,
                    );
                  });
                },
        ),
      ],
    );
  }

  String _timestamp(Duration time) {
    final hours = time.inHours;
    final minutes = time.inMinutes.remainder(60);
    final seconds = time.inSeconds.remainder(60).toString().padLeft(2, '0');
    final fraction = time.inMilliseconds.remainder(1000);
    final prefix = hours == 0
        ? '$minutes'
        : '$hours:${minutes.toString().padLeft(2, '0')}';
    final decimals = fraction == 0
        ? ''
        : '.${fraction.toString().padLeft(3, '0').replaceFirst(RegExp(r'0+$'), '')}';
    return '$prefix:$seconds$decimals';
  }

  Widget _exportControls() {
    final video = widget.kind == MediaKind.video;
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 12.0;
        final width = constraints.maxWidth < 400
            ? constraints.maxWidth
            : (constraints.maxWidth - gap) / 2;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final control in [
              _choice('Формат', _format, {
                for (final item in ExportFormat.values.where(
                  (item) => item.isVideo == video,
                ))
                  item: item.label,
              }, (value) => _format = value),
              if (video) ...[
                _choice('Висота відео', _height, const {
                  0: 'Як у джерелі',
                  360: '360p',
                  480: '480p',
                  720: '720p',
                  1080: '1080p',
                  1440: '1440p',
                  2160: '2160p',
                }, (value) => _height = value),
                _choice('Якість відео', _quality, {
                  for (final item in VideoQuality.values) item: item.label,
                }, (value) => _quality = value),
                if (_quality == VideoQuality.bitrate)
                  _choice('Бітрейт відео', _videoKbps, {
                    for (final rate in [
                      750,
                      1500,
                      2500,
                      4000,
                      6000,
                      10000,
                      16000,
                    ])
                      rate: '$rate кбіт/с',
                  }, (value) => _videoKbps = value),
              ],
              if (!_mute && _format != ExportFormat.wav)
                _choice('Бітрейт аудіо', _audioKbps, {
                  for (final rate in [96, 128, 192, 256, 320])
                    rate: '$rate кбіт/с',
                }, (value) => _audioKbps = value),
              if (video)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Без звуку'),
                  value: _mute,
                  onChanged: _downloading
                      ? null
                      : (value) => setState(() => _mute = value),
                ),
            ])
              SizedBox(width: width, child: control),
          ],
        );
      },
    );
  }

  Widget _androidExportControls() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Формат · ${_androidFormat.label}'),
      if (widget.kind == MediaKind.video) ...[
        if (_duration != null)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Початок обрізки визначається ключовим кадром.'),
          ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Без звуку'),
          value: _mute,
          onChanged: _downloading
              ? null
              : (value) => setState(() => _mute = value),
        ),
      ],
    ],
  );

  Future<void> _showFile(({String name, String location}) file) async {
    final accountGeneration = widget.accountGeneration;
    try {
      final androidDownloader = widget.androidDownloader;
      if (androidDownloader == null) {
        await DesktopDownloader.showInFolder(File(file.location));
      } else {
        await AndroidDownloader.open(file.location);
      }
    } on Exception catch (error) {
      if (mounted && widget.accountGeneration == accountGeneration) {
        setState(() {
          _downloadError = error is DownloadFailure
              ? error.message
              : 'Не вдалося відкрити файл.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final video = widget.kind == MediaKind.video;
    final accent = lettTubeAccent(
      theme.brightness,
      video ? Destination.video : Destination.audio,
    );
    final request = _request;
    final saved = _savedFile;
    final downloadError = _downloadError;
    final shape = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide.none,
    );

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              video ? 'ЗНАЙТИ ВІДЕО' : 'ЗНАЙТИ АУДІО',
              style: theme.textTheme.titleLarge?.copyWith(
                color: accent,
                fontWeight: FontWeight.bold,
                letterSpacing: .6,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('media-url'),
              controller: _controller,
              readOnly: _downloading,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.search,
              autocorrect: false,
              onSubmitted: (_) {
                if (!_downloading) _submit(provideFeedback: true);
              },
              onChanged: (_) {
                if (_error != null || _request != null) {
                  _clearStagedSource();
                  setState(() {
                    _error = null;
                    _request = null;
                    _lookingUpDuration = false;
                    _savedFile = null;
                    _downloadError = null;
                  });
                }
              },
              decoration: InputDecoration(
                labelText: 'Посилання на відео або аудіо',
                floatingLabelBehavior: FloatingLabelBehavior.always,
                hintText: 'https://example.com/…',
                filled: true,
                fillColor: theme.colorScheme.surfaceContainerHighest,
                border: shape,
                focusedBorder: shape.copyWith(
                  borderSide: BorderSide(color: accent),
                ),
                errorText: _error,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                suffixIcon: IconButton(
                  tooltip: 'Перевірити посилання',
                  onPressed: _downloading
                      ? null
                      : () => _submit(provideFeedback: true),
                  icon: Icon(Icons.search, color: accent),
                ),
              ),
            ),
            AnimatedSwitcher(
              duration: LettTubeMotion.durationOf(
                context,
                LettTubeMotion.normal,
              ),
              switchInCurve: LettTubeMotion.curve,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) => SizeTransition(
                alignment: Alignment.topCenter,
                sizeFactor: animation,
                child: FadeTransition(opacity: animation, child: child),
              ),
              child: request == null
                  ? null
                  : Padding(
                      padding: const EdgeInsets.only(top: 18),
                      child: Semantics(
                        liveRegion: true,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.link, color: accent),
                              title: Text(
                                request.source.label ?? request.url.host,
                              ),
                              subtitle: saved != null
                                  ? Text(saved.name)
                                  : _canExport
                                  ? null
                                  : const Text(
                                      'Завантаження доступне на Android і Windows.',
                                    ),
                            ),
                            if (_canExport) ...[
                              _trimSlider(),
                              const SizedBox(height: 8),
                              if (widget.androidDownloader == null)
                                _exportControls()
                              else
                                _androidExportControls(),
                              const SizedBox(height: 16),
                            ],
                            if (_downloading)
                              const LinearProgressIndicator(
                                semanticsLabel: 'Завантаження',
                              ),
                            if (downloadError != null)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                child: Text(
                                  downloadError,
                                  style: TextStyle(
                                    color: theme.colorScheme.error,
                                  ),
                                ),
                              ),
                            Wrap(
                              alignment: WrapAlignment.end,
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (widget.onOpenAudio case final openAudio?)
                                  TextButton.icon(
                                    onPressed: _lookingUpDuration
                                        ? null
                                        : () => openAudio(
                                            AudioDraft(
                                              request.url,
                                              _trim,
                                              _duration,
                                            ),
                                          ),
                                    icon: const Icon(Icons.graphic_eq),
                                    label: const Text('До аудіо'),
                                  ),
                                if (saved != null)
                                  TextButton.icon(
                                    onPressed: () => _showFile(saved),
                                    icon: const Icon(Icons.folder_open),
                                    label: const Text('Показати файл'),
                                  ),
                                if (_canExport)
                                  FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: accent,
                                      foregroundColor:
                                          theme.colorScheme.onPrimary,
                                    ),
                                    onPressed:
                                        _downloading || _lookingUpDuration
                                        ? null
                                        : () => _download(request),
                                    icon: const Icon(Icons.download),
                                    label: const Text('Завантажити'),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
