# LettTube

LettTube is a Flutter application for downloading video and extracting audio.

## Windows downloads

Make sure `yt-dlp.exe`, `ffmpeg.exe`, and `ffprobe.exe` are on PATH before
launching LettTube. Keep yt-dlp current for site compatibility. Some extractors,
including YouTube, may also require a JavaScript runtime.

Paste a link in the video or audio tab, check it, then choose the export settings.
Drag the two trim handles to select a segment once the source duration is available.
Choose MP4 or WebM for video, and
MP3, M4A, or WAV for audio. Video supports a height limit, quality presets,
target video bitrate and muting. Compressed audio supports an audio bitrate.
**До аудіо** opens the same source and trim in the audio tab.
Files go to `%USERPROFILE%\Downloads\LettTube`. Each operation saves one media
item.

## Android downloads

The Android exporter saves compatible video as MP4 and compatible AAC audio as
M4A. It keeps the original encoding. Video trimming starts at a keyframe.
On Android 10 and later, files appear in Downloads/LettTube. On older Android
versions, open exports from the Library tab.

## LettID and library

The Library tab shows export history and playlists. Sign in from Settings with
a LettID username and password or a pairing code. Android and iOS can also scan
a pairing QR code from LettHub. The library stores changes offline and syncs
history and playlists when the account can reach LettHub. Exported media files
stay on the device where they were downloaded. Guest library data joins the first
LettID account used on the device.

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
