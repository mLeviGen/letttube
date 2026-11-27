import 'package:material_ui/material_ui.dart';
import 'package:letttube_core/letttube_core.dart';

import 'motion.dart';

class MediaPage extends StatefulWidget {
  const MediaPage({required this.kind, super.key});

  final MediaKind kind;

  @override
  State<MediaPage> createState() => _MediaPageState();
}

class _MediaPageState extends State<MediaPage> {
  final _controller = TextEditingController();
  String? _error;
  MediaRequest? _request;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    try {
      final request = MediaRequest.parse(_controller.text, kind: widget.kind);
      setState(() {
        _error = null;
        _request = request;
      });
    } on FormatException {
      setState(() {
        _request = null;
        _error = 'Введіть повне посилання з http:// або https://.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final request = _request;
    final shape = OutlineInputBorder(
      borderRadius: BorderRadius.circular(32),
      borderSide: BorderSide.none,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.kind == MediaKind.video ? 'ЗНАЙТИ ВІДЕО' : 'ЗНАЙТИ АУДІО',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge?.copyWith(
            color: theme.colorScheme.onSurface,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.35,
          ),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _controller,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.search,
          autocorrect: false,
          onSubmitted: (_) => _submit(),
          onChanged: (_) {
            if (_error != null || _request != null) {
              setState(() {
                _error = null;
                _request = null;
              });
            }
          },
          decoration: InputDecoration(
            hintText: 'Посилання на відео або аудіо',
            filled: true,
            fillColor: theme.colorScheme.surfaceContainerHighest,
            border: shape,
            focusedBorder: shape.copyWith(
              borderSide: BorderSide(color: theme.colorScheme.primary),
            ),
            errorText: _error,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 14,
            ),
            suffixIcon: IconButton(
              tooltip: 'Перевірити посилання',
              onPressed: _submit,
              icon: const Icon(Icons.search),
            ),
          ),
        ),
        AnimatedSwitcher(
          duration: LettTubeMotion.durationOf(context, LettTubeMotion.normal),
          switchInCurve: LettTubeMotion.curve,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => SizeTransition(
            alignment: Alignment.topCenter,
            sizeFactor: animation,
            child: FadeTransition(opacity: animation, child: child),
          ),
          child: request == null
              ? null
              : Padding(
                  padding: const EdgeInsets.only(top: 18),
                  child: Semantics(
                    liveRegion: true,
                    child: ListTile(
                      leading: const Icon(Icons.link),
                      title: Text(request.source.label ?? request.url.host),
                      subtitle: const Text(
                        'Посилання прийнято. Завантаження ще недоступне.',
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}
