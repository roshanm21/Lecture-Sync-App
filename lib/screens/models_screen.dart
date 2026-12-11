import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/model_manager.dart';
import '../core/services.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

class ModelsScreen extends StatefulWidget {
  const ModelsScreen({super.key});

  @override
  State<ModelsScreen> createState() => _ModelsScreenState();
}

class _ModelsScreenState extends State<ModelsScreen> {
  static const _deviceChannel =
      MethodChannel('lecture_sync/device_capabilities');
  final s = Services.I;
  List<ModelSpec> _installed = [];
  String? _busyId;
  String _progress = '';
  double? _frac;
  String? _recommendedId;
  int? _physicalRamMb;
  String? _deviceInfoError;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      final info =
          await _deviceChannel.invokeMapMethod<String, Object?>('memoryInfo');
      final physicalRamMb = info?['totalRamMb'];
      final isLowRamDevice = info?['isLowRamDevice'];
      if (physicalRamMb is! int || isLowRamDevice is! bool) {
        throw StateError('Android did not return valid memory information');
      }
      if (!mounted) return;
      setState(() {
        _physicalRamMb = physicalRamMb;
        _recommendedId = recommendModelForDevice(
          physicalRamMb: physicalRamMb,
          isLowRamDevice: isLowRamDevice,
        ).id;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _deviceInfoError = '$e');
    }
    await _load();
  }

  Future<void> _load() async {
    final m = await s.models.installed();
    if (!mounted) return;
    setState(() => _installed = m);
    if (s.settings.defaultModelId == null && m.isNotEmpty) {
      s.settings.defaultModelId = m.any((model) => model.id == _recommendedId)
          ? _recommendedId
          : m.first.id;
      await s.saveSettings();
    }
  }

  void _onProgress(String file, int got, int total) {
    if (!mounted) return;
    setState(() {
      final mb = (got / 1048576).toStringAsFixed(1);
      final tmb = total > 0 ? (total / 1048576).toStringAsFixed(1) : '?';
      _progress = '$file\n$mb / $tmb MB';
      _frac = total > 0 ? got / total : null;
    });
  }

  Future<void> _download(ModelSpec spec) async {
    setState(() {
      _busyId = spec.id;
      _progress = 'starting...';
      _frac = null;
    });
    try {
      await s.models.download(spec, onProgress: _onProgress);
      if (mounted) toast(context, '${spec.name} installed');
    } catch (e) {
      if (mounted) toast(context, 'Download failed: $e');
    }
    if (mounted) setState(() => _busyId = null);
    await _load();
  }

  Future<void> _installPack() async {
    final url = await askText(context,
        title: 'Teacher pack URL', hint: 'https://.../folder-with-pack.json/');
    if (url == null || url.isEmpty) return;
    setState(() {
      _busyId = 'pack';
      _progress = 'reading pack.json...';
    });
    try {
      final spec = await s.models.downloadPack(url, onProgress: _onProgress);
      if (mounted) {
        toast(context, '${spec.name} installed. Assign it in TEACHERS.');
      }
    } catch (e) {
      if (mounted) toast(context, 'Pack failed: $e');
    }
    if (mounted) setState(() => _busyId = null);
    await _load();
  }

  Future<void> _remove(ModelSpec m) async {
    if (!await askConfirm(context, 'Delete model', 'Remove ${m.name}?')) return;
    await s.models.remove(m.id);
    if (s.settings.defaultModelId == m.id) {
      s.settings.defaultModelId = null;
      await s.saveSettings();
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final installedIds = _installed.map((m) => m.id).toSet();
    return Scaffold(
      appBar: AppBar(title: const Text('MODELS')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Download once with internet. After that everything runs offline.',
            style: Retro.small(),
          ),
          if (_physicalRamMb != null)
            Text(
              'Detected RAM: ${(_physicalRamMb! / 1024).toStringAsFixed(1)} GB. '
              'Recommended: ${builtInModels.firstWhere((m) => m.id == _recommendedId).name}.',
              style: Retro.small(Retro.greenDark),
            ),
          if (_deviceInfoError != null)
            Text(
              'Could not detect this phone’s RAM: $_deviceInfoError. '
              'Choose a model manually.',
              style: Retro.small(Retro.amber),
            ),
          const SizedBox(height: 14),
          if (_busyId != null)
            RetroPanel(
              title: 'downloading',
              borderColor: Retro.amber,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(_progress, style: Retro.body(Retro.amber, 20)),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: _frac,
                    minHeight: 10,
                    backgroundColor: Retro.greenDeep,
                  ),
                ],
              ),
            ),
          for (final m in builtInModels)
            RetroPanel(
              title: '${m.name} · ~${m.sizeMb} MB'
                  '${m.id == _recommendedId ? ' · recommended' : ''}',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(m.note, style: Retro.body()),
                  const SizedBox(height: 6),
                  Text('Download link:', style: Retro.small()),
                  SelectableText(m.baseUrls.first,
                      style: Retro.body(Retro.dim, 16)),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      RetroButton(
                        label: installedIds.contains(m.id)
                            ? 'Installed'
                            : 'Download',
                        small: true,
                        icon: installedIds.contains(m.id)
                            ? Icons.check
                            : Icons.download,
                        onTap: _busyId != null || installedIds.contains(m.id)
                            ? null
                            : () => _download(m),
                      ),
                      const SizedBox(width: 10),
                      RetroButton(
                        label: 'Copy link',
                        small: true,
                        face: Retro.panelHi,
                        side: Retro.greenDeep,
                        textColor: Retro.glow,
                        onTap: () {
                          Clipboard.setData(
                              ClipboardData(text: m.baseUrls.first));
                          toast(context, 'Link copied');
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          RetroPanel(
            title: 'installed',
            child: _installed.isEmpty
                ? Text('none yet', style: Retro.body(Retro.dim))
                : Column(
                    children: [
                      for (final m in _installed)
                        Row(
                          children: [
                            IconButton(
                              icon: Icon(
                                s.settings.defaultModelId == m.id
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_unchecked,
                                color: Retro.glow,
                              ),
                              onPressed: () async {
                                s.settings.defaultModelId = m.id;
                                await s.saveSettings();
                                setState(() {});
                              },
                            ),
                            Expanded(
                              child: Text(
                                '${m.name}${s.settings.defaultModelId == m.id ? '  (default)' : ''}',
                                style: Retro.body(),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete, color: Retro.dim),
                              onPressed: () => _remove(m),
                            ),
                          ],
                        ),
                    ],
                  ),
          ),
          RetroPanel(
            title: 'teacher packs',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'After training a teacher\'s model on your laptop, upload the '
                  'folder (with pack.json) anywhere public, e.g. a Hugging Face '
                  'repo, and paste its URL here.',
                  style: Retro.body(Retro.glow, 20),
                ),
                const SizedBox(height: 10),
                RetroButton(
                  label: 'Install from URL',
                  small: true,
                  icon: Icons.link,
                  onTap: _busyId != null ? null : _installPack,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
