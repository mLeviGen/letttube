import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'lettid_account.dart';

class LettIdSettings extends StatefulWidget {
  const LettIdSettings({required this.account, super.key});

  final LettIdAccount account;

  @override
  State<LettIdSettings> createState() => _LettIdSettingsState();
}

class _LettIdSettingsState extends State<LettIdSettings> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _pairCode = TextEditingController();
  bool _pairing = false;

  bool get _hasCamera =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  void _switchMode() {
    _password.clear();
    _pairCode.clear();
    setState(() => _pairing = !_pairing);
  }

  Future<void> _submit() async {
    if (widget.account.busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    if (_pairing) {
      final code = _pairCode.text;
      _pairCode.clear();
      await widget.account.redeemPairCode(code);
      return;
    }

    final username = _username.text.trim();
    final password = _password.text;
    _password.clear();
    await widget.account.signIn(username: username, password: password);
    if (mounted && widget.account.isSignedIn) _username.clear();
  }

  Future<void> _pastePairCode() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted || !_pairing || widget.account.busy) return;
      final code = data?.text?.trim();
      if (code != null && code.isNotEmpty) {
        _pairCode.text = code;
        return;
      }
    } on PlatformException {
      if (!mounted) return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Не вдалося вставити код з буфера обміну.')),
    );
  }

  Future<void> _scan() async {
    FocusScope.of(context).unfocus();
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (context) => const _LettIdQrScanner()),
    );
    if (!mounted || code == null) return;
    await widget.account.redeemPairCode(code);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.account,
    builder: (context, child) {
      final account = widget.account;
      final user = account.user;
      final error = account.error;
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('LettID', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              if (user != null)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.account_circle_outlined),
                  title: Text(
                    user.displayName.isEmpty ? user.username : user.displayName,
                  ),
                  subtitle: Text('@${user.username}'),
                )
              else if (account.hasSession)
                const Text(
                  'Потрібне підключення, щоб підтвердити сеанс LettID.',
                )
              else
                _buildForm(account),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      error,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ),
              if (account.hasSession)
                Wrap(
                  spacing: 8,
                  children: [
                    if (account.offline || user == null || error != null)
                      TextButton(
                        onPressed: account.busy ? null : account.revalidate,
                        child: const Text('Повторити перевірку'),
                      ),
                    TextButton(
                      onPressed: account.busy ? null : account.signOut,
                      child: const Text('Вийти'),
                    ),
                  ],
                ),
              if (account.busy)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: LinearProgressIndicator(),
                ),
            ],
          ),
        ),
      );
    },
  );

  Widget _buildForm(LettIdAccount account) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_pairing) ...[
          const Text(
            'Введіть код прив’язки або вставте посилання з QR-коду LettID.',
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _pairCode,
            enabled: !account.busy,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: 'Код або посилання',
              suffixIcon: IconButton(
                onPressed: account.busy ? null : _pastePairCode,
                tooltip: 'Вставити з буфера обміну',
                icon: const Icon(Icons.content_paste),
              ),
            ),
            textInputAction: TextInputAction.done,
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Введіть код або посилання'
                : null,
            onFieldSubmitted: (_) => _submit(),
          ),
        ] else ...[
          TextFormField(
            controller: _username,
            enabled: !account.busy,
            autocorrect: false,
            enableSuggestions: false,
            autofillHints: const [AutofillHints.username],
            decoration: const InputDecoration(labelText: 'Ім’я користувача'),
            textInputAction: TextInputAction.next,
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Введіть ім’я користувача'
                : null,
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _password,
            enabled: !account.busy,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            autofillHints: const [AutofillHints.password],
            decoration: const InputDecoration(labelText: 'Пароль'),
            textInputAction: TextInputAction.done,
            validator: (value) =>
                value == null || value.isEmpty ? 'Введіть пароль' : null,
            onFieldSubmitted: (_) => _submit(),
          ),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            FilledButton(
              onPressed: account.busy ? null : _submit,
              child: Text(_pairing ? 'Під’єднати' : 'Увійти'),
            ),
            if (_pairing && _hasCamera)
              OutlinedButton.icon(
                onPressed: account.busy ? null : _scan,
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('Сканувати QR-код'),
              ),
            TextButton(
              onPressed: account.busy ? null : _switchMode,
              child: Text(_pairing ? 'Вхід із паролем' : 'Вхід за кодом'),
            ),
          ],
        ),
      ],
    ),
  );

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _pairCode.dispose();
    super.dispose();
  }
}

class _LettIdQrScanner extends StatefulWidget {
  const _LettIdQrScanner();

  @override
  State<_LettIdQrScanner> createState() => _LettIdQrScannerState();
}

class _LettIdQrScannerState extends State<_LettIdQrScanner> {
  final _camera = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
  );
  bool _finished = false;

  void _onDetect(BarcodeCapture capture) {
    if (_finished || ModalRoute.of(context)?.isCurrent != true) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw != null && LettIdAccount.parsePairPayload(raw) != null) {
        _finished = true;
        Navigator.of(context).pop(raw);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('QR-код LettID')),
    body: MobileScanner(
      controller: _camera,
      onDetect: _onDetect,
      errorBuilder: (context, error) => const Center(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: Text(
            'Камера недоступна. Поверніться до входу та введіть код прив’язки.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    ),
  );

  @override
  void dispose() {
    unawaited(_camera.dispose());
    super.dispose();
  }
}
