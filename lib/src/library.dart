import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'export_options.dart';

export 'library_page.dart';

abstract interface class LibraryRemote {
  Future<LibraryRemoteDocument?> read();

  /// A missing ETag is a precondition to create the document.
  Future<LibraryRemoteDocument> write(
    Map<String, dynamic> data, {
    required String? expectedEtag,
  });
}

class LibraryRemoteDocument {
  const LibraryRemoteDocument({required this.etag, required this.data});

  final String etag;
  final Map<String, dynamic> data;
}

class LibraryConflict implements Exception {
  const LibraryConflict();
}

class LibraryExport {
  const LibraryExport({
    required this.id,
    required this.title,
    required this.sourceUrl,
    required this.localPath,
    required this.exportedAt,
  });

  final String id;
  final String title;
  final String? sourceUrl;
  final String? localPath;
  final DateTime exportedAt;
}

class LibraryPlaylist {
  const LibraryPlaylist(this.id, this.name, this.links);

  final String id;
  final String name;
  final List<LibraryLink> links;
}

class LibraryLink {
  const LibraryLink(this.id, this.url, this.title);

  final String id;
  final String url;
  final String title;
}

enum LibrarySyncState { local, syncing, synced, waiting }

class LettTubeLibraryStore extends ChangeNotifier {
  LettTubeLibraryStore(
    this._preferences, {
    required this._downloadsDirectory,
    required this._remoteForUser,
  });

  static const _preferenceKey = 'letttube.library.v1';
  static const _retryInterval = Duration(seconds: 30);

  final SharedPreferences _preferences;
  final Future<Directory?> Function() _downloadsDirectory;
  final LibraryRemote? Function(String userId) _remoteForUser;
  final Random _random = Random.secure();

  String? _accountId;
  String? _firstAccount;
  bool _indexed = false;
  bool _loaded = false;
  final _buckets = <String?, _LibraryBucket>{};
  Future<void> _tail = Future<void>.value();
  Future<void>? _initialization;
  Future<void>? _syncing;
  Timer? _timer;
  bool _disposed = false;
  int _clock = 0;
  int _generation = 0;
  int _syncRequest = 0;
  LibrarySyncState _syncState = LibrarySyncState.local;

  String? get accountId => _accountId;
  bool get canAttachGuestToFirstAccount {
    if (_loaded) return _firstAccount == null;
    try {
      final raw = _preferences.getString(_preferenceKey);
      if (raw == null) return true;
      final data = jsonDecode(raw);
      return data is Map<String, dynamic> && data['firstAccount'] == null;
    } on FormatException {
      return false;
    } on TypeError {
      return false;
    }
  }

  LibrarySyncState get syncState => _syncState;

  List<LibraryExport> get exports {
    final bucket = _buckets[_accountId];
    if (bucket == null) return const [];
    return [
      for (final entry in bucket.exports.entries)
        LibraryExport(
          id: entry.key,
          title: entry.value['title'] as String,
          sourceUrl: entry.value['url'] as String?,
          localPath: bucket.paths[entry.key],
          exportedAt: DateTime.fromMillisecondsSinceEpoch(
            entry.value['exportedAt'] as int,
          ),
        ),
    ]..sort((a, b) => b.exportedAt.compareTo(a.exportedAt));
  }

