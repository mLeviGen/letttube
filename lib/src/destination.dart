import 'package:material_ui/material_ui.dart';
import 'package:letttube_core/letttube_core.dart';

enum Destination {
  video('Відео', Icons.smart_display_outlined, MediaKind.video),
  audio('Аудіо', Icons.graphic_eq, MediaKind.audio),
  library('Бібліотека', Icons.collections_bookmark_outlined),
  settings('Налаштування', Icons.settings_outlined);

  const Destination(this.label, this.icon, [this.mediaKind]);

  final String label;
  final IconData icon;
  final MediaKind? mediaKind;
}
