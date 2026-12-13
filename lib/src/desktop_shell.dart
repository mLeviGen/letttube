import 'package:material_ui/material_ui.dart';

import 'destination.dart';
import 'motion.dart';
import 'theme.dart';

class DesktopShell extends StatelessWidget {
  const DesktopShell({
    required this.selected,
    required this.onSelected,
    required this.body,
    super.key,
  });

  static const _menuPadding = 16.0;
  static const _itemWidth = 54.0;
  static const _itemHeight = 56.0;

  final Destination selected;
  final ValueChanged<Destination> onSelected;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = lettTubeAccent(theme.brightness, selected);
    final duration = LettTubeMotion.durationOf(context, LettTubeMotion.normal);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            children: [
              Padding(
                padding: const EdgeInsets.all(_menuPadding),
                child: Material(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(24),
                  clipBehavior: Clip.antiAlias,
                  child: SingleChildScrollView(
                    child: Stack(
                      children: [
                        AnimatedPositioned(
                          left: 0,
                          right: 0,
                          top: selected.index * _itemHeight,
                          height: _itemHeight,
                          duration: duration,
                          curve: LettTubeMotion.curve,
                          child: AnimatedContainer(
                            duration: duration,
                            curve: LettTubeMotion.curve,
                            decoration: BoxDecoration(
                              color: lettTubeAccentWash(colors.surface, accent),
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final destination in Destination.values)
                              SizedBox(
                                width: _itemWidth,
                                height: _itemHeight,
                                child: IconButton(
                                  tooltip: destination.label,
                                  isSelected: selected == destination,
                                  icon: Icon(destination.icon),
                                  style: IconButton.styleFrom(
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                    foregroundColor: selected == destination
                                        ? accent
                                        : colors.onSurfaceVariant,
                                  ),
                                  onPressed: () => onSelected(destination),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(child: body),
              if (constraints.maxWidth >= 560)
                const SizedBox(width: _itemWidth + 2 * _menuPadding),
            ],
          ),
        ),
      ),
    );
  }
}