  List<LibraryPlaylist> get playlists {
    final bucket = _buckets[_accountId];
    if (bucket == null) return const [];
    final links = <String, List<LibraryLink>>{};
    for (final entry in bucket.links.entries) {
      final link = entry.value;
      if (link['deleted'] == true) continue;
      (links[link['playlistId'] as String] ??= []).add(
        LibraryLink(entry.key, link['url'] as String, link['title'] as String),
      );
    }
    return [
      for (final entry in bucket.playlists.entries)
        if (entry.value['deleted'] != true)
          LibraryPlaylist(
            entry.key,
            entry.value['name'] as String,
            List.unmodifiable(links[entry.key] ?? const <LibraryLink>[]),
          ),
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  Future<void> initialize() => _initialization ??= _serialize(() async {
    final raw = _preferences.getString(_preferenceKey);
    if (raw != null) {
      final state = jsonDecode(raw) as Map<String, dynamic>;
      _firstAccount = state['firstAccount'] as String?;
      _indexed = state['indexed'] == true;
      _clock = state['clock'] as int? ?? 0;
      final guest = state['guest'] as Map<String, dynamic>?;
      if (guest != null) _buckets[null] = _LibraryBucket.fromLocal(guest);
      final accounts = state['accounts'] as Map<String, dynamic>? ?? {};
      for (final entry in accounts.entries) {
        _buckets[entry.key] = _LibraryBucket.fromLocal(
          entry.value as Map<String, dynamic>,
        );
      }
    }

    _loaded = true;
    if (!_indexed) {
      try {
        await _indexExistingExports();
        _indexed = true;
        await _save();
      } on FileSystemException {
        // Retry on a subsequent launch if the folder could not be enumerated.
      }
    }
    _notify();
  });

  Future<void> attachAccount(String? userId) async {
    final generation = ++_generation;
    _timer?.cancel();
    _accountId = userId;
    _syncState = userId == null
        ? LibrarySyncState.local
        : LibrarySyncState.waiting;
    _notify();
    await initialize();
    if (!_isCurrent(generation)) return;
    await _serialize(() async {
      if (!_isCurrent(generation) || userId == null || _firstAccount != null) {
        return;
      }
      final guest = _buckets.remove(null);
      if (guest != null) _bucket(userId).mergeLocal(guest);
      _firstAccount = userId;
      await _save();
      _notify();
    });
    if (!_isCurrent(generation) || userId == null) return;

    _timer = Timer.periodic(_retryInterval, (_) => unawaited(sync()));
    unawaited(sync());
  }

  /// The account comes from the start of the export, including guest exports
  /// that finish after the first sign-in.
  Future<void> recordExport({
    required String? accountId,
    required String sourceUrl,
    required String title,
    required String localPath,
    bool attachGuestToFirstAccount = false,
  }) async {
    await initialize();
    String? url;
    try {
      url = _validUrl(sourceUrl);
    } on FormatException {
      // The completed file remains in the history even without a usable URL.
    }
    await _serialize(() async {
      final owner =
          accountId ?? (attachGuestToFirstAccount ? _firstAccount : null);
      final bucket = _bucket(owner);
      final id = _newId();
      bucket.exports[id] = {
        'title': title,
        'url': url,
        'exportedAt': DateTime.now().millisecondsSinceEpoch,
      };
      bucket.paths[id] = localPath;
      await _save();
      _notify();
      if (owner == _accountId) unawaited(sync());
    });
  }

  Future<String> createPlaylist(String name) => _edit((bucket) {
    final id = _newId();
    bucket.playlists[id] = {'name': _validName(name), ..._revision()};
    return id;
  });

  Future<void> renamePlaylist(String playlistId, String name) => _edit((
    bucket,
  ) {
    if (!_hasPlaylist(bucket, playlistId)) return;
    bucket.playlists[playlistId] = {'name': _validName(name), ..._revision()};
  });

  Future<void> deletePlaylist(String playlistId) => _edit((bucket) {
    if (!_hasPlaylist(bucket, playlistId)) return;
    bucket.playlists[playlistId] = {'deleted': true, ..._revision()};
  });

  Future<void> addLink(
    String playlistId, {
    required String url,
    String? title,
  }) => _edit((bucket) {
    if (!_hasPlaylist(bucket, playlistId)) return;
    final link = _validUrl(url);
    final syncable = _LibraryBucket._isSyncableUrl(link);
    final id = syncable
        ? base64Url.encode(utf8.encode(jsonEncode([playlistId, link])))
        : bucket.links.entries
                  .where(
                    (entry) =>
                        entry.value['playlistId'] == playlistId &&
                        entry.value['url'] == link,
                  )
                  .firstOrNull
                  ?.key ??
              _newId();
    bucket.links[id] = {
      'playlistId': playlistId,
      'url': link,
      'title': (title ?? '').trim().isEmpty ? link : title!.trim(),
      if (!syncable) 'localOnly': true,
      ..._revision(),
    };
  });

  Future<void> removeLink(String playlistId, String linkId) => _edit((bucket) {
    if (!_hasPlaylist(bucket, playlistId)) return;
    if (bucket.links[linkId]?['playlistId'] != playlistId) return;
    bucket.links[linkId] = {
      'playlistId': playlistId,
      'deleted': true,
      if (bucket.links[linkId]?['localOnly'] == true) 'localOnly': true,
      ..._revision(),
    };
  });

  Future<void> sync() async {
    if (_accountId == null || _disposed) return;
    _syncRequest++;
    final active = _syncing;
    if (active != null) return active;

    final operation = _runSyncRequests();
    _syncing = operation;
    try {
      await operation;
    } finally {
      if (identical(_syncing, operation)) _syncing = null;
    }
  }

  Future<void> _runSyncRequests() async {
    int request;
    do {
      request = _syncRequest;
      final userId = _accountId;
      if (_disposed || userId == null) return;
      await _syncAccount(userId, _generation);
    } while (request != _syncRequest);
  }

  Future<void> _syncAccount(String userId, int generation) async {
    try {
      await initialize();
      if (!_isCurrent(generation)) return;
      final remote = _remoteForUser(userId);
      if (remote == null) {
        _setSyncState(LibrarySyncState.waiting, generation);
        return;
      }
      _setSyncState(LibrarySyncState.syncing, generation);
      for (var attempt = 0; attempt < 3; attempt++) {
        final remoteDocument = await remote.read();
        if (!_isCurrent(generation)) return;
        final remoteBucket = remoteDocument == null
            ? _LibraryBucket()
            : _LibraryBucket.fromRemote(remoteDocument.data);
        final merged = await _serialize(() async {
          if (!_isCurrent(generation)) return null;
          final bucket = _bucket(userId);
          if (bucket.mergeRemote(remoteBucket)) {
            _clock = max(_clock, bucket.latestRevision);
            await _save();
            _notify();
          }
          return bucket.toRemote();
        });
        if (merged == null || !_isCurrent(generation)) return;
        try {
          if (!_sameDocument(merged, remoteBucket.toRemote())) {
            await remote.write(merged, expectedEtag: remoteDocument?.etag);
          }
          _setSyncState(LibrarySyncState.synced, generation);
          return;
        } on LibraryConflict {
          continue;
        }
      }
      _setSyncState(LibrarySyncState.waiting, generation);
    } on Exception {
      _setSyncState(LibrarySyncState.waiting, generation);
    } on TypeError {
      _setSyncState(LibrarySyncState.waiting, generation);
    }
  }

  Future<void> _indexExistingExports() async {
    final directory = await _downloadsDirectory();
    if (directory == null || !await directory.exists()) return;
    final suffixes = ExportFormat.values.map((format) => '.${format.name}');
    final discovered = <({String path, String name, int exportedAt})>[];
    await for (final entry in directory.list(followLinks: false)) {
      if (entry is! File) continue;
      final name = entry.uri.pathSegments.last;
      if (!suffixes.any(name.toLowerCase().endsWith)) continue;
      discovered.add((
        path: entry.absolute.path,
        name: name,
        exportedAt: (await entry.lastModified()).millisecondsSinceEpoch,
      ));
    }
    if (discovered.isEmpty) return;
    final bucket = _bucket(_firstAccount);
    for (final file in discovered) {
      if (bucket.paths.containsValue(file.path)) continue;
      final id = _newId();
      bucket.exports[id] = {'title': file.name, 'exportedAt': file.exportedAt};
      bucket.paths[id] = file.path;
    }
  }

  Future<T> _edit<T>(T Function(_LibraryBucket) edit) async {
    final owner = _accountId;
    final attachGuest = owner == null && canAttachGuestToFirstAccount;
    await initialize();
    return _serialize(() async {
      final destination = owner ?? (attachGuest ? _firstAccount : null);
      final result = edit(_bucket(destination));
      await _save();
      _notify();
      if (destination == _accountId) unawaited(sync());
      return result;
    });
  }

  Future<T> _serialize<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<void> _save() async {
    final state = {
      'firstAccount': _firstAccount,
      'indexed': _indexed,
      'clock': _clock,
      if (_buckets[null] case final guest?) 'guest': guest.toLocal(),
      'accounts': {
        for (final entry in _buckets.entries) ?entry.key: entry.value.toLocal(),
      },
    };
    if (!await _preferences.setString(_preferenceKey, jsonEncode(state))) {
      throw const FileSystemException('Unable to persist the LettTube library');
    }
  }

  _LibraryBucket _bucket(String? userId) =>
      _buckets.putIfAbsent(userId, _LibraryBucket.new);

  bool _isCurrent(int generation) => !_disposed && generation == _generation;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _setSyncState(LibrarySyncState state, int generation) {
    if (!_isCurrent(generation) || _syncState == state) return;
    _syncState = state;
    _notify();
  }

  bool _hasPlaylist(_LibraryBucket bucket, String id) {
    final playlist = bucket.playlists[id];
    return playlist != null && playlist['deleted'] != true;
  }

  Map<String, dynamic> _revision() {
    _clock = max(_clock + 1, DateTime.now().microsecondsSinceEpoch);
    return {'revision': _clock, 'writer': _newId()};
  }

  String _newId() =>
      base64Url.encode(List.generate(16, (_) => _random.nextInt(256)));

  static String _validName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw const FormatException('Введіть назву.');
    return trimmed;
  }

  static String _validUrl(String input) {
    final uri = Uri.tryParse(input.trim());
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw const FormatException('Введіть посилання з http:// або https://.');
    }
    return uri.removeFragment().toString();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}

typedef _Records = Map<String, Map<String, dynamic>>;

class _LibraryBucket {
  _LibraryBucket() : exports = {}, playlists = {}, links = {}, paths = {};

