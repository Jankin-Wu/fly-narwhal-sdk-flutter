import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flynarwhal_sdk/flynarwhal_sdk.dart';

/// Optional device-bound id, mirroring the Node demo's `FLY_INSTANCE_ID`.
/// Pass `--dart-define=FLY_INSTANCE_ID=...` when the auth code is bound.
const _instanceId = String.fromEnvironment('FLY_INSTANCE_ID');

void main() {
  runApp(const DemoApp());
}

typedef ClientFactory = Future<FlyNarwhalClient> Function(SdkConfig config);

class DemoApp extends StatelessWidget {
  const DemoApp({super.key, this.createClient = FlyNarwhalClient.create});

  final ClientFactory createClient;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FlyNarwhal SDK Demo',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: DemoPage(createClient: createClient),
    );
  }
}

class DemoPage extends StatefulWidget {
  const DemoPage({super.key, this.createClient = FlyNarwhalClient.create});

  final ClientFactory createClient;

  @override
  State<DemoPage> createState() => _DemoPageState();
}

class _DemoPageState extends State<DemoPage> {
  final _serverUrl = TextEditingController(text: 'http://127.0.0.1:5365');
  final _authCode = TextEditingController();
  final _guid = TextEditingController();
  final _episodeGuid = TextEditingController();
  final _mediaGuid = TextEditingController();
  final _mediaPath = TextEditingController();
  final _scanDir = TextEditingController(text: '/tmp/flynarwhal-sdk-demo');
  final _cron = TextEditingController(text: '0 0 3 * * ?');
  final _runId = TextEditingController();
  final _requestPath = TextEditingController();
  final _requestBody = TextEditingController();
  final _gpuAccel = TextEditingController(text: 'none');

  final List<String> _log = <String>[];
  FlyNarwhalClient? _client;
  int _clientGeneration = 0;
  bool _busy = false;
  bool _gpuEnabled = true;
  bool _gpuCpuFallback = true;

