import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'desktop_window.dart';
import 'l10n.dart';
import 'motion.dart';
import 'theme.dart';
import 'ui.dart';

/// Settings laid out like LettList: theme tiles, language tiles, vibration
/// levels on phones, app switches and the downloads folder on desktop.
class LettTubeSettingsPage extends StatelessWidget {
  const LettTubeSettingsPage({
    required this.theme,
    required this.onThemeChanged,
    required this.animations,
    required this.onAnimationsChanged,
    required this.language,
    required this.onLanguageChanged,
    required this.vibration,
    required this.onVibrationChanged,
    this.downloadsFolder,
    this.customDownloadsFolder = false,
    this.onDownloadFolderChanged,
    this.railCentered,
    this.onRailCenteredChanged,
    super.key,
  });

  final ThemeMode theme;
  final ValueChanged<ThemeMode> onThemeChanged;
  final bool animations;
  final ValueChanged<bool> onAnimationsChanged;
  final String language;
  final ValueChanged<String> onLanguageChanged;
  final String vibration;
  final ValueChanged<String> onVibrationChanged;
  final Directory? downloadsFolder;
  final bool customDownloadsFolder;
  final ValueChanged<String?>? onDownloadFolderChanged;

  /// Rail position on desktop; null hides the setting (phones).
  final bool? railCentered;
  final ValueChanged<bool>? onRailCenteredChanged;

  static const _themeNames = {
    ThemeMode.system: 'Системна',
    ThemeMode.light: 'Світла',
    ThemeMode.dark: 'Темна',
  };

  static const _vibrationNames = {
    'off': 'Вимк.',
    'light': 'Легка',
    'medium': 'Середня',
    'strong': 'Сильна',
  };

  Future<void> _changeFolder(Directory current) async {
    final picked = await DesktopWindow.pickFolder(current.path);
    if (picked == null || picked.isEmpty) return;
    onDownloadFolderChanged?.call(picked);
  }

  @override
  Widget build(BuildContext context) {
    final lt = context.lt;
    final folder = downloadsFolder;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(tr('Тема'), first: true),
        Row(
          children: [
            for (final (index, mode) in _themeNames.keys.indexed) ...[
              if (index > 0) const SizedBox(width: 10),
              Expanded(
                child: _ThemeTile(
                  mode: mode,
                  label: tr(_themeNames[mode]!),
                  selected: theme == mode,
                  onTap: () {
                    LettTubeHaptics.tap();
                    onThemeChanged(mode);
                  },
                ),
              ),
            ],
          ],
        ),
        if (railCentered case final centered?) ...[
          SectionLabel(tr('Вкладки')),
          Row(
            children: [
              Expanded(
                child: ChoiceTile(
                  key: const ValueKey('rail-top'),
                  label: tr('Зверху'),
                  selected: !centered,
                  onTap: () => onRailCenteredChanged?.call(false),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ChoiceTile(
                  key: const ValueKey('rail-center'),
                  label: tr('По центру'),
                  selected: centered,
                  onTap: () => onRailCenteredChanged?.call(true),
                ),
              ),
            ],
          ),
        ],
        SectionLabel(tr('Мова')),
        _ChoiceGrid(
          children: [
            for (final mode in LettTubeL10n.modes)
              ChoiceTile(
                key: ValueKey('language-$mode'),
                label: trLanguageName(mode),
                selected: language == mode,
                onTap: () {
                  LettTubeHaptics.tap();
                  onLanguageChanged(mode);
                },
              ),
          ],
        ),
        if (LettTubeHaptics.supported) ...[
          SectionLabel(tr('Вібрація')),
          Row(
            children: [
              for (final (index, level) in LettTubeHaptics.levels.indexed) ...[
                if (index > 0) const SizedBox(width: 6),
                Expanded(
                  child: ChoiceTile(
                    key: ValueKey('vibration-$level'),
                    label: tr(_vibrationNames[level]!),
                    selected: vibration == level,
                    onTap: () => onVibrationChanged(level),
                  ),
                ),
              ],
            ],
          ),
          SectionHint(
            tr(
              'Відгук на натискання: вкладки, перевірка посилання та завантаження.',
            ),
          ),
        ],
        SectionLabel(tr('Застосунок')),
        Card(
          clipBehavior: Clip.antiAlias,
          child: SwitchListTile(
            secondary: Icon(Icons.animation_rounded, color: lt.dim),
            title: Text(tr('Анімації')),
            subtitle: Text(tr('Плавні переходи між вкладками')),
            value: animations,
            onChanged: (value) {
              LettTubeHaptics.tap();
              onAnimationsChanged(value);
            },
          ),
        ),
        if (folder != null) ...[
          SectionLabel(tr('Папка завантажень')),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(kCardInset),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(
                    folder.path,
                    style: TextStyle(color: lt.dim, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () =>
                            unawaited(DesktopWindow.openFolder(folder.path)),
                        icon: const Icon(Icons.folder_open_rounded, size: 18),
                        label: Text(tr('Відкрити')),
                      ),
                      FilledButton.tonalIcon(
                        key: const ValueKey('download-folder-change'),
                        onPressed: () => unawaited(_changeFolder(folder)),
                        icon: const Icon(
                          Icons.drive_file_move_outlined,
                          size: 18,
                        ),
                        label: Text(tr('Змінити…')),
                      ),
                      if (customDownloadsFolder)
                        TextButton(
                          onPressed: () => onDownloadFolderChanged?.call(null),
                          child: Text(tr('Скинути')),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _ChoiceGrid extends StatelessWidget {
  const _ChoiceGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var row = 0; row < children.length; row += 2) ...[
        if (row > 0) const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: children[row]),
            const SizedBox(width: 10),
            Expanded(
              child: row + 1 < children.length
                  ? children[row + 1]
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ],
    ],
  );
}

/// Selectable tile, the same as LettList's rail/language choice tiles.
class ChoiceTile extends StatelessWidget {
  const ChoiceTile({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final lt = context.lt;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? lt.accent : lt.surface,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: AnimatedContainer(
            duration: LettTubeMotion.durationOf(context, LettTubeMotion.quick),
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: selected ? lt.accent : lt.edge),
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? lt.darkInk : lt.ink,
                fontWeight: FontWeight.w600,
                fontSize: 13.5,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Theme preview card like LettList's theme grid.
class _ThemeTile extends StatelessWidget {
  const _ThemeTile({
    required this.mode,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final ThemeMode mode;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  Widget _preview(LettTubeColors colors) => DecoratedBox(
    decoration: BoxDecoration(
      color: colors.ground,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'LettTube',
              maxLines: 1,
              overflow: TextOverflow.clip,
              softWrap: false,
              style: TextStyle(
                color: colors.ink,
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
          ),
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: colors.accent,
              shape: BoxShape.circle,
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final lt = context.lt;
    final preview = switch (mode) {
      ThemeMode.light => _preview(LettTubeColors.light),
      ThemeMode.dark => _preview(LettTubeColors.dark),
      // Follows the device: half light, half dark.
      ThemeMode.system => ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: ColoredBox(color: LettTubeColors.light.ground)),
            Expanded(child: ColoredBox(color: LettTubeColors.dark.ground)),
          ],
        ),
      ),
    };
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: lt.surface,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: AnimatedContainer(
            duration: LettTubeMotion.durationOf(context, LettTubeMotion.quick),
            height: 92,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: selected ? lt.accent : lt.edge,
                width: selected ? 1.8 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: preview),
                const SizedBox(height: 6),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? lt.accent : lt.ink,
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
