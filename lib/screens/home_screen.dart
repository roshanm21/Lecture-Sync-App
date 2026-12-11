import 'package:flutter/material.dart';

import '../core/model_manager.dart';
import '../core/services.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'host_screen.dart';
import 'join_screen.dart';
import 'lectures_screen.dart';
import 'models_screen.dart';
import 'settings.dart';
import 'teachers_screen.dart';
import 'training_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<ModelSpec> _models = [];

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final m = await Services.I.models.installed();
    if (mounted) setState(() => _models = m);
  }

  Future<void> _go(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final hasModel = _models.isNotEmpty;
    return Scaffold(
      body: SafeArea(
        child: Scanlines(
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              const SizedBox(height: 18),
              RichText(
                text: TextSpan(
                  style: Retro.h1().copyWith(fontSize: 30),
                  children: [
                    const TextSpan(text: 'Lecture '),
                    TextSpan(text: 'Sync', style: Retro.h1(Retro.green)
                        .copyWith(fontSize: 30, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text('offline live notes for the whole class',
                  style: Retro.small()),
              const SizedBox(height: 22),
              RetroPanel(
                title: 'status',
                borderColor: hasModel ? Retro.greenDark : Retro.amber,
                child: Text(
                  hasModel
                      ? 'MODEL READY: ${_models.map((m) => m.name).join(', ')}'
                      : 'NO MODEL YET -> open MODELS and download one (one time, needs internet)',
                  style: Retro.body(hasModel ? Retro.glow : Retro.amber, 20),
                ),
              ),
              RetroButton(
                label: 'Host · desk phone',
                icon: Icons.mic,
                expand: true,
                onTap: hasModel ? () => _go(const HostScreen()) : null,
              ),
              const SizedBox(height: 10),
              RetroButton(
                label: 'Join class',
                icon: Icons.qr_code_scanner,
                expand: true,
                onTap: () => _go(const JoinScreen()),
              ),
              const SizedBox(height: 10),
              RetroButton(
                label: 'My lectures',
                icon: Icons.notes,
                expand: true,
                face: Retro.panelHi,
                side: Retro.greenDeep,
                textColor: Retro.glow,
                onTap: () => _go(const LecturesScreen()),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: RetroButton(
                      label: 'Teachers',
                      small: true,
                      expand: true,
                      face: Retro.panelHi,
                      side: Retro.greenDeep,
                      textColor: Retro.glow,
                      onTap: () => _go(const TeachersScreen()),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: RetroButton(
                      label: 'Models',
                      small: true,
                      expand: true,
                      face: Retro.panelHi,
                      side: Retro.greenDeep,
                      textColor: Retro.glow,
                      onTap: () => _go(const ModelsScreen()),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              RetroButton(
                label: 'Training data',
                small: true,
                expand: true,
                face: Retro.panelHi,
                side: Retro.greenDeep,
                textColor: Retro.glow,
                onTap: () => _go(const TrainingScreen()),
              ),
              const SizedBox(height: 10),
              RetroButton(
                label: 'Settings',
                small: true,
                expand: true,
                face: Retro.panelHi,
                side: Retro.greenDeep,
                textColor: Retro.glow,
                onTap: () => _go(const SettingsScreen()),
              ),
              const SizedBox(height: 30),
              Text(
                'HOST = the phone under the teacher\'s desk.\n'
                'Everyone else: JOIN CLASS and scan its QR code.',
                style: Retro.small(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
