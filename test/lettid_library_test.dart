import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:letttube/src/library.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemoryLibrary implements LibraryRemote {
  LibraryRemoteDocument? document;
  bool rejectWrites = false;
  int conflicts = 0;
  int revision = 0;

  @override
  Future<LibraryRemoteDocument?> read() async => document;

  @override
  Future<LibraryRemoteDocument> write(
    Map<String, dynamic> data, {
    required String? expectedEtag,
  }) async {
    if (rejectWrites) throw const SocketException('offline');
    if (expectedEtag != document?.etag) throw const LibraryConflict();
    if (conflicts > 0) {
      conflicts--;
      throw const LibraryConflict();
    }
    final copy = jsonDecode(jsonEncode(data)) as Map<String, dynamic>;
    return document = LibraryRemoteDocument(etag: '${++revision}', data: copy);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory downloads;
  late Map<String, _MemoryLibrary> remotes;

  setUp(() async {
    downloads = await Directory.systemTemp.createTemp('letttube-library-test');
    remotes = {};
  });

  tearDown(() => downloads.delete(recursive: true));

  Future<LettTubeLibraryStore> createStore() async {
    SharedPreferences.setMockInitialValues({});
    final store = LettTubeLibraryStore(
      await SharedPreferences.getInstance(),
      downloadsDirectory: () async => downloads,
      remoteForUser: (userId) =>
          remotes.putIfAbsent(userId, _MemoryLibrary.new),
    );
    addTearDown(store.dispose);
    await store.initialize();
    return store;
  }

  test(
    'first account keeps guest data across a failed upload and retry',
    () async {
      final store = await createStore();
      final export = File.fromUri(downloads.uri.resolve('private-export.mp3'));
      await export.writeAsString('fixture');
      await store.createPlaylist('Guest playlist');
      await store.recordExport(
        accountId: null,
        sourceUrl: 'https://youtu.be/example',
        title: 'Guest export',
        localPath: export.path,
      );

      final firstAccount = remotes['alice'] = _MemoryLibrary()
        ..rejectWrites = true;
      await store.attachAccount('alice');
      await store.sync();
      expect(store.playlists.single.name, 'Guest playlist');
      expect(store.exports.single.localPath, export.path);
      expect(firstAccount.document, isNull);

      firstAccount.rejectWrites = false;
      firstAccount.conflicts = 1;
      await store.sync();
      final cloudData = jsonEncode(firstAccount.document!.data);
      expect(cloudData, contains('Guest playlist'));
      expect(cloudData, contains('Guest export'));
      expect(cloudData, isNot(contains(jsonEncode(export.path))));

      await store.attachAccount('bob');
      expect(store.playlists, isEmpty);
      expect(store.exports, isEmpty);
      await store.createPlaylist('Bob playlist');

      await store.attachAccount(null);
      expect(store.playlists, isEmpty);
      expect(store.exports, isEmpty);
      await store.attachAccount('alice');
      expect(store.playlists.single.name, 'Guest playlist');
      expect(store.exports.single.localPath, export.path);
    },
  );

  test('a deleted playlist stays deleted when a stale device syncs', () async {
    final first = await createStore();
    await first.attachAccount('alice');
    final removed = await first.createPlaylist('Remove me');
    await first.sync();

    final stale = await createStore();
    await stale.attachAccount('alice');
    await stale.sync();
    expect(stale.playlists.single.id, removed);

    await first.deletePlaylist(removed);
    await first.sync();
    await stale.createPlaylist('Keep me');
    await stale.sync();

    expect(stale.playlists.map((playlist) => playlist.name), ['Keep me']);
    await first.sync();
    expect(first.playlists.map((playlist) => playlist.name), ['Keep me']);
  });
}
