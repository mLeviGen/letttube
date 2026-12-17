import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:letttube/src/desktop_downloader.dart';
import 'package:letttube/src/destination.dart';
import 'package:letttube/src/l10n.dart';
import 'package:letttube/src/mobile_shell.dart';
import 'package:letttube_core/letttube_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:letttube/src/app.dart';

class _Downloader extends DesktopDownloader {
  @override
  Future<Duration?> lookupDuration(MediaRequest request) async =>
      const Duration(minutes: 1);

  @override
  Future<File> download(MediaRequest request, {Object? options}) async =>
      File('x.mp4');
}

/// Letters that exist in Ukrainian but not in Russian, and the reverse.
final _ukOnly = RegExp('[іїєґІЇЄҐ’]');
final _ruOnly = RegExp('[ыэёъЫЭЁЪ]');

Iterable<String> _texts(WidgetTester tester) sync* {
  for (final widget in tester.allWidgets) {
    if (widget is Text) {
      final value = widget.data ?? widget.textSpan?.toPlainText();
      if (value != null) yield value;
    } else if (widget is Tooltip && widget.message != null) {
      yield widget.message!;
    } else if (widget is TextField) {
      final hint = widget.decoration?.hintText;
      if (hint != null) yield hint;
    }
  }
}

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.windows]) {
    for (final lang in ['ru', 'en', 'uk']) {
      testWidgets('${platform.name} $lang has no strings of another language', (
        tester,
      ) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        addTearDown(() => LettTubeL10n.setMode('uk'));
        tester.view.physicalSize = const Size(1200, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({
          'animations': false,
          'language': lang,
        });
        final preferences = await SharedPreferences.getInstance();
        await tester.pumpWidget(
          LettTubeApp(preferences: preferences, downloader: _Downloader()),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('media-url')).hitTestable(),
          'https://youtu.be/example',
        );
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pumpAndSettle();
        if (platform == TargetPlatform.android) {
          expect(find.byType(LettTubeTabs), findsOneWidget);
        }

        final seen = <String>{..._texts(tester)};
        for (final destination in Destination.values) {
          await tester.tap(
            find.bySemanticsLabel(tr(destination.label)).first,
            warnIfMissed: false,
          );
          await tester.pumpAndSettle();
          seen.addAll(_texts(tester));
        }
        expect(seen, contains(tr('Мова').toUpperCase()));

        final bad = <String>{};
        for (final text in seen) {
          if (text == 'Українська' || text == 'Русский') continue;
          final wrong = lang == 'uk'
              ? _ruOnly.hasMatch(text)
              : _ukOnly.hasMatch(text);
          if (wrong) bad.add(text);
        }
        expect(bad, isEmpty);
      });
    }
  }
}
