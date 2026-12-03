import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../core/services.dart';
import '../net/client_session.dart';
import '../net/group_net.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'client_live_screen.dart';

class JoinScreen extends StatefulWidget {
  const JoinScreen({super.key});

  @override
  State<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends State<JoinScreen> {
  final s = Services.I;
  late final _name = TextEditingController(text: s.settings.userName);
  final _ip = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _ip.dispose();
    super.dispose();
  }

  Future<void> _join(String code) async {
    final parsed = parseJoinCode(code.contains('.') && !code.contains('://')
        ? (code.contains(':') ? 'lsync://$code' : 'lsync://$code:${s.settings.port}')
        : code);
    if (parsed == null) {
      toast(context, 'Not a valid class code / IP');
      return;
    }
    final name = _name.text.trim().isEmpty ? 'student' : _name.text.trim();
    if (name != s.settings.userName) {
      s.settings.userName = name;
      await s.saveSettings();
    }
    final session = ClientSession(s, parsed.hosts, parsed.port, name)..start();
    if (!mounted) return;
    await Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => ClientLiveScreen(session: session)),
    );
  }

  Future<void> _scan() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const _ScanScreen()),
    );
    if (code != null) await _join(code);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('JOIN CLASS')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('1. Connect your Wi-Fi to the host phone\'s hotspot',
              style: Retro.body()),
          const SizedBox(height: 18),
          Text('2. Your name', style: Retro.body()),
          const SizedBox(height: 6),
          TextField(controller: _name, style: Retro.body()),
          const SizedBox(height: 22),
          RetroButton(
            label: 'Scan QR code',
            icon: Icons.qr_code_scanner,
            expand: true,
            onTap: _scan,
          ),
          const SizedBox(height: 22),
          Text('or type the IP shown on the host', style: Retro.small()),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _ip,
                  style: Retro.body(),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(hintText: '192.168.43.1'),
                ),
              ),
              const SizedBox(width: 10),
              RetroButton(
                label: 'Go',
                small: true,
                onTap: () => _join(_ip.text.trim()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ScanScreen extends StatefulWidget {
  const _ScanScreen();

  @override
  State<_ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<_ScanScreen> {
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('SCAN')),
      body: Stack(
        children: [
          MobileScanner(
            onDetect: (capture) {
              if (_done) return;
              for (final b in capture.barcodes) {
                final v = b.rawValue;
                if (v != null && v.startsWith('lsync://')) {
                  _done = true;
                  Navigator.pop(context, v);
                  return;
                }
              }
            },
          ),
          Center(
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                border: Border.all(color: Retro.glow, width: 3),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
