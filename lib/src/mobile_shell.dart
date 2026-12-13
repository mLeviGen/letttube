import 'package:material_ui/material_ui.dart';

import 'destination.dart';
import 'motion.dart';
import 'theme.dart';

class MobileShell extends StatefulWidget {
  const MobileShell({
    required this.selected,
    required this.onSelected,
    required this.body,
    super.key,
  });

  final Destination selected;
  final ValueChanged<Destination> onSelected;
  final Widget body;

  @override
  State<MobileShell> createState() => _MobileShellState();
}

class _MobileShellState extends State<MobileShell> {
  double _dragDistance = 0;

  void _finishSwipe(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final distance = _dragDistance;
    if (distance.abs() < 56 && (distance.abs() < 20 || velocity.abs() < 450)) {
      return;
    }

    final index = widget.selected.index + (distance.isNegative ? 1 : -1);
    if (index >= 0 && index < Destination.values.length) {
      widget.onSelected(Destination.values[index]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final duration = LettTubeMotion.durationOf(context, LettTubeMotion.normal);
    final indicator = lettTubeAccentWash(
      colors.surface,
      lettTubeAccent(theme.brightness, widget.selected),
    );
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onHorizontalDragStart: (_) => _dragDistance = 0,
          onHorizontalDragUpdate: (details) {
            _dragDistance += details.primaryDelta ?? 0;
          },
          onHorizontalDragEnd: _finishSwipe,
          child: widget.body,
        ),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border(top: BorderSide(color: colors.outlineVariant)),
        ),
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: indicator),
          duration: duration,
          curve: LettTubeMotion.curve,
          builder: (context, color, _) => NavigationBar(
            height: 68,
            animationDuration: duration,
            indicatorColor: color,
            selectedIndex: widget.selected.index,
            labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
            onDestinationSelected: (index) =>
                widget.onSelected(Destination.values[index]),
            destinations: [
              for (final destination in Destination.values)
                NavigationDestination(
                  icon: Icon(destination.icon),
                  selectedIcon: Icon(
                    destination.icon,
                    color: lettTubeAccent(theme.brightness, destination),
                  ),
                  label: destination.label,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
