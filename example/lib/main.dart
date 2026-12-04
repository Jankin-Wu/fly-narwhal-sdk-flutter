import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flynarwhal_sdk/flynarwhal_sdk.dart';

void main() {
  runApp(const DemoApp());
}

class DemoApp extends StatelessWidget {
  const DemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FlyNarwhal SDK Demo',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: const DemoPage(),
    );
  }
}

class DemoPage extends StatefulWidget {
  const DemoPage({super.key});

  @override
  State<DemoPage> createState() => _DemoPageState();
}

class _DemoPageState extends State<DemoPage> {
  final _serverUrl =
      TextEditingController(text: 'http://127.0.0.1:5365');
  final _authCode = TextEditingController();
  final _guid = TextEditingController();
  final _episodeGuid = TextEditingController();
  final _requestPath = TextEditingController();
  final _requestBody = TextEditingController();

  final List<String> _log = <String>[];
  FlyNarwhalClient? _client;
  bool _busy = false;

  @override
  void dispose() {
    _client?.close();
    for (final controller in <TextEditingController>[
      _serverUrl,
      _authCode,
      _guid,
      _episodeGuid,
      _requestPath,
      _requestBody,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<FlyNarwhalClient> _ensureClient() async {
    final existing = _client;
    if (existing != null) return existing;
    final client = await FlyNarwhalClient.create(
      SdkConfig(
        serverBaseUrl: _serverUrl.text.trim(),
        authCode: _authCode.text.trim(),
      ),
    );
    _client = client;
    _append(
      'client created: mode=${client.mode.name} instance=${client.instanceId}',
    );
    return client;
  }

  Future<void> _run(
    String label,
    Future<Object?> Function(FlyNarwhalClient client) action,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    final stopwatch = Stopwatch()..start();
    try {
      final client = await _ensureClient();
      final result = await action(client);
      _append(
        '$label OK (${stopwatch.elapsedMilliseconds}ms)\n'
        '${const JsonEncoder.withIndent('  ').convert(result)}',
      );
    } catch (error) {
      _append('$label FAILED (${stopwatch.elapsedMilliseconds}ms)\n$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _append(String message) {
    if (!mounted) return;
    setState(() {
      _log.insert(0, '${DateTime.now().toIso8601String()}  $message');
      if (_log.length > 60) _log.removeLast();
    });
  }

  void _resetClient() {
    _client?.close();
    _client = null;
    _append('client reset');
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    double width = 260,
  }) {
    return SizedBox(
      width: width,
      child: TextField(
        controller: controller,
        decoration: InputDecoration(labelText: label, isDense: true),
      ),
    );
  }

  Widget _button(String label, Future<void> Function() onPressed) {
    return FilledButton.tonal(
      onPressed: _busy ? null : onPressed,
      child: Text(label),
    );
  }

  Object? _parseRequestBody() {
    final raw = _requestBody.text.trim();
    if (raw.isEmpty) return null;
    return jsonDecode(raw);
  }

  @override
  Widget build(BuildContext context) {
    final mode = compiledDefaultMode();
    return Scaffold(
      appBar: AppBar(
        title: Text('FlyNarwhal SDK Demo · compile mode: ${mode.name}'),
        actions: [
          TextButton(
              onPressed: _resetClient, child: const Text('Reset client')),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _field(_serverUrl, 'FlyNarwhal server URL', width: 320),
                _field(_authCode, 'FNK2 auth code', width: 360),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _button('Version',
                    () => _run('version', (c) => c.server.getVersion())),
                _button(
                  'Activate',
                  () => _run(
                    'activate',
                    (c) => c.server.activate(instanceLabel: 'flutter-demo'),
                  ),
                ),
                _button('Me', () => _run('me', (c) => c.server.me())),
                _button(
                  'Hardware acceleration',
                  () => _run(
                    'hardware-acceleration',
                    (c) => c.analysis.hardwareAcceleration(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _field(_guid, 'Item / season guid', width: 320),
                _button(
                  'Analysis status',
                  () => _run(
                    'analysis-status',
                    (c) => c.analysis.status(
                      type: 'SEASON',
                      guid: _guid.text.trim(),
                    ),
                  ),
                ),
                _field(_episodeGuid, 'Episode guid', width: 320),
                _button(
                  'Segments',
                  () => _run(
                    'segments',
                    (c) => c.analysis.segments(_episodeGuid.text.trim()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _field(_requestPath, 'Untyped /api path', width: 320),
                _field(_requestBody, 'JSON body (optional)', width: 320),
                _button(
                  'Request',
                  () => _run(
                    'request',
                    (c) => c.server.request(
                      _requestPath.text.trim(),
                      method: _requestBody.text.trim().isEmpty ? 'GET' : 'POST',
                      body: _parseRequestBody(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_busy) const LinearProgressIndicator(),
            const SizedBox(height: 8),
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: SelectableText(
                    _log.isEmpty ? 'No requests yet.' : _log.join('\n\n'),
                    style:
                        const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
