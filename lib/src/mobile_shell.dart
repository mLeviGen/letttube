import 'package:material_ui/material_ui.dart';

import 'destination.dart';
import 'motion.dart';

class MobileShell extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(bottom: false, child: body),
      bottomNavigationBar: NavigationBar(
        animationDuration: LettTubeMotion.durationOf(
          context,
          LettTubeMotion.normal,
        ),
        selectedIndex: selected.index,
        labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
        onDestinationSelected: (index) => onSelected(Destination.values[index]),
        destinations: [
          for (final destination in Destination.values)
            NavigationDestination(
              icon: Icon(destination.icon),
              label: destination.label,
            ),
        ],
      ),
    );
  }
}
