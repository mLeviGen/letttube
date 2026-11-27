import 'package:material_ui/material_ui.dart';
import 'package:letttube_core/letttube_core.dart';

enum Destination {
  video('�?���', Icons.smart_display_outlined, MediaKind.video),
  audio('��?�', Icons.graphic_eq, MediaKind.audio),
  library('�?��?�⥪�', Icons.collections_bookmark_outlined),
  settings('������㢠���', Icons.settings_outlined);

  const Destination(this.label, this.icon, [this.mediaKind]);

  final String label;
  final IconData icon;
  final MediaKind? mediaKind;
}
