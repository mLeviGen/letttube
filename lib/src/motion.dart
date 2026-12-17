import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Tap feedback on phones. The level is stored in settings, like LettList.
class LettTubeHaptics {
  LettTubeHaptics._();

  static const levels = ['off', 'light', 'medium', 'strong'];

  /// 'off' | 'light' | 'medium' | 'strong'
  static String level = 'medium';

  static String normalize(Object? value) =>
      levels.contains(value) ? value! as String : 'medium';

  static bool get supported =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  static void tap() {
    if (!supported || level == 'off') return;
    unawaited(switch (level) {
      'light' => HapticFeedback.lightImpact(),
      'strong' => HapticFeedback.heavyImpact(),
      _ => HapticFeedback.mediumImpact(),
    });
  }
}

void lettTubeSelectionFeedback() => LettTubeHaptics.tap();

class LettTubeMotion extends InheritedWidget {
  const LettTubeMotion({
    required this.enabled,
    required super.child,
    super.key,
  });

  static const curve = Curves.easeOutCubic;
  static const quick = Duration(milliseconds: 150);
  static const normal = Duration(milliseconds: 220);

  final bool enabled;

  static Duration durationOf(BuildContext context, Duration duration) {
    final motion = context.dependOnInheritedWidgetOfExactType<LettTubeMotion>();
    return motion?.enabled == false || MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : duration;
  }

  @override
  bool updateShouldNotify(LettTubeMotion oldWidget) =>
      oldWidget.enabled != enabled;
}
