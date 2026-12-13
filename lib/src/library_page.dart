import 'package:material_ui/material_ui.dart';

import 'library.dart';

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
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (store.accountId != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(switch (store.syncState) {
                LibrarySyncState.local => 'Бібліотека на пристрої',
                LibrarySyncState.syncing => 'Синхронізація бібліотеки…',
                LibrarySyncState.synced => 'Бібліотеку синхронізовано',
                LibrarySyncState.waiting => 'Очікує на синхронізацію',
              }),
              trailing: IconButton(
                onPressed: store.syncState == LibrarySyncState.syncing
                    ? null
                    : store.sync,
                tooltip: 'Синхронізувати бібліотеку',
                icon: const Icon(Icons.sync),
              ),
            ),
          _heading(context, 'Історія експорту'),
          if (store.exports.isEmpty)
            const ListTile(title: Text('Збережених експортів поки немає.')),
          for (final item in store.exports) _exportTile(context, item),
          const SizedBox(height: 16),
          _heading(
            context,
            'Плейлисти',
            action: IconButton(
              tooltip: 'Створити плейлист',
              icon: const Icon(Icons.playlist_add),
              onPressed: () => _editName(context),
            ),
          ),
          if (store.playlists.isEmpty)
            const ListTile(title: Text('Плейлистів поки немає.')),
          for (final playlist in store.playlists) _playlist(context, playlist),
        ],
      ),
    );
  }

  Widget _heading(BuildContext context, String title, {Widget? action}) => Row(
    children: [
      Expanded(
        child: Text(title, style: Theme.of(context).textTheme.titleLarge),
      ),
      ?action,
    ],
  );

  Widget _exportTile(BuildContext context, LibraryExport item) {
    final path = item.localPath;
    final url = item.sourceUrl;
    final formats = MaterialLocalizations.of(context);
    return ListTile(
      leading: const Icon(Icons.file_download_outlined),
      title: Text(item.title),
      subtitle: Text(formats.formatShortDate(item.exportedAt)),
      trailing: Wrap(
        children: [
          if (path != null)
            IconButton(
              tooltip: 'Відкрити файл',
              icon: const Icon(Icons.folder_open),
              onPressed: () => _perform(context, () => onOpenLocalFile(path)),
            ),
          if (url != null)
            IconButton(
              tooltip: 'Відкрити посилання в LettTube',
              icon: const Icon(Icons.link),
              onPressed: () => _perform(context, () => onOpenLink(url)),
            ),
        ],
      ),
    );
  }

  Widget _playlist(BuildContext context, LibraryPlaylist playlist) {
    return Card(
      key: ValueKey((store.accountId, playlist.id)),
      child: ExpansionTile(
        leading: const Icon(Icons.playlist_play),
        title: Text(playlist.name),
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
              trailing: IconButton(
                tooltip: 'Видалити посилання',
                icon: const Icon(Icons.close),
                onPressed: () => _perform(
                  context,
                  () => store.removeLink(playlist.id, link.id),
                ),
              ),
            ),
          Wrap(
            children: [
              TextButton.icon(
                onPressed: () => _addLink(context, playlist),
                icon: const Icon(Icons.add_link),
                label: const Text('Додати посилання'),
              ),
              IconButton(
                tooltip: 'Перейменувати плейлист',
                onPressed: () => _editName(context, playlist: playlist),
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                tooltip: 'Видалити плейлист',
                onPressed: () => _deletePlaylist(context, playlist),
                icon: const Icon(Icons.delete_outline),
              ),
            ],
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
        title: playlist == null ? 'Новий плейлист' : 'Перейменувати плейлист',
        label: 'Назва',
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
      builder: (_) => const _LibraryFields(
        title: 'Додати посилання',
        label: 'Посилання',
        additionalLabel: 'Назва (необов’язково)',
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
        title: const Text('Видалити плейлист?'),
        content: Text(playlist.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Скасувати'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Видалити'),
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
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } on Exception {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не вдалося виконати дію.')),
        );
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
                  ? 'Заповніть поле.'
                  : null,
            ),
            if (extra != null)
              TextFormField(
                controller: _extra,
                decoration: InputDecoration(labelText: extra),
                onFieldSubmitted: (_) => _save(),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Скасувати'),
        ),
        FilledButton(onPressed: _save, child: const Text('Зберегти')),
      ],
    );
  }
}
