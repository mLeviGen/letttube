import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'library.dart';
import 'theme.dart';
import 'ui.dart';

class LettTubeLibraryPage extends StatelessWidget {
  const LettTubeLibraryPage({
    required this.store,
    required this.onOpenLink,
    required this.onOpenLocalFile,
    super.key,
  });

  final LettTubeLibraryStore store;
  final Future<void> Function(String) onOpenLink;
  final Future<void> Function(String) onOpenLocalFile;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final lt = context.lt;
        final exports = store.exports;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (store.accountId != null) ...[
              Card(
                child: ListTile(
                  leading: Icon(switch (store.syncState) {
                    LibrarySyncState.synced => Icons.cloud_done_rounded,
                    LibrarySyncState.syncing => Icons.cloud_sync_rounded,
                    LibrarySyncState.waiting => Icons.cloud_queue_rounded,
                    LibrarySyncState.local => Icons.phone_android_rounded,
                  }, color: lt.accent),
                  title: Text(switch (store.syncState) {
                    LibrarySyncState.local => tr('Бібліотека на пристрої'),
                    LibrarySyncState.syncing => tr('Синхронізація бібліотеки…'),
                    LibrarySyncState.synced => tr('Бібліотеку синхронізовано'),
                    LibrarySyncState.waiting => tr('Очікує на синхронізацію'),
                  }),
                  subtitle: Text(tr('Синхронізація через LettID')),
                  trailing: _EdgeIconButton(
                    onPressed: store.syncState == LibrarySyncState.syncing
                        ? null
                        : store.sync,
                    tooltip: tr('Синхронізувати бібліотеку'),
                    icon: Icons.sync_rounded,
                  ),
                ),
              ),
              const SizedBox(height: 4),
            ],
            SectionLabel(
              tr('Історія експорту'),
              first: store.accountId == null,
            ),
            if (exports.isEmpty)
              _EmptyCard(
                icon: Icons.download_rounded,
                text: tr('Збережених експортів поки немає.'),
              )
            else
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (final (index, item) in exports.indexed) ...[
                      if (index > 0) const Divider(indent: 56),
                      _exportTile(context, item),
                    ],
                  ],
                ),
              ),
            SectionLabel(
              tr('Плейлисти'),
              action: _EdgeIconButton(
                tooltip: tr('Створити плейлист'),
                icon: Icons.playlist_add_rounded,
                onPressed: () => _editName(context),
              ),
            ),
            if (store.playlists.isEmpty)
              _EmptyCard(
                icon: Icons.queue_music_rounded,
                text: tr('Плейлистів поки немає.'),
              ),
            for (final (index, playlist) in store.playlists.indexed) ...[
              if (index > 0) const SizedBox(height: 10),
              _playlist(context, playlist),
            ],
          ],
        );
      },
    );
  }

  Widget _exportTile(BuildContext context, LibraryExport item) {
    final path = item.localPath;
    final url = item.sourceUrl;
    final formats = MaterialLocalizations.of(context);
    return ListTile(
      leading: const Icon(Icons.file_download_outlined),
      title: Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(formats.formatShortDate(item.exportedAt)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (path != null)
            _EdgeIconButton(
              tooltip: tr('Відкрити файл'),
              icon: Icons.folder_open_rounded,
              onPressed: () => _perform(context, () => onOpenLocalFile(path)),
            ),
          if (url != null)
            _EdgeIconButton(
              tooltip: tr('Відкрити посилання в LettTube'),
              icon: Icons.link_rounded,
              onPressed: () => _perform(context, () => onOpenLink(url)),
            ),
        ],
      ),
    );
  }

  Widget _playlist(BuildContext context, LibraryPlaylist playlist) {
    final count = playlist.links.length;
    return Card(
      key: ValueKey((store.accountId, playlist.id)),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        leading: const Icon(Icons.playlist_play_rounded),
        title: Text(playlist.name),
        subtitle: Text(count == 0 ? tr('Порожній') : trLinkCount(count)),
        children: [
          for (final link in playlist.links)
            ListTile(
              title: Text(link.title),
              subtitle: link.title == link.url
                  ? null
                  : Text(
                      link.url,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
              onTap: () => _perform(context, () => onOpenLink(link.url)),
              trailing: _EdgeIconButton(
                tooltip: tr('Видалити посилання'),
                icon: Icons.close_rounded,
                onPressed: () => _perform(
                  context,
                  () => store.removeLink(playlist.id, link.id),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, kCardInset - 8, 8),
            child: Row(
              children: [
                TextButton.icon(
                  onPressed: () => _addLink(context, playlist),
                  icon: const Icon(Icons.add_link_rounded),
                  label: Text(tr('Додати посилання')),
                ),
                const Spacer(),
                IconButton(
                  tooltip: tr('Перейменувати плейлист'),
                  onPressed: () => _editName(context, playlist: playlist),
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  tooltip: tr('Видалити плейлист'),
                  onPressed: () => _deletePlaylist(context, playlist),
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editName(
    BuildContext context, {
    LibraryPlaylist? playlist,
  }) async {
    final account = store.accountId;
    final values = await showDialog<List<String>>(
      context: context,
      builder: (_) => _LibraryFields(
        title: playlist == null
            ? tr('Новий плейлист')
            : tr('Перейменувати плейлист'),
        label: tr('Назва'),
        initial: playlist?.name,
      ),
    );
    if (!context.mounted || values == null || account != store.accountId) {
      return;
    }
    await _perform(context, () async {
      if (playlist == null) {
        await store.createPlaylist(values.first);
      } else {
        await store.renamePlaylist(playlist.id, values.first);
      }
    });
  }

  Future<void> _addLink(BuildContext context, LibraryPlaylist playlist) async {
    final account = store.accountId;
    final values = await showDialog<List<String>>(
      context: context,
      builder: (_) => _LibraryFields(
        title: tr('Додати посилання'),
        label: tr('Посилання'),
        additionalLabel: tr('Назва (необов’язково)'),
      ),
    );
    if (!context.mounted || values == null || account != store.accountId) {
      return;
    }
    await _perform(
      context,
      () => store.addLink(playlist.id, url: values.first, title: values.last),
    );
  }

  Future<void> _deletePlaylist(
    BuildContext context,
    LibraryPlaylist playlist,
  ) async {
    final account = store.accountId;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(tr('Видалити плейлист?')),
        content: Text(playlist.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('Скасувати')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(tr('Видалити')),
          ),
        ],
      ),
    );
    if (!context.mounted || confirmed != true || account != store.accountId) {
      return;
    }
    await _perform(context, () => store.deletePlaylist(playlist.id));
  }

  Future<void> _perform(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } on FormatException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(tr(error.message))));
      }
    } on Exception {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(tr('Не вдалося виконати дію.'))));
      }
    }
  }
}

