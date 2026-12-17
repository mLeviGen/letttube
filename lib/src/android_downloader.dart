import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:letttube_core/letttube_core.dart';
import 'package:path_provider/path_provider.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as youtube;

import 'desktop_downloader.dart' show DownloadFailure;
import 'export_options.dart';

class AndroidDownloadResult {
  const AndroidDownloadResult({required this.name, required this.location});

  final String name;
  final String location;
}

class AndroidDownloader {
  static const _channel = MethodChannel('app.lettcup.letttube/media');
  static const _maxBytes = 512 * 1024 * 1024;
  static const _networkTimeout = Duration(seconds: 20);
  static const _downloadTimeout = Duration(minutes: 8);
  static final _mediaExtension = RegExp(
    r'\.(mp4|m4a|aac)$',
    caseSensitive: false,
  );

  static bool get isAvailable => Platform.isAndroid;

  Future<void> _pending = Future<void>.value();
  _StagedSource? _staged;
  Timer? _stagedExpiry;
  void Function()? _cancelProbe;
  int _probeGeneration = 0;
  bool _disposed = false;

  Future<Duration?> lookupDuration(MediaRequest request) {
    final generation = _probeGeneration;
    return _enqueue(() async {
      if (_disposed || generation != _probeGeneration) return null;
      try {
        if (request.source == MediaSource.youtube) {
          // YouTube reports the duration in its metadata, so there is no need
          // to download the whole video (and a video whose streams cannot be
          // fetched still gets a trim range).
          final duration = await _youtubeDuration(request, generation);
          if (duration != null) return duration;
        }
        final source = await _stage(request, probeGeneration: generation);
        final milliseconds = await _channel.invokeMethod<int>('duration', {
          'path': source.file.path,
        });
        if (milliseconds == null || milliseconds <= 0) return null;
        return Duration(milliseconds: milliseconds);
      } on DownloadFailure {
        return null;
      } on PlatformException {
        return null;
      } on MissingPluginException {
        return null;
      }
    });
  }

  Future<AndroidDownloadResult> download(
    MediaRequest request, {
    ExportOptions? options,
  }) => _enqueue(() async {
    if (_disposed || !isAvailable) {
      throw const DownloadFailure('Експорт доступний у застосунку Android.');
    }

    final audioOnly = request.kind == MediaKind.audio;
    final format = audioOnly ? ExportFormat.m4a : ExportFormat.mp4;
    final export = options ?? ExportOptions(format: format);
    if (export.format != format ||
        export.height != null ||
        export.quality != VideoQuality.balanced ||
        export.videoKbps != 4000 ||
        export.audioKbps != 192) {
      throw const DownloadFailure(
        'Android зберігає відео в MP4 та аудіо в M4A з вихідною якістю.',
      );
    }
    final startMs = export.trim.start.inMilliseconds;
    final endMs = export.trim.end?.inMilliseconds;
    if (startMs < 0 || (endMs != null && endMs <= startMs)) {
      throw const DownloadFailure('Перевірте межі обрізання.');
    }

    final source = await _stage(request);
    try {
      final result = await _channel.invokeMapMethod<String, String>('export', {
        'path': source.file.path,
        'name': '${source.stem}.${format.name}',
        'audioOnly': audioOnly,
        'startMs': startMs,
        'endMs': endMs,
        'mute': !audioOnly && export.mute,
      });
      final name = result?['name'];
      final location = result?['location'];
      if (name == null ||
          name.isEmpty ||
          location == null ||
          location.isEmpty) {
        throw const DownloadFailure('Не вдалося отримати збережений файл.');
      }
      await _discardStaged();
      return AndroidDownloadResult(name: name, location: location);
    } on PlatformException catch (error) {
      final message = switch (error.code) {
        'source_missing' => 'Тимчасовий файл втрачено. Спробуйте ще раз.',
        'duration_unavailable' => 'Не вдалося визначити тривалість файлу.',
        'invalid_range' || 'empty_range' => 'Перевірте межі обрізання.',
        'missing_track' =>
          audioOnly
              ? 'У файлі немає аудіодоріжки.'
              : 'У файлі немає відеодоріжки.',
        'unsupported_media' || 'unsupported_codec' || 'unsupported_sample' =>
          'Android не підтримує цей формат медіа для експорту.',
        _ => 'Не вдалося зберегти файл.',
      };
      throw DownloadFailure(message);
    } on MissingPluginException {
      throw const DownloadFailure('Експорт Android недоступний.');
    }
  });