  _LibraryBucket.fromLocal(Map<String, dynamic> source)
    : exports = _readRecords(source['exports']),
      playlists = _readRecords(source['playlists']),
      links = _readRecords(source['links']),
      paths = Map<String, String>.from(source['paths'] as Map? ?? {});

  _LibraryBucket.fromRemote(Map<String, dynamic> source)
    : exports = _readRecords(source['exports']),
      playlists = _readRecords(source['playlists']),
      links = _readRecords(source['links']),
      paths = {} {
    if (source['schemaVersion'] != 1) {
      throw const FormatException('Unsupported LettTube library version');
    }
    _validateRemote();
  }

  final _Records exports;
  final _Records playlists;
  final _Records links;
  final Map<String, String> paths;

  int get latestRevision => [
    ...playlists.values,
    ...links.values,
  ].fold<int>(0, (latest, record) => max(latest, record['revision'] as int));

  Map<String, dynamic> toLocal() => {
    ...toRemote(),
    'exports': exports,
    'links': links,
    'paths': paths,
  };

  Map<String, dynamic> toRemote() => {
    'schemaVersion': 1,
    'exports': {
      for (final entry in exports.entries)
        if (_isSyncableUrl(entry.value['url'])) entry.key: entry.value,
    },
    'playlists': Map.of(playlists),
    'links': {
      for (final entry in links.entries)
        if (entry.value['localOnly'] != true &&
            (entry.value['deleted'] == true ||
                _isSyncableUrl(entry.value['url'])))
          entry.key: entry.value,
    },
  };

