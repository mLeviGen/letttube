import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

void lettTubeSelectionFeedback() {
  if (defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS) {
    unawaited(HapticFeedback.selectionClick());
  }
}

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