  @override
  void dispose() {
    _clientGeneration++;
    _client?.close();
    for (final controller in <TextEditingController>[
      _serverUrl,
      _authCode,
      _guid,
      _episodeGuid,
      _mediaGuid,
      _mediaPath,
      _scanDir,
      _cron,
      _runId,
      _requestPath,
      _requestBody,
      _gpuAccel,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<FlyNarwhalClient> _ensureClient() async {
    final existing = _client;
    if (existing != null) return existing;
    final generation = _clientGeneration;
    final client = await widget.createClient(
      SdkConfig(
        serverBaseUrl: _serverUrl.text.trim(),
        authCode: _authCode.text.trim(),
        instanceId: _instanceId.isEmpty ? null : _instanceId,
      ),
    );
    if (!mounted || generation != _clientGeneration) {
      client.close();
      throw StateError('Client creation was cancelled');
    }
    _client = client;
    _append(
      'client created: mode=${client.mode.name} instance=${client.instanceId}',
    );
    return client;
  }

  String _encodeResult(Object? result) {
    try {
      return const JsonEncoder.withIndent('  ').convert(result);
    } catch (_) {
      try {
        final dynamic value = result;
        return const JsonEncoder.withIndent('  ').convert(value.toJson());
      } catch (_) {
        return result.toString();
      }
    }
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
        '${_encodeResult(result)}',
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
    _clientGeneration++;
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
            onPressed: _resetClient,
            child: const Text('Reset client'),
          ),
        ],
      ),
      body: SingleChildScrollView(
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
                _button(
                  'Version',
                  () => _run('version', (c) => c.server.getVersion()),
                ),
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
                _field(_gpuAccel, 'GPU device id', width: 220),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Checkbox(
                      value: _gpuEnabled,
                      onChanged: _busy
                          ? null
                          : (value) =>
                                setState(() => _gpuEnabled = value ?? false),
                    ),
                    const Text('GPU decode enabled'),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Checkbox(
                      value: _gpuCpuFallback,
                      onChanged: _busy
                          ? null
                          : (value) => setState(
                              () => _gpuCpuFallback = value ?? false,
                            ),
                    ),
                    const Text('CPU fallback'),
                  ],
                ),
                _button(
                  'GPU config',
                  () => _run(
                    'gpu-config',
                    (c) => c.analysis.getGpuDecodeConfig(),
                  ),
                ),
                _button(
                  'GPU config save',
                  () => _run(
                    'gpu-config-save',
                    (c) => c.analysis.saveGpuDecodeConfig(
                      GpuDecodeConfigRequest(
                        hwAccel: _gpuAccel.text.trim(),
                        hwAccelEnabled: _gpuEnabled,
                        hwAccelCpuFallback: _gpuCpuFallback,
                      ),
                    ),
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
                _field(_mediaGuid, 'Thumbnail media guid', width: 320),
                _field(_mediaPath, 'Thumbnail media path', width: 420),
                _button(
                  'Thumbnail generate',
                  () => _run(
                    'thumbnail-generate',
                    (c) => c.analysis.generateThumbnails(
                      ThumbnailGenerateRequest(
                        guid: _mediaGuid.text.trim(),
                        filePath: _mediaPath.text.trim(),
                      ),
                    ),
                  ),
                ),
                _button(
                  'Thumbnail status',
                  () => _run(
                    'thumbnail-status',
                    (c) => c.analysis.thumbnailStatus(
                      guid: _mediaGuid.text.trim(),
                      filePath: _mediaPath.text.trim(),
                    ),
                  ),
                ),
                _button(
                  'Thumbnail sprite',
                  () => _run('thumbnail-sprite', (c) async {
                    final status = await c.analysis.thumbnailStatus(
                      guid: _mediaGuid.text.trim(),
                      filePath: _mediaPath.text.trim(),
                    );
                    final generation = status.generation;
                    if (!status.isCompleted || generation == null) {
                      return <String, Object?>{
                        'status': status.status,
                        'note': 'no completed generation to fetch',
                      };
                    }
                    final bytes = await c.analysis.thumbnailSprite(
                      guid: _mediaGuid.text.trim(),
                      index: 0,
                      generation: generation,
                    );
                    return <String, Object?>{
                      'status': status.status,
                      'generation': generation,
                      'sheetCount': status.sheetCount,
                      'spriteBytes': bytes.length,
                      'firstBytes': bytes.take(4).toList(),
                    };
                  }),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _field(_scanDir, 'Scan test dir', width: 280),
                _field(_cron, 'Scan cron', width: 220),
                _field(_runId, 'Scan run id', width: 140),
                _button(
                  'Scan config',
                  () => _run(
                    'scan-config',
                    (c) => c.analysis.getThumbnailScanConfig(),
                  ),
                ),
                _button(
                  'Cron preview',
                  () => _run(
                    'scan-cron-preview',
                    (c) => c.analysis.previewThumbnailCron(
                      ThumbnailCronPreviewRequest(
                        cron: _cron.text.trim(),
                        count: 3,
                      ),
                    ),
                  ),
                ),
                _button(
                  'Scan save',
                  () => _run(
                    'scan-save',
                    (c) => c.analysis.saveThumbnailScanConfig(
                      ThumbnailScanConfigRequest(
                        enabled: false,
                        cron: _cron.text.trim(),
                        dirs: <String>[_scanDir.text.trim()],
                      ),
                    ),
                  ),
                ),
                _button(
                  'Scan trigger',
                  () => _run(
                    'scan-trigger',
                    (c) => c.analysis.triggerThumbnailScan(),
                  ),
                ),
                _button(
                  'Scan run',
                  () => _run(
                    'scan-run',
                    (c) => c.analysis.thumbnailScanRun(
                      int.tryParse(_runId.text.trim()) ?? 0,
                    ),
                  ),
                ),
                _button(
                  'Scan failures',
                  () => _run(
                    'scan-failures',
                    (c) => c.analysis.thumbnailScanRunFailures(
                      int.tryParse(_runId.text.trim()) ?? 0,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _button(
                  'Danmu source config',
                  () => _run('danmu-config', (c) => c.danmu.getSourceConfig()),
                ),
                _button(
                  'Danmu relay save',
                  () => _run('danmu-relay-save', (c) async {
                    final config = await c.danmu.getSourceConfig();
                    await c.danmu.saveDandanRelay(config.dandan);
                    return await c.danmu.getSourceConfig();
                  }),
                ),
                _button(
                  'Danmu account save',
                  () => _run('danmu-account-save', (c) async {
                    final config = await c.danmu.getSourceConfig();
                    await c.danmu.saveDandanAccount(config.dandanAccount);
                    return await c.danmu.getSourceConfig();
                  }),
                ),
                _button(
                  'Danmu preferred (official)',
                  () => _run(
                    'danmu-preferred',
                    (c) => c.danmu
                        .setDandanPreferred(officialPreferred: true)
                        .then((_) => c.danmu.getSourceConfig()),
                  ),
                ),
                _button(
                  'Danmu account test',
                  () => _run(
                    'danmu-account-test',
                    (c) => c.danmu.testDandanAccount(const DanmuAccount()),
                  ),
                ),
                _button(
                  'Fallback round-trip',
                  () => _run('danmu-fallback-round-trip', (c) async {
                    const name = 'sdk-demo';
                    await c.danmu.saveFallbackServer(
                      const DanmuFallbackServer(
                        name: name,
                        url: 'https://fallback.sdk-demo.invalid',
                        enabled: false,
                      ),
                    );
                    final saved = (await c.danmu.getSourceConfig())
                        .fallbackServers
                        .where((server) => server.name == name)
                        .toList();
                    for (final server in saved) {
                      await c.danmu.deleteFallbackServer(server.id!);
                    }
                    return <String, Object?>{
                      'savedIds': saved.map((server) => server.id).toList(),
                      'remaining': (await c.danmu.getSourceConfig())
                          .fallbackServers
                          .length,
                    };
                  }),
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
            SizedBox(
              height: 240,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: SelectableText(
                    _log.isEmpty ? 'No requests yet.' : _log.join('\n\n'),
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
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