  static Future<void> open(String location) async {
    try {
      await _channel.invokeMethod<void>('open', {'location': location});
    } on PlatformException catch (error) {
      throw DownloadFailure(
        error.code == 'invalid_location'
            ? 'Адреса збереженого файлу недійсна.'
            : 'Не вдалося відкрити збережений файл.',
      );
    } on MissingPluginException {
      throw const DownloadFailure('Не вдалося відкрити файл.');
    }
  }

  Future<void> clearStagedSource() {
    _probeGeneration++;
    _cancelProbe?.call();
    return _enqueue(_discardStaged);
  }

  Future<void> dispose() {
    _disposed = true;
    return clearStagedSource();
  }

  Future<T> _enqueue<T>(Future<T> Function() operation) {
    final result = _pending.then((_) => operation());
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<_StagedSource> _stage(
    MediaRequest request, {
    int? probeGeneration,
  }) async {
    final current = _staged;
    if (current != null &&
        current.request.url == request.url &&
        current.request.kind == request.kind &&
        await current.file.exists()) {
      return current;
    }
    await _discardStaged();
    Directory? staging;
    try {
      final temporary = await getTemporaryDirectory();
      staging = await temporary.createTemp('letttube-source-');
      final isYouTube = request.source == MediaSource.youtube;
      final source = isYouTube
          ? await _stageYouTube(request, staging, probeGeneration)
          : await _downloadFile(request, staging, request.url, probeGeneration);
      _checkProbe(probeGeneration);
      _staged = source;
      _stagedExpiry = Timer(const Duration(minutes: 10), () {
        unawaited(
          _enqueue(() async {
            if (identical(_staged, source)) await _discardStaged();
          }),
        );
      });
      return source;
    } on DownloadFailure {
      if (staging != null) await _delete(staging);
      rethrow;
    } on Exception catch (error) {
      if (staging != null) await _delete(staging);
      if (error is FileSystemException ||
          error is MissingPlatformDirectoryException) {
        throw const DownloadFailure('Не вдалося записати тимчасовий файл.');
      }
      if (error is TimeoutException) {
        throw const DownloadFailure('Сервер не відповів вчасно.');
      }
      throw const DownloadFailure(
        'Не вдалося завантажити медіа за посиланням.',
      );
    }
  }

  static String? _youtubeId(Uri url) {
    final candidate = switch (url.pathSegments) {
      ['watch'] => url.queryParameters['v'],
      ['shorts' || 'embed' || 'live', final id] => id,
      [final id] when url.host == 'youtu.be' => id,
      _ => null,
    };
    return candidate != null && youtube.VideoId.validateVideoId(candidate)
        ? candidate
        : null;
  }

  Future<Duration?> _youtubeDuration(
    MediaRequest request,
    int probeGeneration,
  ) async {
    final id = _youtubeId(request.url);
    if (id == null) return null;
    final client = youtube.YoutubeExplode(httpClient: _YouTubeHttpClient());
    try {
      _checkProbe(probeGeneration);
      _cancelProbe = client.close;
      final video = await client.videos.get(id).timeout(_networkTimeout);
      final duration = video.duration;
      return duration == null || duration <= Duration.zero ? null : duration;
    } on DownloadFailure {
      rethrow;
    } catch (error) {
      debugPrint('LettTube YouTube metadata failed: ${error.runtimeType}');
      return null;
    } finally {
      _cancelProbe = null;
      client.close();
    }
  }

  /// YouTube clients to try in turn: a video blocked for one client is often
  /// still served to another.
  static final _youtubeClients = [
    youtube.YoutubeApiClient.androidSdkless,
    youtube.YoutubeApiClient.android,
    youtube.YoutubeApiClient.androidVr,
    youtube.YoutubeApiClient.ios,
  ];

  Future<_StagedSource> _stageYouTube(
    MediaRequest request,
    Directory staging,
    int? probeGeneration,
  ) async {
    final candidate = _youtubeId(request.url);
    if (candidate == null) {
      throw const DownloadFailure(
        'Вкажіть посилання на окремий ролик YouTube.',
      );
    }

    youtube.StreamManifest? manifest;
    for (final ytClient in _youtubeClients) {
      final client = youtube.YoutubeExplode(httpClient: _YouTubeHttpClient());
      try {
        _checkProbe(probeGeneration);
        if (probeGeneration != null) _cancelProbe = client.close;
        final next = await client.videos.streamsClient
            .getManifest(
              candidate,
              ytClients: [ytClient],
              requireWatchPage: false,
            )
            .timeout(_networkTimeout);
        if (_pickYouTubeStream(next, request.kind) != null) {
          manifest = next;
          break;
        }
      } on TimeoutException {
        rethrow;
      } on DownloadFailure {
        rethrow;
      } catch (error) {
        debugPrint('LettTube YouTube client failed: ${error.runtimeType}');
      } finally {
        _cancelProbe = null;
        client.close();
      }
    }
    if (manifest == null) {
      throw const DownloadFailure(
        'YouTube не повернув доступний потік для цього ролика.',
      );
    }

    final stream = _pickYouTubeStream(manifest, request.kind);
    if (stream == null) {
      throw const DownloadFailure(
        'Для цього ролика YouTube немає сумісного потоку MP4 або AAC.',
      );
    }
    return _downloadFile(
      request,
      staging,
      stream.url,
      probeGeneration,
      youtubeId: candidate,
      expectedBytes: stream.size.totalBytes,
    );
  }

  static youtube.StreamInfo? _pickYouTubeStream(
    youtube.StreamManifest manifest,
    MediaKind kind,
  ) {
    final muxed = manifest.muxed
        .where(
          (stream) =>
              _isCompatibleYouTubeAudio(stream) &&
              stream.videoCodec.startsWith('avc1'),
        )
        .sortByVideoQuality();
    final audioOnly =
        manifest.audioOnly
            .where(_isCompatibleYouTubeAudio)
            .where((stream) => stream.audioTrack?.audioIsDefault ?? true)
            .toList()
          ..sort((a, b) => b.bitrate.compareTo(a.bitrate));
    return kind == MediaKind.audio
        ? audioOnly.firstOrNull ?? muxed.firstOrNull
        : muxed.firstOrNull;
  }

  static bool _isCompatibleYouTubeAudio(youtube.AudioStreamInfo stream) =>
      stream.container == youtube.StreamContainer.mp4 &&
      stream.audioCodec.startsWith('mp4a.40.') &&
      stream.fragments.isEmpty;

  Future<_StagedSource> _downloadFile(
    MediaRequest request,
    Directory staging,
    Uri initialUrl,
    int? probeGeneration, {
    String? youtubeId,
    int? expectedBytes,
  }) async {
    _checkProbe(probeGeneration);
    if (expectedBytes != null) _checkSize(expectedBytes);
    final client = HttpClient()
      ..connectionTimeout = _networkTimeout
      ..autoUncompress = false;
    final deadline = Timer(_downloadTimeout, () => client.close(force: true));
    if (probeGeneration != null) {
      _cancelProbe = () => client.close(force: true);
    }
    try {
      final (url, response) = await _getMedia(client, initialUrl);
      final type = response.headers.contentType?.mimeType.toLowerCase();
      final initialName = initialUrl.pathSegments.lastOrNull ?? '';
      final redirectedName = url.pathSegments.lastOrNull ?? '';
      final filename =
          _mediaExtension.hasMatch(redirectedName) || initialName.isEmpty
          ? redirectedName
          : initialName;
      final extension = _mediaExtension
          .firstMatch(filename)
          ?.group(1)
          ?.toLowerCase();
      final container = switch (type) {
        'audio/aac' || 'audio/aacp' || 'audio/x-aac' => 'aac',
        'video/mp4' ||
        'audio/mp4' ||
        'application/mp4' ||
        'audio/m4a' ||
        'audio/x-m4a' => 'mp4',
        null || 'application/octet-stream' => extension,
        _ => null,
      };
      final aac = container == 'aac';
      if (youtubeId == null &&
          (container == null || (aac && request.kind == MediaKind.video))) {
        throw const DownloadFailure(
          'Потрібне пряме посилання на MP4, M4A або сумісний файл AAC.',
        );
      }
      final encoding = response.headers.value(
        HttpHeaders.contentEncodingHeader,
      );
      if (encoding != null && encoding.toLowerCase() != 'identity') {
        throw const DownloadFailure('Сервер повернув несумісний файл.');
      }
      final length = response.contentLength;
      if (length >= 0) _checkSize(length);
      final file = File.fromUri(
        staging.uri.resolve(aac ? 'source.aac' : 'source.mp4'),
      );
      final output = await file.open(mode: FileMode.writeOnly);
      var received = 0;
      try {
        await for (final chunk in response.timeout(_networkTimeout)) {
          _checkProbe(probeGeneration);
          received += chunk.length;
          _checkSize(received);
          await output.writeFrom(chunk);
        }
      } finally {
        await output.close();
      }
      if (received == 0 ||
          (length >= 0 && received != length) ||
          (expectedBytes != null &&
              expectedBytes > 0 &&
              received != expectedBytes)) {
        throw const DownloadFailure('Сервер повернув неповний медіафайл.');
      }
      final stem = youtubeId == null
          ? _cleanStem(filename.replaceFirst(_mediaExtension, ''))
          : 'YouTube [$youtubeId]';
      return _StagedSource(request, staging, file, stem);
    } finally {
      _cancelProbe = null;
      deadline.cancel();
      client.close(force: true);
    }
  }

  static Future<(Uri, HttpClientResponse)> _getMedia(
    HttpClient client,
    Uri initialUrl,
  ) async {
    var url = initialUrl;
    for (var redirects = 0; redirects <= 5; redirects++) {
      if ((url.scheme != 'http' && url.scheme != 'https') ||
          url.host.isEmpty ||
          url.authority.contains('@') ||
          (initialUrl.scheme == 'https' && url.scheme != 'https')) {
        throw const DownloadFailure('Сервер повернув неприпустиму адресу.');
      }
      final request = await client.getUrl(url).timeout(_networkTimeout);
      request.followRedirects = false;
      request.persistentConnection = false;
      request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      final response = await request.close().timeout(_networkTimeout);
      if (response.statusCode == HttpStatus.ok) return (url, response);
      if (const {301, 302, 303, 307, 308}.contains(response.statusCode)) {
        final location = response.headers.value(HttpHeaders.locationHeader);
        await response.listen(null).cancel();
        if (location != null) {
          url = url.resolve(location);
          continue;
        }
      }
      throw DownloadFailure(
        'Сервер повернув помилку HTTP ${response.statusCode}.',
      );
    }
    throw const DownloadFailure('Сервер повернув забагато перенаправлень.');
  }

  void _checkProbe(int? generation) {
    if (generation != null && generation != _probeGeneration) {
      throw const DownloadFailure('Визначення тривалості скасовано.');
    }
  }

  static void _checkSize(int bytes) {
    if (bytes > _maxBytes) {
      throw const DownloadFailure('Медіафайл перевищує ліміт 512 МіБ.');
    }
  }

  static String _cleanStem(String value) {
    final clean = value
        .replaceAll(RegExp(r'[\x00-\x1f\\/:*?"<>|\x7f]'), '_')
        .replaceAll(RegExp(r'^[.\s]+|[.\s]+$'), '');
    if (clean.isEmpty) return 'LettTube';
    return String.fromCharCodes(clean.runes.take(100));
  }

  Future<void> _discardStaged() async {
    _stagedExpiry?.cancel();
    _stagedExpiry = null;
    final source = _staged;
    _staged = null;
    if (source != null) await _delete(source.directory);
  }

  static Future<void> _delete(Directory directory) async {
    try {
      await directory.delete(recursive: true);
    } on FileSystemException {
      // Android can already have reclaimed the app cache.
    }
  }
}

class _StagedSource {
  const _StagedSource(this.request, this.directory, this.file, this.stem);

  final MediaRequest request;
  final Directory directory;
  final File file;
  final String stem;
}

class _YouTubeHttpClient extends youtube.YoutubeHttpClient {
  @override
  Map<String, String> get headers =>
      {...youtube.YoutubeHttpClient.defaultHeaders}..remove('cookie');
}
