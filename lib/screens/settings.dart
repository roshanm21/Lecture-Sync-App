import 'package:flutter/material.dart';

import '../core/model_manager.dart';
import '../core/services.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final s = Services.I;
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _endpoint =
      TextEditingController(text: s.settings.onlineModelEndpoint);
  List<ModelSpec> _installed = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadModels();
  }

  @override
  void dispose() {
    _endpoint.dispose();
    super.dispose();
  }

  Future<void> _loadModels() async {
    final models = await s.models.installed();
    if (mounted) setState(() => _installed = models);
  }

  Future<void> _saveEndpoint() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    s.settings.onlineModelEndpoint = _endpoint.text.trim();
    try {
      await s.saveSettings();
      if (mounted) toast(context, 'Settings saved');
    } catch (e) {
      if (mounted) toast(context, 'Could not save settings: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _validateEndpoint(String? value) {
    final endpoint = value?.trim() ?? '';
    if (endpoint.isEmpty) return null;
    final uri = Uri.tryParse(endpoint);
    if (uri == null ||
        !uri.hasAuthority ||
        !const {'http', 'https'}.contains(uri.scheme)) {
      return 'Enter a valid http:// or https:// URL';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final configuredModel = s.settings.offlineModelId;
    final selectedModel = _installed.any((model) => model.id == configuredModel)
        ? configuredModel
        : '';

    return Scaffold(
      appBar: AppBar(title: const Text('SETTINGS')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          RetroPanel(
            title: 'online transcription',
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _endpoint,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'API endpoint URL',
                      hintText: 'https://example.com/transcribe',
                    ),
                    validator: _validateEndpoint,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Optional. Sends each completed speech segment as a '
                    'multipart WAV file in the "audio" field. The endpoint '
                    'must return JSON with a string "text" field. A local '
                    'model is still used to detect speech boundaries.',
                    style: Retro.small(),
                  ),
                  const SizedBox(height: 10),
                  RetroButton(
                    label: _saving ? 'Saving...' : 'Save endpoint',
                    small: true,
                    icon: Icons.save,
                    onTap: _saving ? null : _saveEndpoint,
                  ),
                ],
              ),
            ),
          ),
          RetroPanel(
            title: 'offline model',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  value: selectedModel,
                  decoration: const InputDecoration(
                    labelText: 'Model ID',
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('Use teacher model / default'),
                    ),
                    for (final model in _installed)
                      DropdownMenuItem(
                        value: model.id,
                        child: Text('${model.name} (${model.id})'),
                      ),
                  ],
                  onChanged: (id) async {
                    if (id == null) return;
                    s.settings.offlineModelId = id;
                    try {
                      await s.saveSettings();
                      if (!mounted) return;
                      setState(() {});
                    } catch (e) {
                      if (!context.mounted) return;
                      toast(context, 'Could not save settings: $e');
                    }
                  },
                ),
                const SizedBox(height: 8),
                Text(
                  _installed.isEmpty
                      ? 'Install an offline model from MODELS first.'
                      : 'Only installed offline models are listed. Teacher '
                          'model assignments take priority over this selection.',
                  style: Retro.small(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
