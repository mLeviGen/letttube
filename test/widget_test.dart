import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:letthub_sdk/letthub_sdk.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:letttube/src/app.dart';
import 'package:letttube/src/desktop_downloader.dart';
import 'package:letttube/src/desktop_shell.dart';
import 'package:letttube/src/export_options.dart';
import 'package:letttube/src/lettid_account.dart';
import 'package:letttube/src/lettid_settings.dart';
import 'package:letttube/src/mobile_shell.dart';
import 'package:letttube_core/letttube_core.dart';

class _TestDownloader extends DesktopDownloader {
  int lookupCount = 0;
  ExportOptions? lastExport;

  @override
  Future<Duration?> lookupDuration(MediaRequest request) async {
    lookupCount++;
    return const Duration(seconds: 20);
  }

  @override
  Future<File> download(MediaRequest request, {ExportOptions? options}) async {
    lastExport = options;
    return File('fixture.mp3');
  }
}

LettIdAccount _testAccount() {
  final account = LettIdAccount(
    client: LettHubClient(
      appId: LettIdAccount.appId,
      storage: MemorySessionStorage(initialServerUrl: 'http://127.0.0.1:1'),
      deviceMetadata: const DeviceMetadata(name: 'Test', platform: 'windows'),
    ),
  );
  addTearDown(account.dispose);
  return account;
}

void main() {
  testWidgets('desktop checks a link using the video form', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.pumpWidget(
      LettTubeApp(account: _testAccount(), downloader: _TestDownloader()),
    );

    expect(find.byType(DesktopShell), findsOneWidget);
    final field = find.byKey(const ValueKey('media-url')).hitTestable();
    final checkLink = find.byTooltip('Перевірити посилання').hitTestable();
    await tester.enterText(field, 'https://youtu.be/example');
    await tester.tap(checkLink);
    await tester.pumpAndSettle();

    expect(find.text('YouTube'), findsOneWidget);

    await tester.enterText(field, 'invalid link');
    await tester.tap(checkLink);
    await tester.pumpAndSettle();

    expect(
      find.text('Введіть повне посилання з http:// або https://.'),
      findsOneWidget,
    );
    expect(find.text('YouTube'), findsNothing);
  });

  testWidgets('mobile switches to audio via bottom navigation', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.physicalSize = const Size(390, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(LettTubeApp(account: _testAccount()));

    expect(find.byType(MobileShell), findsOneWidget);
    await tester.enterText(
      find.byType(TextField).hitTestable(),
      'https://youtu.be/draft',
    );
    await tester.tap(find.byIcon(Icons.graphic_eq));
    await tester.pumpAndSettle();

    expect(find.text('ЗНАЙТИ АУДІО').hitTestable(), findsOneWidget);
    await tester.tap(find.byIcon(Icons.smart_display_outlined));
    await tester.pumpAndSettle();
    expect(find.text('https://youtu.be/draft').hitTestable(), findsOneWidget);
  });

  testWidgets('settings restore theme and persist animation changes', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    SharedPreferences.setMockInitialValues({
      'theme': 'dark',
      'animations': false,
    });
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      LettTubeApp(account: _testAccount(), preferences: preferences),
    );
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();

    final setting = find.byType(SwitchListTile).hitTestable();
    final accountSettings = find.byType(LettIdSettings);
    expect(accountSettings, findsOneWidget);
    expect(find.text('LettID'), findsOneWidget);
    expect(
      find.descendant(
        of: accountSettings,
        matching: find.byType(TextFormField),
      ),
      findsNWidgets(2),
    );
    expect(Theme.of(tester.element(setting)).brightness, Brightness.dark);
    expect(tester.widget<SwitchListTile>(setting).value, isFalse);
    await tester.tap(setting);
    await tester.pumpAndSettle();
    expect(preferences.getBool('animations'), isTrue);
  });

  testWidgets('mobile swipe updates the media accent without motion', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.physicalSize = const Size(390, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'theme': 'dark',
      'animations': false,
    });
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      LettTubeApp(account: _testAccount(), preferences: preferences),
    );
    await tester.pumpAndSettle();

    final videoHeading = find.text('ЗНАЙТИ ВІДЕО').hitTestable();
    final audioHeading = find.text('ЗНАЙТИ АУДІО').hitTestable();
    final navigation = find.byType(NavigationBar);
    expect(
      tester.widget<Text>(videoHeading).style?.color,
      const Color(0xffc7b5ff),
    );
    expect(
      tester.widget<NavigationBar>(navigation).animationDuration,
      Duration.zero,
    );

    final pageY = tester.getCenter(videoHeading).dy;
    await tester.dragFrom(Offset(270, pageY), const Offset(-160, 0));
    await tester.pumpAndSettle();
    expect(tester.widget<NavigationBar>(navigation).selectedIndex, 1);
    expect(
      tester.widget<Text>(audioHeading).style?.color,
      const Color(0xff9ce5c5),
    );

    await tester.dragFrom(Offset(120, pageY), const Offset(160, 0));
    await tester.pumpAndSettle();
    expect(tester.widget<NavigationBar>(navigation).selectedIndex, 0);
    expect(videoHeading, findsOneWidget);
  });

  testWidgets('video opens audio with the same URL and trim', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final downloader = _TestDownloader();
    await tester.pumpWidget(
      LettTubeApp(account: _testAccount(), downloader: downloader),
    );
    final url = find.byKey(const ValueKey('media-url')).hitTestable();
    const source = 'https://youtu.be/example';
    await tester.enterText(url, source);
    await tester.tap(find.byTooltip('Перевірити посилання').hitTestable());
    await tester.pumpAndSettle();

    final slider = find.byKey(const ValueKey('media-trim')).hitTestable();
    expect(tester.widget<RangeSlider>(slider).max, 20000);
    tester.widget<RangeSlider>(slider).onChanged!(
      const RangeValues(2500, 12000),
    );
    await tester.pumpAndSettle();
    expect(find.text('0:02.5 – 0:12').hitTestable(), findsOneWidget);
    final button = find.text('До аудіо').hitTestable();
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.text('ЗНАЙТИ АУДІО').hitTestable(), findsOneWidget);
    expect(tester.widget<TextField>(url).controller?.text, source);
    expect(
      tester.widget<RangeSlider>(slider).values,
      const RangeValues(2500, 12000),
    );
    expect(downloader.lookupCount, 1);
    await tester.tap(find.text('Завантажити').hitTestable());
    await tester.pumpAndSettle();
    expect(
      downloader.lastExport?.trim.start,
      const Duration(milliseconds: 2500),
    );
    expect(downloader.lastExport?.trim.end, const Duration(seconds: 12));
  });
}
