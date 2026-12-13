import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

bool _hasControl(String s) {
  for (final code in s.runes) {
    if (code < 0x20 || code == 0x7F) {
      return true;
    }
  }
  return false;
}

abstract final class ServerUrlValidator {
  static const String defaultUrl = 'https://hub.lettcups.top';
  static const int maxUrlLength = 256;

  static String? normalize(String raw) {
    final trimmed = raw.trim().replaceFirst(RegExp(r'/+$'), '');
    if (trimmed.isEmpty ||
        trimmed.length > maxUrlLength ||
        _hasControl(trimmed)) {
      return null;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.path.isNotEmpty) {
      return null;
    }
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'https') {
      return uri.toString();
    }
    if (scheme == 'http' && _isLocalOrPrivateHost(uri.host)) {
      return uri.toString();
    }
    return null;
  }

  static bool _isLocalOrPrivateHost(String host) {
    final lower = host.toLowerCase();
    if (lower == 'localhost' || lower.endsWith('.local')) {
      return true;
    }
    final addr = InternetAddress.tryParse(lower);
    if (addr == null) {
      return false;
    }
    if (addr.isLoopback) {
      return true;
    }
    if (addr.type != InternetAddressType.IPv4) {
      return false;
    }
    final b = addr.rawAddress;
    return b[0] == 10 ||
        (b[0] == 192 && b[1] == 168) ||
        (b[0] == 172 && b[1] >= 16 && b[1] <= 31);
  }
}

class PairQrPayload {
  const PairQrPayload({
    required this.version,
    required this.code,
    this.vps,
    this.secret,
    this.lan,
    this.lanUrls = const [],
    this.lanCode,
    this.user,
    this.app,
  });

  static const int maxUriLength = 4096;
  static final RegExp _codeRe = RegExp(r'^\d{6}$');
  static final RegExp _secretRe = RegExp(r'^[A-Za-z0-9_-]{16,128}$');

  final int version;
  final String code;
  final String? vps;
  final String? secret;
  final String? lan;

  /// LAN addresses of the issuing device. Lettudio writes `lan` as a JSON list
  /// (old clients read it that way); a plain string is accepted as one address.
  /// [lan] is the first address, kept for single-string callers.
  final List<String> lanUrls;
  final String? lanCode;
  final String? user;
  final String? app;

  String toUri() {
    final map = <String, dynamic>{
      'v': version,
      'vps': vps ?? ServerUrlValidator.defaultUrl,
      'code': code,
      if (secret != null && secret!.isNotEmpty) 'k': secret,
      if (lanUrls.isNotEmpty)
        'lan': lanUrls
      else if (lan != null && lan!.isNotEmpty)
        'lan': lan,
      if (lanCode != null && lanCode!.isNotEmpty) 'lanCode': lanCode,
      if (user != null && user!.isNotEmpty) 'user': user,
      if (app != null && app!.isNotEmpty) 'app': app,
    };
    final encoded = base64Url
        .encode(utf8.encode(jsonEncode(map)))
        .replaceAll('=', '');
    return 'lettudio://pair?d=$encoded';
  }

  static PairQrPayload? parse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty ||
        trimmed.length > maxUriLength ||
        _hasControl(trimmed)) {
      return null;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        uri.scheme.toLowerCase() != 'lettudio' ||
        uri.host.toLowerCase() != 'pair' ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      return null;
    }
    final dValues = uri.queryParametersAll['d'];
    if (dValues == null || dValues.length != 1) {
      return null;
    }
    final d = dValues.single;
    if (d.isEmpty || d.length > maxUriLength) {
      return null;
    }
    final Object? decoded;
    try {
      final padded = base64Url.normalize(d);
      final bytes = base64Url.decode(padded);
      decoded = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, dynamic>) {
      return null;
    }
    final vRaw = decoded['v'];
    if (vRaw is! num) {
      return null;
    }
    final version = vRaw.toInt();
    if (version != 1 && version != 2) {
      return null;
    }
    final code = decoded['code'];
    if (code is! String) {
      return null;
    }
    // A v1 QR made while the account server was unreachable has an empty
    // `code` and only the LAN pairing code.
    final lanOnlyV1 =
        version == 1 &&
        code.isEmpty &&
        decoded['lanCode'] is String &&
        _codeRe.hasMatch(decoded['lanCode'] as String);
    if (!lanOnlyV1 && !_codeRe.hasMatch(code)) {
      return null;
    }
    final kRaw = decoded['k'];
    if (version == 2) {
      if (kRaw is! String || !_secretRe.hasMatch(kRaw)) {
        return null;
      }
    } else if (kRaw != null && (kRaw is! String || !_secretRe.hasMatch(kRaw))) {
      return null;
    }
    final vpsRaw = decoded['vps'];
    String? vps;
    if (vpsRaw != null) {
      if (vpsRaw is! String) {
        return null;
      }
      if (vpsRaw.isNotEmpty) {
        vps = ServerUrlValidator.normalize(vpsRaw);
        if (vps == null) {
          return null;
        }
      }
    }

    String? readOptStr(Map<String, dynamic> map, String key) {
      final val = map[key];
      if (val == null) return null;
      if (val is! String || _hasControl(val) || val.length > 256) {
        throw const FormatException('invalid field');
      }
      return val;
    }

    try {
      final lanRaw = decoded['lan'];
      String? lan;
      var lanUrls = const <String>[];
      if (lanRaw is String) {
        if (_hasControl(lanRaw) || lanRaw.length > 256) {
          return null;
        }
        lan = lanRaw;
        if (lanRaw.isNotEmpty) {
          lanUrls = [lanRaw];
        }
      } else if (lanRaw is List) {
        if (lanRaw.length > 16) {
          return null;
        }
        final out = <String>[];
        for (final u in lanRaw) {
          if (u is! String || _hasControl(u) || u.length > 256) {
            return null;
          }
          if (u.isNotEmpty) {
            out.add(u);
          }
        }
        lanUrls = out;
        lan = out.isEmpty ? null : out.first;
      } else if (lanRaw != null) {
        return null;
      }
      return PairQrPayload(
        version: version,
        code: code,
        vps: vps,
        secret: kRaw as String?,
        lan: lan,
        lanUrls: lanUrls,
        lanCode: readOptStr(decoded, 'lanCode'),
        user: readOptStr(decoded, 'user'),
        app: readOptStr(decoded, 'app'),
      );
    } on FormatException {
      return null;
    }
  }
}

abstract final class ApproveQrPayload {
  static const int maxLength = 512;
  static final RegExp _tokenRe = RegExp(r'^lh_la_[A-Za-z0-9_-]{16,128}$');

  static String buildUri(String approveToken) =>
      'letthub://approve?t=$approveToken';

  static String? parse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.length > maxLength || _hasControl(trimmed)) {
      return null;
    }
    if (_tokenRe.hasMatch(trimmed)) {
      return trimmed;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        uri.scheme.toLowerCase() != 'letthub' ||
        uri.host.toLowerCase() != 'approve' ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      return null;
    }
    final tValues = uri.queryParametersAll['t'];
    if (tValues == null || tValues.length != 1) {
      return null;
    }
    final token = tValues.single;
    return _tokenRe.hasMatch(token) ? token : null;
  }
}

abstract final class AvatarValidator {
  static const int maxBytes = 256 * 1024;

  static String? detectMime(Uint8List bytes) {
    if (bytes.isEmpty || bytes.length > maxBytes) {
      return null;
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return 'image/png';
    }
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'image/jpeg';
    }
    return null;
  }
}
