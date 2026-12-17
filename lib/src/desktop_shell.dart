import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_window.dart';
import 'destination.dart';
import 'l10n.dart';
import 'motion.dart';
import 'theme.dart';

/// Desktop layout like LettList: a title bar with the burger menu, the rail of
/// tabs on the left and the page on the right.
class DesktopShell extends StatefulWidget {
  const DesktopShell({
    required this.selected,
    required this.onSelected,
    required this.body,
    this.railCentered = false,
    super.key,
  });

  static const _itemWidth = 64.0;
  static const _itemHeight = 54.0;
  static const _itemGap = 2.0;
  static const titleBarHeight = 44.0;

  final Destination selected;
  final ValueChanged<Destination> onSelected;
  final Widget body;
  final bool railCentered;

  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell> {
  bool _menuOpen = false;
  bool _alwaysOnTop = false;

  @override
  void initState() {
    super.initState();
    DesktopWindow.listen();
  }

  void _toggleMenu() => setState(() => _menuOpen = !_menuOpen);

  void _closeMenu() {
    if (_menuOpen) setState(() => _menuOpen = false);
  }

  void _toggleAlwaysOnTop() {
    setState(() => _alwaysOnTop = !_alwaysOnTop);
    unawaited(DesktopWindow.setAlwaysOnTop(_alwaysOnTop));
  }

  @override
  Widget build(BuildContext context) {
    final lt = context.lt;
    return CallbackShortcuts(
      bindings: {
        for (final destination in Destination.values)
          SingleActivator(
            LogicalKeyboardKey(
              LogicalKeyboardKey.digit1.keyId + destination.index,
            ),
            control: true,
          ): () =>
              widget.onSelected(destination),
        const SingleActivator(LogicalKeyboardKey.escape): _closeMenu,
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _TitleBar(onMenu: _toggleMenu, menuOpen: _menuOpen),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _rail(lt),
                      Expanded(child: widget.body),
                    ],
                  ),
                ),
              ],
            ),
            if (_menuOpen) ...[
              Positioned.fill(
                top: DesktopShell.titleBarHeight,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: _closeMenu,
                ),
              ),
              Positioned(
                left: 10,
                top: DesktopShell.titleBarHeight + 2,
                child: _WindowMenu(
                  alwaysOnTop: _alwaysOnTop,
                  onClose: _closeMenu,
                  onSettings: () => widget.onSelected(Destination.settings),
                  onAlwaysOnTop: _toggleAlwaysOnTop,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _rail(LettTubeColors lt) {
    final selected = widget.selected;
    final accent = lettTubeAccent(lt.brightness, selected);
    final duration = LettTubeMotion.durationOf(context, LettTubeMotion.normal);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 14),
      child: Align(
        alignment: widget.railCentered ? Alignment.center : Alignment.topCenter,
        child: DecoratedBox(
          key: const Key('desktop-rail-panel'),
          decoration: BoxDecoration(
            color: lt.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: lt.edge),
          ),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Stack(
              children: [
                AnimatedPositioned(
                  duration: duration,
                  curve: LettTubeMotion.curve,
                  left: 0,
                  right: 0,
                  top:
                      selected.index *
                          (DesktopShell._itemHeight + DesktopShell._itemGap) +
                      DesktopShell._itemGap / 2,
                  height: DesktopShell._itemHeight,
                  child: AnimatedContainer(
                    duration: duration,
                    curve: LettTubeMotion.curve,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final destination in Destination.values)
                      _RailButton(
                        destination: destination,
                        selected: destination == selected,
                        onTap: () => widget.onSelected(destination),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TitleBar extends StatelessWidget {
  const _TitleBar({required this.onMenu, required this.menuOpen});

  final VoidCallback onMenu;
  final bool menuOpen;

  @override
  Widget build(BuildContext context) {
    final lt = context.lt;
    final frame = DesktopWindow.customFrame;
    return SizedBox(
      height: DesktopShell.titleBarHeight,
      child: Padding(
        padding: const EdgeInsets.only(left: 8, right: 6),
        child: Row(
          children: [
            _CaptionButton(
              key: const Key('desktop-menu-button'),
              tooltip: tr('Меню'),
              icon: Icons.menu_rounded,
              iconSize: 19,
              active: menuOpen,
              onPressed: onMenu,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onPanStart: frame
                    ? (_) => unawaited(DesktopWindow.startDrag())
                    : null,
                onDoubleTap: frame
                    ? () => unawaited(DesktopWindow.maximizeToggle())
                    : null,
                child: SizedBox(
                  height: DesktopShell.titleBarHeight,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'LettTube',
                      style: TextStyle(
                        color: lt.ink.withValues(alpha: .88),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (frame) ...[
              _CaptionButton(
                tooltip: tr('Згорнути'),
                icon: Icons.remove_rounded,
                iconSize: 18,
                onPressed: () => unawaited(DesktopWindow.minimize()),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: DesktopWindow.maximized,
                builder: (context, maximized, _) => _CaptionButton(
                  tooltip: maximized ? tr('Відновити') : tr('Розгорнути'),
                  icon: maximized
                      ? Icons.filter_none_rounded
                      : Icons.crop_square_rounded,
                  iconSize: 15,
                  onPressed: () => unawaited(DesktopWindow.maximizeToggle()),
                ),
              ),
              _CaptionButton(
                tooltip: tr('Закрити'),
                icon: Icons.close_rounded,
                iconSize: 17,
                destructiveHover: true,
                onPressed: () => unawaited(DesktopWindow.close()),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CaptionButton extends StatelessWidget {
  const _CaptionButton({
    required this.tooltip,
    required this.icon,
    required this.iconSize,
    required this.onPressed,
    this.active = false,
    this.destructiveHover = false,
    super.key,
  });

  final String tooltip;
  final IconData icon;
  final double iconSize;
  final VoidCallback onPressed;
  final bool active;
  final bool destructiveHover;

  @override
  Widget build(BuildContext context) {
    final lt = context.lt;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? lt.hover : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          hoverColor: destructiveHover
              ? lt.error.withValues(alpha: .2)
              : lt.hover,
          child: SizedBox(
            width: 36,
            height: 32,
            child: Icon(icon, size: iconSize, color: lt.ink),
          ),
        ),
      ),
    );
  }
}

class _WindowMenu extends StatelessWidget {
  const _WindowMenu({
    required this.alwaysOnTop,
    required this.onClose,
    required this.onSettings,
    required this.onAlwaysOnTop,
  });

  final bool alwaysOnTop;
  final VoidCallback onClose;
  final VoidCallback onSettings;
  final VoidCallback onAlwaysOnTop;

  @override
  Widget build(BuildContext context) {
    final lt = context.lt;
    final frame = DesktopWindow.customFrame;

    Widget item(
      String label,
      IconData icon,
      VoidCallback onTap, {
      Color? color,
      bool checked = false,
    }) => Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          onClose();
          onTap();
        },
        hoverColor: color?.withValues(alpha: .14) ?? lt.hover,
        child: SizedBox(
          height: 34,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Icon(icon, size: 17, color: color ?? lt.dim),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: color ?? lt.ink,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (checked)
                  Icon(Icons.check_rounded, size: 16, color: lt.accent),
              ],
            ),
          ),
        ),
      ),
    );

    Widget divider() => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Divider(height: 1, indent: 0, endIndent: 0, color: lt.edge),
    );

    return Material(
      key: const Key('desktop-window-menu'),
      color: lt.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: lt.edge),
      ),
      shadowColor: Colors.black,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: lt.isLight ? .12 : .4),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: SizedBox(
          width: 224,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                item(tr('Налаштування'), Icons.tune_rounded, onSettings),
                if (frame) ...[
                  divider(),
                  item(
                    tr('Згорнути'),
                    Icons.remove_rounded,
                    () => unawaited(DesktopWindow.minimize()),
                  ),
                  item(
                    DesktopWindow.maximized.value
                        ? tr('Відновити')
                        : tr('Розгорнути'),
                    DesktopWindow.maximized.value
                        ? Icons.filter_none_rounded
                        : Icons.crop_square_rounded,
                    () => unawaited(DesktopWindow.maximizeToggle()),
                  ),
                  item(
                    tr('Поверх вікон'),
                    Icons.push_pin_outlined,
                    onAlwaysOnTop,
                    checked: alwaysOnTop,
                  ),
                  divider(),
                  item(
                    tr('Вихід'),
                    Icons.power_settings_new_rounded,
                    () => unawaited(DesktopWindow.close()),
                    color: lt.error,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RailButton extends StatefulWidget {
  const _RailButton({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final Destination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_RailButton> createState() => _RailButtonState();
}

class _RailButtonState extends State<_RailButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final lt = context.lt;
    final selected = widget.selected;
    final duration = LettTubeMotion.durationOf(context, LettTubeMotion.quick);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: DesktopShell._itemGap / 2),
      child: Tooltip(
        message: tr(widget.destination.label),
        child: Semantics(
          button: true,
          selected: selected,
          label: tr(widget.destination.label),
          excludeSemantics: true,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onTap,
              child: AnimatedContainer(
                duration: duration,
                curve: LettTubeMotion.curve,
                width: DesktopShell._itemWidth,
                height: DesktopShell._itemHeight,
                decoration: BoxDecoration(
                  color: !selected && _hovered
                      ? lt.hover.withValues(alpha: .55)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: selected ? 1 : 0),
                  duration: duration,
                  curve: LettTubeMotion.curve,
                  builder: (context, t, _) {
                    final color = Color.lerp(lt.dim, lt.darkInk, t)!;
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(widget.destination.icon, size: 21, color: color),
                        const SizedBox(height: 3),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              tr(widget.destination.label),
                              maxLines: 1,
                              softWrap: false,
                              style: TextStyle(
                                color: color,
                                fontSize: 10,
                                height: 1.1,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
