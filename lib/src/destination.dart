import 'package:material_ui/material_ui.dart';
import 'package:letttube_core/letttube_core.dart';

enum Destination {
  video('Відео', Icons.smart_display_rounded, MediaKind.video),
  audio('Аудіо', Icons.graphic_eq_rounded, MediaKind.audio),
  library('Бібліотека', Icons.video_library_rounded),
  settings('Налаштування', Icons.tune_rounded);

  const Destination(this.label, this.icon, [this.mediaKind]);

  final String label;
  final IconData icon;
  final MediaKind? mediaKind;
}
