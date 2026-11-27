enum MediaKind { video, audio }

enum MediaSource {
  youtube('YouTube', ['youtube.com', 'youtu.be']),
  vimeo('Vimeo', ['vimeo.com']),
  tiktok('TikTok', ['tiktok.com']),
  soundcloud('SoundCloud', ['soundcloud.com']),
  other(null, []);

  const MediaSource(this.label, this.domains);

  final String? label;
  final List<String> domains;

  static MediaSource fromHost(String host) {
    final normalized = host.toLowerCase().replaceFirst(RegExp(r'\.$'), '');

    for (final source in values) {
      if (source.domains.any(
        (domain) => normalized == domain || normalized.endsWith('.$domain'),
      )) {
        return source;
      }
    }

    return other;
  }
}

final class MediaRequest {
  MediaRequest.parse(String input, {required this.kind})
    : url = _parseUrl(input);

  final Uri url;
  final MediaKind kind;

  MediaSource get source => MediaSource.fromHost(url.host);

  static Uri _parseUrl(String input) {
    final value = input.trim();
    final url = Uri.tryParse(value);
    if (url == null ||
        !const {'http', 'https'}.contains(url.scheme) ||
        url.host.isEmpty ||
        url.authority.contains('@') ||
        RegExp(r'\s').hasMatch(value)) {
      throw const FormatException('Expected an absolute HTTP(S) URL.');
    }

    return url;
  }
}
