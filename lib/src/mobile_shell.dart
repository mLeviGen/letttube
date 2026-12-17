import 'package:material_ui/material_ui.dart';

import 'destination.dart';
import 'l10n.dart';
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
  Widget build(BuildContext context) => Scaffold(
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
    bottomNavigationBar: LettTubeTabs(
      selected: widget.selected,
      onSelected: widget.onSelected,
    ),
  );
}

/// Floating pill tab bar, the same shape as the LettList phone tabs.
class LettTubeTabs extends StatelessWidget {
  const LettTubeTabs({
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final Destination selected;
  final ValueChanged<Destination> onSelected;

  @override
  Widget build(BuildContext context) {
    final lt = context.lt;
    final duration = LettTubeMotion.durationOf(context, LettTubeMotion.normal);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.symmetric(horizontal: kPageGutter),
      child: Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 10),
        child: Material(
          color: lt.surface,
          shape: StadiumBorder(side: BorderSide(color: lt.edge)),
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: SizedBox(
              height: 54,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final destination in Destination.values)
                    Expanded(
                      child: _Tab(
                        destination: destination,
                        selected: destination == selected,
                        duration: duration,
                        onTap: () => onSelected(destination),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.destination,
    required this.selected,
    required this.duration,
    required this.onTap,
  });

  final Destination destination;
  final bool selected;
  final Duration duration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final lt = context.lt;
    final accent = lettTubeAccent(lt.brightness, destination);
    final indicator = lettTubeAccentWash(lt.raised, accent, opacity: .22);
    return Semantics(
      button: true,
      selected: selected,
      label: tr(destination.label),
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: selected ? 1 : 0),
        duration: duration,
        curve: LettTubeMotion.curve,
        builder: (context, t, _) {
          final color = Color.lerp(lt.dim, accent, t)!;
          return Material(
            color: indicator.withValues(alpha: t),
            shape: const StadiumBorder(),
            animationDuration: Duration.zero,
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: onTap,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(destination.icon, size: 22, color: color),
                  const SizedBox(height: 2),
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          tr(destination.label),
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: 11,
                            height: 1.15,
                            color: color,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
