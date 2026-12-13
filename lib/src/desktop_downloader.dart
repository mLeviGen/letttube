import 'dart:convert';
import 'dart:io';

import 'package:letttube_core/letttube_core.dart';

import 'export_options.dart';

class DownloadFailure implements Exception {
  const DownloadFailure(this.message);

  final String message;
}

class DesktopDownloader {
  const DesktopDownloader({this.destination});

  final Directory? destination;

  static bool get isAvailable => Platform.isWindows;

  Directory get downloadDirectory => destination ?? _downloadFolder();

  Future<Duration?> lookupDuration(MediaRequest request) async {
    final url = request.url.toString();
    final metadata = await _runYtDlp([
      '--socket-timeout',
      '10',
      '--extractor-retries',
      '0',
      '--retries',
      '0',
      '--skip-download',
      '--print',
      '%(duration)j',
      '--',
      url,
    ]);
    if (metadata.exitCode == 0) {
      final duration = _durationFromOutput(metadata.stdout as String);
      if (duration != null) return duration;
    }

    // The generic yt-dlp extractor can omit duration for direct media URLs.
    const directFormats = {
      '.mp4',
      '.webm',
      '.mov',
      '.mkv',
      '.avi',
      '.mp3',
      '.m4a',
      '.aac',
      '.wav',
      '.flac',
      '.opus',
      '.ogg',
    };
    final path = request.url.path.toLowerCase();
    if (!directFormats.any(path.endsWith)) return null;
    try {
      final probe = await Process.run('ffprobe.exe', [
        '-v',
        'error',
        '-rw_timeout',
        '10000000',
        '-protocol_whitelist',
        'http,https,tcp,tls,httpproxy',
        '-show_entries',
        'format=duration',
        '-of',
        'default=noprint_wrappers=1:nokey=1',
        url,
      ]);
      return probe.exitCode == 0
          ? _durationFromOutput(probe.stdout as String)
          : null;
    } on ProcessException {
      return null;
    }
  }

  static Duration? _durationFromOutput(String output) {
    final seconds = double.tryParse(output.trim());
    if (seconds == null || !seconds.isFinite || seconds <= 0 || seconds > 1e9) {
      return null;
    }
    final milliseconds = (seconds * 1000).round();
    return milliseconds > 0 ? Duration(milliseconds: milliseconds) : null;
  }

  Future<File> download(MediaRequest request, {ExportOptions? options}) async {
    final export = options ?? ExportOptions.defaults(request.kind);
    if (export.format.isVideo != (request.kind == MediaKind.video)) {
      throw const DownloadFailure(
        'Цей формат не підходить для вибраної вкладки.',
      );
    }
    final folder = downloadDirectory;
    await folder.create(recursive: true);
    final staging = await folder.createTemp('.letttube-');

    try {
      final result = await _runDownloader(staging, request, export);
      final stderr = result.stderr as String;
      if (result.exitCode != 0) {
        final lines = const LineSplitter().convert(stderr);
        final error = lines.reversed.where((line) => line.startsWith('ERROR:'));
        throw DownloadFailure(
          error.isEmpty
              ? 'Завантаження не вдалося.'
              : error.first.substring('ERROR:'.length).trim(),
        );
      }

      final outputs = const LineSplitter()
          .convert(result.stdout as String)
          .where((line) => line.startsWith('"'))
          .map((line) => jsonDecode(line) as String)
          .toList();
      if (outputs.length != 1) {
        throw const DownloadFailure('Не вдалося визначити вихідний файл.');
      }

      final downloaded = File(outputs.single);
      final name = downloaded.uri.pathSegments.last;
      final expectedFile = File.fromUri(
        staging.uri.resolveUri(Uri(pathSegments: [name])),
      );
      if (downloaded.absolute.path != expectedFile.absolute.path ||
          !await downloaded.exists()) {
        throw const DownloadFailure('Не вдалося знайти завантажений файл.');
      }

      final dot = name.lastIndexOf('.');
      final stem = dot > 0 ? name.substring(0, dot) : name;
      final filename = '$stem.${export.format.name}';
      final output = File.fromUri(
        staging.uri.resolve('export.${export.format.name}'),
      );
      await _encode(downloaded, output, export);
      return await _publish(output, folder, filename, stem.length);
    } finally {
      await staging.delete(recursive: true);
    }
  }

  Directory _downloadFolder() {
    final profile = Platform.environment['USERPROFILE'];
    if (profile == null || profile.isEmpty) {
      throw const DownloadFailure('Не вдалося знайти папку завантажень.');
    }
    return Directory.fromUri(
      Directory(profile).uri.resolve('Downloads/LettTube/'),
    );
  }