class _LibraryFields extends StatefulWidget {
  const _LibraryFields({
    required this.title,
    required this.label,
    this.initial,
    this.additionalLabel,
  });

  final String title;
  final String label;
  final String? initial;
  final String? additionalLabel;

  @override
  State<_LibraryFields> createState() => _LibraryFieldsState();
}

class _LibraryFieldsState extends State<_LibraryFields> {
  late final _primary = TextEditingController(text: widget.initial);
  final _extra = TextEditingController();
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _primary.dispose();
    _extra.dispose();
    super.dispose();
  }

  void _save() {
    if (_form.currentState!.validate()) {
      Navigator.pop(context, [_primary.text, _extra.text]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final extra = widget.additionalLabel;
    return AlertDialog(
      scrollable: true,
      title: Text(widget.title),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              autofocus: true,
              controller: _primary,
              decoration: InputDecoration(labelText: widget.label),
              keyboardType: extra == null ? null : TextInputType.url,
              onFieldSubmitted: extra == null ? (_) => _save() : null,
              validator: (value) => value == null || value.trim().isEmpty
                  ? tr('Заповніть поле.')
                  : null,
            ),
            if (extra != null) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _extra,
                decoration: InputDecoration(labelText: extra),
                onFieldSubmitted: (_) => _save(),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Скасувати')),
        ),
        FilledButton(onPressed: _save, child: Text(tr('Зберегти'))),
      ],
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final lt = context.lt;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: kCardInset,
          vertical: 18,
        ),
        child: Row(
          children: [
            Icon(icon, color: lt.quiet),
            const SizedBox(width: 16),
            Expanded(
              child: Text(text, style: TextStyle(color: lt.dim)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Icon button whose glyph ends on the right content line (UI_RULES §1).
class _EdgeIconButton extends StatelessWidget {
  const _EdgeIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: Icon(icon, size: 22),
    visualDensity: VisualDensity.compact,
    constraints: const BoxConstraints.tightFor(width: 36, height: 36),
    padding: EdgeInsets.zero,
  );
}