  void mergeLocal(_LibraryBucket other) {
    mergeRemote(other);
    paths.addAll(other.paths);
  }

  bool mergeRemote(_LibraryBucket other) {
    var changed = false;
    for (final entry in other.exports.entries) {
      if (exports.containsKey(entry.key)) continue;
      exports[entry.key] = entry.value;
      changed = true;
    }
    if (_mergeRecords(playlists, other.playlists)) changed = true;
    if (_mergeRecords(links, other.links)) changed = true;
    return changed;
  }

  void _validateRemote() {
    for (final record in exports.values) {
      final exportedAt = record['exportedAt'];
      if (record['title'] is! String ||
          exportedAt is! int ||
          exportedAt < -8640000000000000 ||
          exportedAt > 8640000000000000) {
        throw const FormatException('Malformed exported media metadata');
      }
      _validateLink(record['url']);
      record.removeWhere(
        (key, _) => !const {'title', 'url', 'exportedAt'}.contains(key),
      );
    }
    for (final record in playlists.values) {
      _validateRevision(record);
      if (record['deleted'] != true && record['name'] is! String) {
        throw const FormatException('Malformed playlist');
      }
      record.removeWhere(
        (key, _) =>
            !const {'revision', 'writer', 'deleted', 'name'}.contains(key),
      );
    }
    for (final record in links.values) {
      _validateRevision(record);
      if (record['playlistId'] is! String) {
        throw const FormatException('Malformed playlist entry');
      }
      if (record['deleted'] != true) {
        if (record['title'] is! String) {
          throw const FormatException('Malformed playlist entry');
        }
        _validateLink(record['url']);
      }
      record.removeWhere(
        (key, _) => !const {
          'revision',
          'writer',
          'deleted',
          'playlistId',
          'title',
          'url',
        }.contains(key),
      );
    }
  }

