import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:letthub_sdk/letthub_sdk.dart';

/// Stores the SDK session and its per-install identifier in platform storage.
class LettIdSessionStorage implements SessionStorage {
  LettIdSessionStorage({this._storage = const FlutterSecureStorage()});

  static const _tokensKey = 'letttube.lettid.tokens';
  static const _deviceIdKey = 'letttube.lettid.device_id';
  static const _serverUrlKey = 'letttube.lettid.server_url';

  final FlutterSecureStorage _storage;
  Future<String>? _deviceId;

  @override
  Future<Tokens?> readTokens() async {
    try {
      final session = await _readSession();
      return session == null ? null : Tokens.fromJson(session);
    } on FormatException {
      await clearTokens();
      return null;
    } on TypeError {
      await clearTokens();
      return null;
    }
  }

  @override
  Future<void> writeTokens(Tokens tokens) async {
    final session = await _readSession();
    await _writeSession({...tokens.toJson(), 'profile': ?session?['profile']});
  }

  Future<User?> readProfile(Tokens tokens) async {
    final session = await _readSession();
    if (session?['refreshToken'] != tokens.refreshToken) return null;
    final profile = session?['profile'];
    if (profile is! Map<String, dynamic>) return null;
    final id = profile['id'];
    final username = profile['username'];
    final displayName = profile['displayName'];
    if (id is! String || username is! String || displayName is! String) {
      return null;
    }
    return User(
      id: id,
      username: username,
      displayName: displayName,
      avatarRev: 0,
      localSyncKey: '',
      createdAt: 0,
    );
  }

  Future<void> writeProfile(Tokens tokens, User user) => _writeSession({
    ...tokens.toJson(),
    'profile': {
      'id': user.id,
      'username': user.username,
      'displayName': user.displayName,
    },
  });

  Future<Map<String, dynamic>?> _readSession() async {
    final value = await _storage.read(key: _tokensKey);
    return value == null ? null : jsonDecode(value) as Map<String, dynamic>;
  }

  Future<void> _writeSession(Map<String, dynamic> session) =>
      _storage.write(key: _tokensKey, value: jsonEncode(session));

  @override
  Future<void> clearTokens() => _storage.delete(key: _tokensKey);

  @override
  Future<String> readOrCreateDeviceId() => _deviceId ??= _loadDeviceId();

  Future<String> _loadDeviceId() async {
    try {
      final saved = await _storage.read(key: _deviceIdKey);
      if (saved != null && saved.isNotEmpty) return saved;
      final generated = generateClientDeviceId();
      await _storage.write(key: _deviceIdKey, value: generated);
      return generated;
    } on Exception {
      _deviceId = null;
      rethrow;
    }
  }

  @override
  Future<String> readServerUrl() async {
    final saved = await _storage.read(key: _serverUrlKey);
    return ServerUrlValidator.normalize(saved ?? '') ??
        ServerUrlValidator.defaultUrl;
  }

  @override
  Future<void> writeServerUrl(String url) =>
      _storage.write(key: _serverUrlKey, value: url);
}

class LettIdAccount extends ChangeNotifier {
  LettIdAccount({LettHubClient? client}) {
    this.client =
        client ??
        LettHubClient(
          appId: appId,
          storage: LettIdSessionStorage(),
          deviceMetadata: DeviceMetadata.detect(appLabel: 'LettTube'),
          onSessionExpired: _sessionExpired,
        );
  }

  static const appId = 'letttube';

  late final LettHubClient client;
  Future<void>? _pending;
  Future<void>? _confirmedOperation;
  Future<void>? _signingOut;
  bool _initialized = false;
  bool _disposed = false;
  bool _hasSession = false;
  bool _offline = false;
  User? _user;
  String? _error;

  User? get user => _signingOut == null ? _user : null;
  bool get isSignedIn => user != null;
  bool get hasSession => _signingOut == null && _hasSession;
  bool get busy => _pending != null;
  bool get offline => _offline;
  String? get error => _error;
  LettIdSessionStorage? get _profileStorage {
    final storage = client.storage;
    return storage is LettIdSessionStorage ? storage : null;
  }

  Future<void> restore() => revalidate();

  Future<void> revalidate() => _run(() async {
    await _initialize();
    if (!_hasSession) return;
    try {
      final profile = await client.getMe();
      _user = profile;
      await _profileStorage?.writeProfile(client.currentTokens!, profile);
    } on ApiException catch (error) {
      final expiredOffline =
          error.code == 'network_error' &&
          (client.currentTokens?.refreshExpiresAt ?? 0) <= client.serverNowMs;
      if (error.statusCode == 401 || expiredOffline) {
        await _discardSession();
        throw const ApiException(401, 'unauthorized');
      }
      rethrow;
    }
  });

  Future<void> signIn({required String username, required String password}) =>
      _authenticate(() => client.login(username: username, password: password));

  Future<void> redeemPairCode(String code) => _authenticate(() async {
    final input = code.trim();
    if (RegExp(r'^\d{6}$').hasMatch(input)) {
      return client.redeemPair(code: input);
    }
    final payload = parsePairPayload(input);
    if (payload == null) {
      throw const ApiException(400, 'invalid_code');
    }
    if (payload.vps != null && payload.vps != client.serverUrl) {
      throw const ApiException(400, 'pair_server_mismatch');
    }
    return client.redeemPair(code: payload.code, secret: payload.secret);
  });