  Future<ProcessResult> _runDownloader(
    Directory staging,
    MediaRequest request,
    ExportOptions export,
  ) => _runYtDlp([
    '--windows-filenames',
    '--no-mtime',
    '--socket-timeout',
    '20',
    '--paths',
    staging.absolute.path,
    '--output',
    '%(title).100s [%(id).24s].%(ext)s',
    '--print',
    'after_move:%(filepath)j',
    '--format',
    switch (request.kind) {
      MediaKind.audio => 'ba/b',
      MediaKind.video when export.height != null =>
        'bv*[height<=${export.height}]+ba/b[height<=${export.height}]/bv*+ba/b',
      MediaKind.video => 'bv*+ba/b',
    },
    '--',
    request.url.toString(),
  ]);

  Future<ProcessResult> _runYtDlp(List<String> arguments) async {
    try {
      return await Process.run(
        'yt-dlp.exe',
        [
          '--ignore-config',
          '--no-plugin-dirs',
          '--no-playlist',
          '--playlist-items',
          '1',
          '--encoding',
          'UTF-8',
          ...arguments,
        ],
        stdoutEncoding: const Utf8Codec(allowMalformed: true),
        stderrEncoding: const Utf8Codec(allowMalformed: true),
      );
    } on ProcessException {
      throw const DownloadFailure(
        'Не вдалося запустити yt-dlp. Додайте yt-dlp.exe до PATH.',
      );
    }
  }

  Future<void> _encode(File input, File output, ExportOptions export) async {
    final format = export.format;
    final trim = export.trim;
    final end = trim.end;
    final video = format.isVideo;
    final height = export.height;
    final heightLimit = height == null ? 'ih' : 'min(ih\\,$height)';
    final qualityMode = export.quality;
    final crf = format == ExportFormat.webm
        ? qualityMode.vp9Crf
        : qualityMode.h264Crf;
    final ProcessResult result;
    try {
      result = await Process.run('ffmpeg.exe', [
        '-hide_banner',
        '-loglevel',
        'error',
        '-nostdin',
        '-abort_on',
        'empty_output+empty_output_stream',
        if (trim.start > Duration.zero) ...['-ss', _seconds(trim.start)],
        '-i',
        input.path,
        if (end != null) ...['-t', _seconds(end - trim.start)],
        if (video) ...[
          '-map',
          '0:V:0',
          '-vf',
          'scale=-2:trunc($heightLimit/2)*2',
          '-c:v',
          format.videoCodec!,
          '-pix_fmt',
          'yuv420p',
          if (format == ExportFormat.mp4) ...[
            '-preset',
            'fast',
            '-movflags',
            '+faststart',
          ],
          if (format == ExportFormat.webm) ...[
            '-deadline',
            'good',
            '-cpu-used',
            '4',
          ],
          if (qualityMode == VideoQuality.bitrate) ...[
            '-b:v',
            '${export.videoKbps}k',
          ] else ...[
            '-crf',
            '$crf',
            if (format == ExportFormat.webm) ...['-b:v', '0'],
          ],
        ] else
          '-vn',
        if (video && export.mute)
          '-an'
        else ...[
          '-map',
          video ? '0:a:0?' : '0:a:0',
          '-c:a',
          format.audioCodec,
          if (format != ExportFormat.wav) ...['-b:a', '${export.audioKbps}k'],
        ],
        output.path,
      ], stderrEncoding: const Utf8Codec(allowMalformed: true));
    } on ProcessException {
      throw const DownloadFailure(
        'Не вдалося запустити FFmpeg. Додайте ffmpeg.exe до PATH.',
      );
    }
    if (result.exitCode != 0 || !await output.exists()) {
      final details = (result.stderr as String).trim();
      final message = const LineSplitter().convert(details).lastOrNull;
      throw DownloadFailure(
        message == null
            ? 'Не вдалося експортувати файл.'
            : 'Не вдалося експортувати файл. $message',
      );
    }
  }

  static String _seconds(Duration duration) =>
      (duration.inMilliseconds / 1000).toStringAsFixed(3);

  Future<File> _publish(
    File downloaded,
    Directory folder,
    String name,
    int extensionStart,
  ) async {
    final stem = name.substring(0, extensionStart);
    final extension = name.substring(extensionStart);
    for (var number = 1; ; number++) {
      final candidate = number == 1 ? name : '$stem ($number)$extension';
      final file = File.fromUri(
        folder.uri.resolveUri(Uri(pathSegments: [candidate])),
      );
      try {
        await file.create(exclusive: true);
      } on PathExistsException {
        continue;
      }
      try {
        return await downloaded.rename(file.path);
      } catch (_) {
        await file.delete();
        rethrow;
      }
    }
  }

  static Future<void> showInFolder(File file) async {
    await Process.start('explorer.exe', [
      '/select,',
      file.path,
    ], mode: ProcessStartMode.detached);
  }
}