  static void _validateLink(dynamic url) {
    if (!_isSyncableUrl(url)) {
      throw const FormatException('Invalid remote link');
    }
  }

  static bool _isSyncableUrl(dynamic input) {
    if (input is! String) return false;
    final url = Uri.tryParse(input);
    if (url == null ||
        (url.scheme != 'https' && url.scheme != 'http') ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty ||
        url.hasFragment) {
      return false;
    }
    return !url.queryParameters.keys.any((key) {
      final name = key.toLowerCase();
      return name.startsWith('x-amz-') ||
          name.startsWith('x-goog-') ||
          name.contains('token') ||
          name.contains('signature') ||
          name.contains('credential') ||
          const {
            'auth',
            'authorization',
            'key-pair-id',
            'policy',
            'sig',
            'awsaccesskeyid',
            'googleaccessid',
            'hmac',
            'hdnea',
            'hdnts',
            'api_key',
            'apikey',
            'jwt',
            'password',
          }.contains(name);
    });
  }

  static void _validateRevision(Map<String, dynamic> record) {
    if (record['revision'] is! int || record['writer'] is! String) {
      throw const FormatException('Malformed library revision');
    }
  }

  static _Records _readRecords(dynamic source) {
    if (source is! Map) {
      throw const FormatException('Malformed library records');
    }
    final records = <String, Map<String, dynamic>>{};
    for (final entry in source.entries) {
      if (entry.key is! String || entry.value is! Map) {
        throw const FormatException('Malformed library record');
      }
      records[entry.key as String] = Map<String, dynamic>.from(
        entry.value as Map,
      );
    }
    return records;
  }

  static bool _mergeRecords(_Records target, _Records incoming) {
    var changed = false;
    for (final entry in incoming.entries) {
      final current = target[entry.key];
      if (current != null && !_isNewer(entry.value, current)) continue;
      target[entry.key] = entry.value;
      changed = true;
    }
    return changed;
  }

  static bool _isNewer(
    Map<String, dynamic> candidate,
    Map<String, dynamic> old,
  ) {
    final order = (candidate['revision'] as int).compareTo(
      old['revision'] as int,
    );
    if (order != 0) return order > 0;
    return (candidate['writer'] as String).compareTo(old['writer'] as String) >
        0;
  }
}

bool _sameDocument(Map<String, dynamic> a, Map<String, dynamic> b) {
  for (final collection in ['exports', 'playlists', 'links']) {
    final left = a[collection] as _Records;
    final right = b[collection] as _Records;
    if (left.length != right.length) return false;
    for (final entry in left.entries) {
      if (!mapEquals(entry.value, right[entry.key])) return false;
    }
  }
  return true;
}
