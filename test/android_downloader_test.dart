import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:letttube/src/android_downloader.dart';
import 'package:letttube/src/desktop_downloader.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('app.lettcup.letttube/media');

  test(
    'Android forwards the full MediaStore URI when opening an export',
    () async {
      const location = 'content://media/external/downloads/42';
      MethodCall? invocation;
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        invocation = call;
        return null;
      });
      addTearDown(
        () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );

      await AndroidDownloader.open(location);

      expect(invocation?.method, 'open');
      expect(invocation?.arguments, {'location': location});
    },
  );

  test('Android localizes open errors without exposing native paths', () async {
    const nativePath = '/data/user/0/app.lettcup.letttube/cache/export.mp4';
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(
        code: 'open_failed',
        message: 'No media viewer for $nativePath',
      );
    });
    addTearDown(
      () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );

    await expectLater(
      AndroidDownloader.open('content://media/external/downloads/42'),
      throwsA(
        isA<DownloadFailure>()
            .having(
              (failure) => failure.message,
              'message',
              'Не вдалося відкрити збережений файл.',
            )
            .having(
              (failure) => failure.message,
              'native path',
              isNot(contains(nativePath)),
            ),
      ),
    );
  });
}
