import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:letttube_core/letttube_core.dart';

import 'android_downloader.dart';
import 'desktop_downloader.dart';
import 'destination.dart';
import 'export_options.dart';
import 'l10n.dart';
import 'motion.dart';
import 'theme.dart';
import 'ui.dart';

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
        _error = tr('Введіть повне посилання з http:// або https://.');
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
        setState(() => _downloadError = tr(error.message));
      }
    } on Exception catch (error) {
      debugPrint('LettTube download failed: $error');
      if (mounted && widget.accountGeneration == accountGeneration) {
        setState(() => _downloadError = tr('Не вдалося завантажити файл.'));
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
    decoration: InputDecoration(labelText: label),
    borderRadius: BorderRadius.circular(14),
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
        padding: const EdgeInsets.all(kCardInset),
        child: Row(
          children: [
            if (_lookingUpDuration) ...[
              SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: context.lt.dim,
                ),
              ),
              const SizedBox(width: 12),
            ] else ...[
              Icon(Icons.info_outline_rounded, color: context.lt.quiet),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(
                _lookingUpDuration
                    ? widget.androidDownloader == null
                          ? tr('Визначаємо тривалість…')
                          : tr(
                              'Завантажуємо джерело для визначення тривалості…',
                            )
                    : tr(
                        'Тривалість невідома. Доступне завантаження без обрізки.',
                      ),
                style: TextStyle(color: context.lt.dim),
              ),
            ),
          ],
        ),
      );
    }

    final end = _trim.end ?? duration;
    final lt = context.lt;
    return Padding(
      padding: const EdgeInsets.fromLTRB(kCardInset, 14, kCardInset, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            children: [
              Text(
                '${_timestamp(_trim.start)} – ${_timestamp(end)}',
                style: TextStyle(
                  color: lt.ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                trOfDuration(_timestamp(duration)),
                style: TextStyle(color: lt.dim),
              ),
            ],
          ),
          const SizedBox(height: 4),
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
      ),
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
    return Padding(
      padding: const EdgeInsets.all(kCardInset),
      child: LayoutBuilder(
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
                _choice(tr('Формат'), _format, {
                  for (final item in ExportFormat.values.where(
                    (item) => item.isVideo == video,
                  ))
                    item: tr(item.label),
                }, (value) => _format = value),
                if (video) ...[
                  _choice(tr('Висота відео'), _height, {
                    0: tr('Як у джерелі'),
                    360: '360p',
                    480: '480p',
                    720: '720p',
                    1080: '1080p',
                    1440: '1440p',
                    2160: '2160p',
                  }, (value) => _height = value),
                  _choice(tr('Якість відео'), _quality, {
                    for (final item in VideoQuality.values)
                      item: tr(item.label),
                  }, (value) => _quality = value),
                  if (_quality == VideoQuality.bitrate)
                    _choice(tr('Бітрейт відео'), _videoKbps, {
                      for (final rate in [
                        750,
                        1500,
                        2500,
                        4000,
                        6000,
                        10000,
                        16000,
                      ])
                        rate: trKbps(rate),
                    }, (value) => _videoKbps = value),
                ],
                if (!_mute && _format != ExportFormat.wav)
                  _choice(tr('Бітрейт аудіо'), _audioKbps, {
                    for (final rate in [96, 128, 192, 256, 320])
                      rate: trKbps(rate),
                  }, (value) => _audioKbps = value),
                if (video)
                  SwitchListTile(
                    contentPadding: const EdgeInsets.only(left: 4),
                    title: Text(tr('Без звуку')),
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
      ),
    );
  }

  Widget _androidExportControls() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ListTile(
        leading: const Icon(Icons.movie_creation_outlined),
        title: Text(tr('Формат')),
        trailing: Text(
          _androidFormat.label,
          style: TextStyle(color: context.lt.ink, fontWeight: FontWeight.w700),
        ),
      ),
      if (widget.kind == MediaKind.video) ...[
        const Divider(indent: 56),
        SwitchListTile(
          secondary: const Icon(Icons.volume_off_outlined),
          title: Text(tr('Без звуку')),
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
              ? tr(error.message)
              : tr('Не вдалося відкрити файл.');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lt = context.lt;
    final video = widget.kind == MediaKind.video;
    final accent = lettTubeAccent(
      lt.brightness,
      video ? Destination.video : Destination.audio,
    );
    final request = _request;
    final saved = _savedFile;
    final downloadError = _downloadError;
    final duration = LettTubeMotion.durationOf(context, LettTubeMotion.normal);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(
          video ? tr('Знайти відео') : tr('Знайти аудіо'),
          first: true,
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(kCardInset),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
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
                    hintText: tr('Вставте посилання на відео або аудіо'),
                    prefixIcon: Icon(Icons.link_rounded, color: lt.quiet),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: accent, width: 1.5),
                    ),
                    errorText: _error,
                    suffixIcon: Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: IconButton(
                        tooltip: tr('Перевірити посилання'),
                        onPressed: _downloading
                            ? null
                            : () => _submit(provideFeedback: true),
                        icon: Icon(Icons.search_rounded, color: accent),
                      ),
                    ),
                  ),
                ),
                AnimatedSwitcher(
                  duration: duration,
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
                          padding: const EdgeInsets.only(top: 14),
                          child: _SourceRow(
                            title: request.source.label ?? request.url.host,
                            subtitle: saved != null
                                ? saved.name
                                : _canExport
                                ? request.url.toString()
                                : tr(
                                    'Завантаження доступне на Android і Windows.',
                                  ),
                            accent: accent,
                            done: saved != null,
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
        AnimatedSwitcher(
          duration: duration,
          switchInCurve: LettTubeMotion.curve,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => SizeTransition(
            alignment: Alignment.topCenter,
            sizeFactor: animation,
            child: FadeTransition(opacity: animation, child: child),
          ),
          child: request == null
              ? null
              : Semantics(
                  liveRegion: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_canExport) ...[
                        SectionLabel(tr('Фрагмент')),
                        Card(child: _trimSlider()),
                        SectionLabel(tr('Експорт')),
                        Card(
                          child: widget.androidDownloader == null
                              ? _exportControls()
                              : _androidExportControls(),
                        ),
                        if (widget.androidDownloader != null &&
                            video &&
                            _duration != null)
                          SectionHint(
                            tr('Початок обрізки визначається ключовим кадром.'),
                          ),
                      ],
                      const SizedBox(height: 20),
                      if (_downloading)
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            kTextInset,
                            0,
                            kTextInset,
                            16,
                          ),
                          child: LinearProgressIndicator(
                            minHeight: 6,
                            semanticsLabel: tr('Завантаження'),
                          ),
                        ),
                      if (downloadError != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            kTextInset,
                            0,
                            kTextInset,
                            12,
                          ),
                          child: Text(
                            downloadError,
                            style: TextStyle(color: lt.error),
                          ),
                        ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (_canExport)
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: accent,
                                foregroundColor: lt.darkInk,
                              ),
                              onPressed: _downloading || _lookingUpDuration
                                  ? null
                                  : () => _download(request),
                              icon: const Icon(Icons.download_rounded),
                              label: Text(tr('Завантажити')),
                            ),
                          if (saved != null)
                            OutlinedButton.icon(
                              onPressed: () => _showFile(saved),
                              icon: const Icon(Icons.folder_open_rounded),
                              label: Text(tr('Показати файл')),
                            ),
                          if (widget.onOpenAudio case final openAudio?)
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                foregroundColor: lt.audio,
                              ),
                              onPressed: _lookingUpDuration
                                  ? null
                                  : () => openAudio(
                                      AudioDraft(request.url, _trim, _duration),
                                    ),
                              icon: const Icon(Icons.graphic_eq_rounded),
                              label: Text(tr('До аудіо')),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

class _SourceRow extends StatelessWidget {
  const _SourceRow({
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.done,
  });

  final String title;
  final String subtitle;
  final Color accent;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final lt = context.lt;
    return Row(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: lettTubeAccentWash(lt.raised, accent, opacity: .2),
            borderRadius: BorderRadius.circular(12),
          ),
          child: SizedBox.square(
            dimension: 40,
            child: Icon(
              done ? Icons.check_rounded : Icons.play_arrow_rounded,
              color: accent,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: lt.ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: lt.dim, fontSize: 12.5),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
