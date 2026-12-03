import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/models.dart';
import '../core/services.dart';
import '../net/group_net.dart';
import '../net/host_session.dart';
import '../ui/theme.dart';
import '../ui/transcript_view.dart';
import '../ui/widgets.dart';

/// The phone kept under the teacher's desk.
class HostScreen extends StatefulWidget {
  const HostScreen({super.key});

  @override
  State<HostScreen> createState() => _HostScreenState();
}

class _HostScreenState extends State<HostScreen> {
  final s = Services.I;
  HostSession get h => s.host;
  List<Teacher> _teachers = [];
  Teacher? _picked;
  final _title = TextEditingController();
  bool _showQr = true;
  bool _blackout = false;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    h.addListener(_changed);
    _loadTeachers();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (h.state == HostState.live && mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    h.removeListener(_changed);
    _title.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    if (h.error != null) {
      toast(context, h.error!);
      h.error = null;
    }
    setState(() {});
  }

  Future<void> _loadTeachers() async {
    final t = await s.db.teachers();
    if (!mounted) return;
    setState(() {
      _teachers = t;
      _picked ??= t.isNotEmpty ? t.first : null;
    });
  }

  Future<bool> _confirmLeave() async {
    if (h.state == HostState.idle) return true;
    final ok = await askConfirm(context, 'Close desk mode',
        'Stop recording and disconnect all phones?');
    if (ok) await h.close();
    return ok;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: h.state == HostState.idle,
      onPopInvoked: (didPop) async {
        if (didPop) return;
        if (await _confirmLeave() && mounted) {
          setState(() {}); // rebuild with canPop = true, then leave
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) Navigator.of(context).pop();
          });
        }
      },
      child: Stack(
        children: [
          Scaffold(
            appBar: AppBar(
              title: const Text('HOST · DESK'),
              actions: [
                if (h.state == HostState.standby || h.state == HostState.live)
                  IconButton(
                    tooltip: 'Black screen',
                    icon: const Icon(Icons.dark_mode),
                    onPressed: () => setState(() => _blackout = true),
                  ),
              ],
            ),
            body: switch (h.state) {
              HostState.idle => _setup(),
              HostState.starting => Center(
                  child: Text('LOADING MODEL...', style: Retro.h2()),
                ),
              _ => _desk(),
            },
          ),
          if (_blackout) _blackScreen(),
        ],
      ),
    );
  }

  // ------------------------------------------------------------- setup
  Widget _setup() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('1. Pick the teacher of this class', style: Retro.body()),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in _teachers)
              RetroButton(
                label: t.name,
                small: true,
                face: _picked?.id == t.id ? Retro.green : Retro.panelHi,
                side: _picked?.id == t.id ? Retro.greenDark : Retro.greenDeep,
                textColor: _picked?.id == t.id ? Retro.bg : Retro.glow,
                onTap: () => setState(() => _picked = t),
              ),
          ],
        ),
        const SizedBox(height: 18),
        Text('2. Turn ON this phone\'s mobile hotspot', style: Retro.body()),
        Text('(students connect to it; no internet needed)',
            style: Retro.small()),
        const SizedBox(height: 18),
        Text('3. Lecture title (optional)', style: Retro.body()),
        const SizedBox(height: 6),
        TextField(
          controller: _title,
          style: Retro.body(),
          decoration: const InputDecoration(hintText: 'auto: teacher + date'),
        ),
        const SizedBox(height: 24),
        RetroButton(
          label: 'Open desk mode',
          icon: Icons.power_settings_new,
          expand: true,
          onTap: _picked == null ? null : () => h.openStandby(_picked!),
        ),
        const SizedBox(height: 16),
        Text(
          'Tip: keep the phone on an open shelf under the desk, mic facing '
          'the teacher, on a cloth so desk knocks are not recorded. '
          'Keep it on a charger.',
          style: Retro.small(),
        ),
      ],
    );
  }

  // -------------------------------------------------------------- desk
  Widget _desk() {
    final live = h.state == HostState.live;
    final statusColor = !live
        ? Retro.dim
        : h.paused
            ? Retro.amber
            : Retro.glow;
    final status = !live
        ? 'STANDBY'
        : h.paused
            ? 'PAUSED'
            : 'LIVE';
    final code = makeJoinCode(h.ips, s.settings.port);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: Retro.panel,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Container(width: 12, height: 12, color: statusColor),
              const SizedBox(width: 10),
              Text(status, style: Retro.h2(statusColor)),
              const SizedBox(width: 12),
              if (live) Text(fmtClock(h.elapsed), style: Retro.body()),
              const Spacer(),
              Text('${h.clients} phones', style: Retro.small(Retro.glow)),
              IconButton(
                icon: Icon(_showQr ? Icons.qr_code_2 : Icons.qr_code,
                    color: Retro.glow),
                onPressed: () => setState(() => _showQr = !_showQr),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
          child: Text(
              'Teacher: ${h.teacher?.name ?? '-'}   Controller: ${h.controllerName}',
              style: Retro.small()),
        ),
        if (_showQr)
          Padding(
            padding: const EdgeInsets.all(12),
            child: RetroPanel(
              title: 'join this class',
              child: h.ips.isEmpty
                  ? Column(
                      children: [
                        Text('No network found. Turn on the hotspot, then:',
                            style: Retro.body(Retro.amber, 20)),
                        const SizedBox(height: 8),
                        RetroButton(
                            label: 'Refresh',
                            small: true,
                            onTap: h.refreshIps),
                      ],
                    )
                  : Row(
                      children: [
                        Container(
                          color: Colors.white,
                          padding: const EdgeInsets.all(6),
                          child: QrImageView(
                            data: code,
                            size: 140,
                            backgroundColor: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Scan in JOIN CLASS', style: Retro.small()),
                              const SizedBox(height: 4),
                              Text('or type:', style: Retro.small()),
                              SelectableText(h.ips.first,
                                  style: Retro.body(Retro.glow, 26)),
                              const SizedBox(height: 6),
                              GestureDetector(
                                onTap: h.refreshIps,
                                child: Text('↻ refresh',
                                    style: Retro.small(Retro.green)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        Expanded(
          child: Scanlines(
            child: TranscriptView(
              segments: h.segments,
              partial: h.partial.map((w) => w.text).join(' '),
              live: live && !h.paused,
              onWordTap: (seg, w) async {
                final l = h.lecture;
                if (l == null) return;
                final ok = await s.playFrom(l, seg, w);
                if (!ok && mounted) toast(context, 'Audio not available');
              },
              onEditSegment: (seg, text) => h.editSegment(seg.idx, text),
              onConfirm: (seg) => h.confirmSegment(seg.idx),
            ),
          ),
        ),
        Container(
          color: Retro.panel,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              RetroButton(
                label: live ? 'Stop' : 'Start',
                icon: live ? Icons.stop : Icons.fiber_manual_record,
                face: live ? Retro.red : Retro.green,
                side: live ? const Color(0xFF6A1A1A) : Retro.greenDark,
                onTap: () async {
                  if (live) {
                    if (await askConfirm(
                        context, 'Stop lecture', 'End this lecture?')) {
                      await h.stopLecture();
                    }
                  } else {
                    _showQr = false;
                    await h.startLecture(title: _title.text.trim());
                  }
                },
              ),
              Transform.scale(
                scale: 0.8,
                child: HoldPauseButton(
                  enabled: live,
                  paused: h.paused,
                  onPause: h.pause,
                  onResume: h.resume,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _blackScreen() {
    final live = h.state == HostState.live;
    return GestureDetector(
      onDoubleTap: () => setState(() => _blackout = false),
      child: Container(
        color: Colors.black,
        alignment: Alignment.bottomCenter,
        padding: const EdgeInsets.all(30),
        child: Material(
          color: Colors.transparent,
          child: Text(
            '${live ? (h.paused ? 'PAUSED' : 'LIVE') : 'STANDBY'}'
            '${live ? ' ${fmtClock(h.elapsed)}' : ''} · ${h.clients} phones\n'
            'double-tap to wake',
            textAlign: TextAlign.center,
            style: Retro.small(const Color(0xFF1C3A26)),
          ),
        ),
      ),
    );
  }
}
