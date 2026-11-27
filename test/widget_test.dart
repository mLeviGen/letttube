import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:letttube/src/app.dart';
import 'package:letttube/src/desktop_shell.dart';
import 'package:letttube/src/mobile_shell.dart';

void main() {
  testWidgets('desktop checks a link using the video form', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.pumpWidget(const LettTubeApp());

    expect(find.byType(DesktopShell), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'https://youtu.be/example');
    await tester.tap(find.byTooltip('��ॢ?�� ��ᨫ����'));
    await tester.pumpAndSettle();

    expect(find.text('YouTube'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'invalid link');
    await tester.tap(find.byTooltip('��ॢ?�� ��ᨫ����'));
    await tester.pumpAndSettle();

    expect(
      find.text('����?�� ����� ��ᨫ���� � http:// ��� https://.'),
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
    await tester.tap(find.byIcon(Icons.graphic_eq));
    await tester.pumpAndSettle();

    expect(find.text('������ ���?�').hitTestable(), findsOneWidget);
  });
}
