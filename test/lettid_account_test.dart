import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:letthub_sdk/letthub_sdk.dart';
import 'package:letttube/src/lettid_account.dart';

class _UnavailableHub extends LettHubClient {
  _UnavailableHub(LettIdSessionStorage storage)
    : super(
        appId: LettIdAccount.appId,
        storage: storage,
        deviceMetadata: const DeviceMetadata(name: 'Test', platform: 'windows'),
      );

  ApiException failure = const ApiException(0, 'network_error');

  @override
  Future<User> getMe() async => throw failure;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'restores a cached profile offline and clears it after revocation',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      addTearDown(() => FlutterSecureStorage.setMockInitialValues({}));
      final storage = LettIdSessionStorage();
      final expires = DateTime.now()
          .add(const Duration(days: 1))
          .millisecondsSinceEpoch;
      final tokens = Tokens(
        accessToken: 'test-access-token',
        accessExpiresAt: expires,
        refreshToken: 'test-refresh-token',
        refreshExpiresAt: expires,
      );
      const user = User(
        id: 'alice-id',
        username: 'alice',
        displayName: 'Alice',
        avatarRev: 0,
        localSyncKey: '',
        createdAt: 0,
      );
      await storage.writeProfile(tokens, user);
      final client = _UnavailableHub(storage);
      final account = LettIdAccount(client: client);
      addTearDown(account.dispose);

      await account.restore();
      expect(account.user?.id, user.id);
      expect(account.user?.displayName, user.displayName);
      expect(account.hasSession, isTrue);
      expect(account.offline, isTrue);

      client.failure = const ApiException(401, 'unauthorized');
      await account.revalidate();
      expect(account.user, isNull);
      expect(account.hasSession, isFalse);
      expect(account.offline, isFalse);
      expect(client.currentTokens, isNull);
      expect(await storage.readTokens(), isNull);
      expect(await storage.readProfile(tokens), isNull);
    },
  );
}