  static PairQrPayload? parsePairPayload(String input) {
    try {
      final payload = PairQrPayload.parse(input);
      if (payload == null || (payload.code.isEmpty && payload.secret == null)) {
        return null;
      }
      return payload;
    } on FormatException {
      return null;
    } on UnsupportedError {
      return null;
    }
  }

  Future<void> _authenticate(Future<AuthSession> Function() authenticate) =>
      _run(() async {
        await _initialize();
        if (_hasSession) return;
        await _profileStorage?.clearTokens();
        try {
          final session = await authenticate();
          await _profileStorage?.writeProfile(session.tokens, session.user);
          _hasSession = true;
          _user = session.user;
        } on Exception {
          if (client.currentTokens != null) await _discardSession();
          rethrow;
        }
      });

  Future<void> signOut() {
    final existing = _signingOut;
    if (existing != null) return existing;
    if (_disposed) return Future<void>.value();

    final previous = _pending ?? _confirmedOperation ?? Future<void>.value();
    final signingOut = previous.then((_) => _performSignOut()).whenComplete(() {
      _signingOut = null;
      _pending = null;
      _notify();
    });
    _pending = _signingOut = signingOut;
    _notify();
    return signingOut;
  }

  /// Runs one authenticated operation while holding the current user session.
  Future<T> withConfirmedSession<T>(
    String userId,
    Future<T> Function(LettHubClient) run,
  ) async {
    if (_disposed || user?.id != userId || client.currentTokens == null) {
      throw const ApiException(401, 'unauthorized');
    }
    if (busy || _confirmedOperation != null) {
      throw const ApiException(409, 'busy');
    }

    final operation = Future<T>.microtask(() async {
      try {
        final result = await run(client);
        if (_offline) {
          _offline = false;
          _error = null;
          _notify();
        }
        return result;
      } on ApiException catch (error) {
        final disconnected = error.code == 'network_error';
        final expired =
            disconnected &&
            (client.currentTokens?.refreshExpiresAt ?? 0) <= client.serverNowMs;
        if (error.statusCode == 401 || expired) {
          await _discardSession();
          _sessionExpired();
        } else if (disconnected && !_offline) {
          _recordError(error);
          _notify();
        }
        rethrow;
      }
    });
    final completion = operation.then<void>((_) {}, onError: (Object _) {});
    _confirmedOperation = completion;
    try {
      return await operation;
    } finally {
      _confirmedOperation = null;
    }
  }

  Future<void> _performSignOut() async {
    _offline = false;
    _error = null;
    try {
      await _initialize();
      if (client.currentTokens != null) await client.logout();
    } on ApiException catch (error) {
      // The SDK clears its session in logout's finally block.
      if (error.statusCode != 401) {
        _error =
            'Вихід виконано на цьому пристрої. LettHub не підтвердив вихід.';
      }
    } on Exception catch (error) {
      _recordError(error);
    } finally {
      _hasSession = false;
      _user = null;
    }
  }

  Future<void> _initialize() async {
    if (_initialized) return;
    final tokens = await client.init();
    _hasSession = tokens != null;
    if (tokens != null && tokens.refreshExpiresAt > client.serverNowMs) {
      _user = await _profileStorage?.readProfile(tokens);
    }
    _initialized = true;
  }

  Future<void> _discardSession() async {
    _hasSession = false;
    _user = null;
    // The SDK normally clears on a rejected refresh. A server may also reject
    // /me directly, so discard that session and reset the SDK's in-memory copy.
    if (client.currentTokens != null) {
      await client.storage.clearTokens();
      await client.init();
    }
  }

  void _sessionExpired() {
    _hasSession = false;
    _user = null;
    if (!busy) {
      _offline = false;
      _recordError(const ApiException(401, 'unauthorized'));
      _notify();
    }
  }

  Future<void> _run(Future<void> Function() action) {
    if (_disposed) return Future<void>.value();
    final existing = _pending;
    if (existing != null) return existing;
    final confirmed = _confirmedOperation ?? Future<void>.value();
    final pending = confirmed
        .then((_) async {
          _error = null;
          _offline = false;
          try {
            await action();
          } on Exception catch (error) {
            _recordError(error);
          } on TypeError {
            _recordError(const ApiException(500, 'invalid_response'));
          }
        })
        .whenComplete(() {
          if (_signingOut == null) {
            _pending = null;
            _notify();
          }
        });
    _pending = pending;
    _notify();
    return pending;
  }

  void _recordError(Exception error) {
    switch (error) {
      case ApiException():
        _offline = error.code == 'network_error';
        _error = switch (error.code) {
          'pair_server_mismatch' =>
            'Цей QR-код створено на іншому сервері LettHub.',
          'invalid_credentials' => 'Неправильне ім’я користувача або пароль.',
          'invalid_code' ||
          'expired' ||
          'consumed' => 'Код або QR-код недійсний чи вже прострочений.',
          'unauthorized' || 'invalid_grant' =>
            'Сеанс завершився або його відкликано. Увійдіть знову.',
          'rate_limited' || 'slow_down' => 'Забагато спроб. Спробуйте пізніше.',
          'busy' => 'Сервер зайнятий. Спробуйте за кілька секунд.',
          'network_error' => 'Не вдалося підключитися до LettHub.',
          'invalid_response' => 'LettHub повернув некоректну відповідь.',
          'denied' || 'forbidden' => 'LettHub відхилив запит.',
          _ => 'Не вдалося виконати запит до LettHub.',
        };
      case PlatformException() || MissingPluginException():
        _error = 'Не вдалося отримати доступ до захищеного сховища.';
      default:
        _error = 'Не вдалося виконати дію LettID.';
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    client.close();
    super.dispose();
  }
}
