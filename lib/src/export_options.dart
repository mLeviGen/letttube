import 'package:letttube_core/letttube_core.dart';

enum ExportFormat {
  mp4('MP4', 'libx264', 'aac'),
  webm('WebM', 'libvpx-vp9', 'libopus'),
  mp3('MP3', null, 'libmp3lame'),
  m4a('M4A', null, 'aac'),
  wav('WAV', null, 'pcm_s16le');

  const ExportFormat(this.label, this.videoCodec, this.audioCodec);

  final String label;
  final String? videoCodec;
  final String audioCodec;

  bool get isVideo => videoCodec != null;
}

enum VideoQuality {
  compact('Менший файл', 28, 39),
  balanced('Збалансована', 23, 32),
  high('Висока', 18, 24),
  bitrate('Заданий бітрейт', 0, 0);

  const VideoQuality(this.label, this.h264Crf, this.vp9Crf);

  final String label;
  final int h264Crf;
  final int vp9Crf;
}

class MediaTrim {
  const MediaTrim({this.start = Duration.zero, this.end});

  final Duration start;
  final Duration? end;
}

class ExportOptions {
  const ExportOptions({
    required this.format,
    this.trim = const MediaTrim(),
    this.height,
    this.quality = VideoQuality.balanced,
    this.videoKbps = 4000,
    this.audioKbps = 192,
    this.mute = false,
  });

  factory ExportOptions.defaults(MediaKind kind) => ExportOptions(
    format: kind == MediaKind.video ? ExportFormat.mp4 : ExportFormat.mp3,
  );

  final ExportFormat format;
  final MediaTrim trim;
  final int? height;
  final VideoQuality quality;
  final int videoKbps;
  final int audioKbps;
  final bool mute;
}

class AudioDraft {
  const AudioDraft(this.url, this.trim, this.duration);

  final Uri url;
  final MediaTrim trim;
  final Duration? duration;
}
