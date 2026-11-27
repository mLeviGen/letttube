import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:letttube/src/app.dart';
import 'package:letttube/src/desktop_shell.dart';
import 'package:letttube/src/mobile_shell.dart';

void main() {
  testWidgets('desktop checks a link using the video form', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.pumpWidget(const LettTubeApp());

    expect(find.byType(DesktopShell), findsOneWidget);
    final field = find.byType(TextField).hitTestable();
    await tester.enterText(field, 'https://youtu.be/example');
    await tester.tap(find.byTooltip('Перевірити посилання'));
    await tester.pumpAndSettle();

    expect(find.text('YouTube'), findsOneWidget);

    await tester.enterText(field, 'invalid link');
    await tester.tap(find.byTooltip('Перевірити посилання'));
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
    await tester.pumpWidget(const LettTubeApp());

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
    await tester.pumpWidget(LettTubeApp(preferences: preferences));
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();

    final setting = find.byType(SwitchListTile).hitTestable();
    expect(Theme.of(tester.element(setting)).brightness, Brightness.dark);
    expect(tester.widget<SwitchListTile>(setting).value, isFalse);
    await tester.tap(setting);
    await tester.pumpAndSettle();
    expect(preferences.getBool('animations'), isTrue);
  });
}
