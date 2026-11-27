# LettTube

LettTube is a Flutter application for preparing audio and video downloads.
This scaffold validates HTTP(S) links locally and recognizes common source
domains. It does not fetch metadata, download media, or convert files.
Recognizing a source does not indicate download support.

## Run

Install Flutter 3.50 with the tooling for your target platform.

```sh
flutter pub get
flutter run -d windows
flutter devices
flutter run -d <device-id>
```

Use the Windows command on Windows with Visual Studio's Desktop development
with C++ workload. For Android, select an Android device or emulator from
`flutter devices`. For iOS, use macOS with Xcode and select an iPhone simulator
or device.

## Project layout

- `lib/src/desktop_shell.dart` contains the desktop layout with side navigation.
- `lib/src/mobile_shell.dart` contains the mobile layout with bottom navigation.
- `lib/src/media_page.dart` contains the shared link form.
- `packages/letttube_core` contains the media request model and URL validation.
  This is a pure Dart package that a bot or service can import.
- `windows/`, `android/`, and `ios/` contain the native build targets.

```sh
flutter analyze
flutter test
```
