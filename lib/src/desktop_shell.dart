import 'package:material_ui/material_ui.dart';

import 'destination.dart';

class DesktopShell extends StatelessWidget {
  const DesktopShell({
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
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Material(
                color: colors.surface,
                borderRadius: BorderRadius.circular(24),
                clipBehavior: Clip.antiAlias,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final destination in Destination.values)
                        IconButton(
                          tooltip: destination.label,
                          isSelected: selected == destination,
                          icon: Icon(destination.icon),
                          style: IconButton.styleFrom(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                            fixedSize: const Size(54, 56),
                            backgroundColor: selected == destination
                                ? colors.secondaryContainer
                                : null,
                            foregroundColor: colors.onSurface,
                          ),
                          onPressed: () => onSelected(destination),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}
