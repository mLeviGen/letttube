import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:letttube/src/app.dart';
import 'package:letttube/src/desktop_downloader.dart';
import 'package:letttube/src/desktop_shell.dart';
import 'package:letttube/src/destination.dart';
import 'package:letttube/src/export_options.dart';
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

Finder _tab(String label) =>
    find.descendant(of: find.byType(LettTubeTabs), matching: find.text(label));

void main() {
  testWidgets('desktop checks a link using the video form', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.pumpWidget(LettTubeApp(downloader: _TestDownloader()));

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
    await tester.pumpWidget(LettTubeApp());

    expect(find.byType(MobileShell), findsOneWidget);
    await tester.enterText(
      find.byType(TextField).hitTestable(),
      'https://youtu.be/draft',
    );
    await tester.tap(_tab('Аудіо'));
    await tester.pumpAndSettle();

    expect(find.text('ЗНАЙТИ АУДІО').hitTestable(), findsOneWidget);
    await tester.tap(_tab('Відео'));
    await tester.pumpAndSettle();
    expect(find.text('https://youtu.be/draft').hitTestable(), findsOneWidget);
  });

  testWidgets('settings persist animation, language and vibration', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'theme': 'dark',
      'animations': false,
    });
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(LettTubeApp(preferences: preferences));
    await tester.tap(_tab('Налаштування'));
    await tester.pumpAndSettle();

    final setting = find.byType(SwitchListTile).hitTestable();
    expect(find.text('LettID'), findsNothing);
    expect(Theme.of(tester.element(setting)).brightness, Brightness.dark);
    expect(tester.widget<SwitchListTile>(setting).value, isFalse);
    await tester.tap(setting);
    await tester.pumpAndSettle();
    expect(preferences.getBool('animations'), isTrue);

    await tester.tap(find.byKey(const ValueKey('vibration-strong')));
    await tester.pumpAndSettle();
    expect(preferences.getString('vibration'), 'strong');

    await tester.tap(find.byKey(const ValueKey('language-en')));
    await tester.pumpAndSettle();
    expect(preferences.getString('language'), 'en');
    expect(_tab('Settings'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('language-uk')));
    await tester.pumpAndSettle();
    expect(_tab('Налаштування'), findsOneWidget);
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
    await tester.pumpWidget(LettTubeApp(preferences: preferences));
    await tester.pumpAndSettle();

    final videoHeading = find.text('ЗНАЙТИ ВІДЕО').hitTestable();
    final audioHeading = find.text('ЗНАЙТИ АУДІО').hitTestable();
    final navigation = find.byType(LettTubeTabs);
    expect(tester.widget<LettTubeTabs>(navigation).selected, Destination.video);

    final pageY = tester.getCenter(videoHeading).dy;
    await tester.dragFrom(Offset(270, pageY), const Offset(-160, 0));
    await tester.pumpAndSettle();
    expect(tester.widget<LettTubeTabs>(navigation).selected, Destination.audio);
    expect(audioHeading, findsOneWidget);

    await tester.dragFrom(Offset(120, pageY), const Offset(160, 0));
    await tester.pumpAndSettle();
    expect(tester.widget<LettTubeTabs>(navigation).selected, Destination.video);
    expect(videoHeading, findsOneWidget);
  });

  testWidgets('video opens audio with the same URL and trim', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final downloader = _TestDownloader();
    await tester.pumpWidget(LettTubeApp(downloader: downloader));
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
    await tester.ensureVisible(find.text('До аудіо'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('До аудіо').hitTestable());
    await tester.pumpAndSettle();

    expect(find.text('ЗНАЙТИ АУДІО').hitTestable(), findsOneWidget);
    expect(tester.widget<TextField>(url).controller?.text, source);
    expect(
      tester.widget<RangeSlider>(slider).values,
      const RangeValues(2500, 12000),
    );
    expect(downloader.lookupCount, 1);
    await tester.ensureVisible(find.text('Завантажити').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Завантажити').hitTestable());
    await tester.pumpAndSettle();
    expect(
      downloader.lastExport?.trim.start,
      const Duration(milliseconds: 2500),
    );
    expect(downloader.lastExport?.trim.end, const Duration(seconds: 12));
  });

  testWidgets('desktop burger menu opens settings and rail moves to center', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'animations': false});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      LettTubeApp(preferences: preferences, downloader: _TestDownloader()),
    );
    await tester.pumpAndSettle();

    final rail = find.byKey(const Key('desktop-rail-panel'));
    final topY = tester.getTopLeft(rail).dy;
    await tester.tap(find.byKey(const Key('desktop-menu-button')));
    await tester.pumpAndSettle();
    final menu = find.byKey(const Key('desktop-window-menu'));
    expect(menu, findsOneWidget);
    await tester.tap(
      find.descendant(of: menu, matching: find.text('Налаштування')),
    );
    await tester.pumpAndSettle();
    expect(menu, findsNothing);

    await tester.tap(find.byKey(const ValueKey('rail-center')).hitTestable());
    await tester.pumpAndSettle();
    expect(preferences.getBool('railCentered'), isTrue);
    expect(tester.getTopLeft(rail).dy, greaterThan(topY + 100));
  });
}
