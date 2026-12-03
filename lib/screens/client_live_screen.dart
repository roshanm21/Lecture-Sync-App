import 'package:flutter/material.dart';

import '../net/client_session.dart';
import '../ui/theme.dart';
import '../ui/transcript_view.dart';
import '../ui/widgets.dart';

/// A student's view: live text from the desk phone. One student can be the
/// controller (start/stop + hold-to-pause).
class ClientLiveScreen extends StatefulWidget {
  const ClientLiveScreen({super.key, required this.session});
  final ClientSession session;

  @override
  State<ClientLiveScreen> createState() => _ClientLiveScreenState();
}

class _ClientLiveScreenState extends State<ClientLiveScreen> {
  ClientSession get c => widget.session;

  @override
  void initState() {
    super.initState();
    c.addListener(_changed);
  }

  @override
  void dispose() {
    c.removeListener(_changed);
    c.close();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final status = !c.connected
        ? 'CONNECTING...'
        : c.live
            ? (c.paused ? 'PAUSED' : 'LIVE')
            : 'WAITING FOR LECTURE';
    final color = !c.connected
        ? Retro.red
        : c.live
            ? (c.paused ? Retro.amber : Retro.glow)
            : Retro.dim;

    return Scaffold(
      appBar: AppBar(
        title: Text(c.lecture?.title.toUpperCase() ?? 'CLASS'),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: Retro.panel,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Container(width: 12, height: 12, color: color),
                const SizedBox(width: 10),
                Text(status, style: Retro.h2(color)),
                const Spacer(),
                Text(c.teacherName ?? '', style: Retro.small(Retro.glow)),
              ],
            ),
          ),
          Expanded(
            child: Scanlines(
              child: TranscriptView(
                segments: c.segments,
                partial: c.partial,
                live: c.live && !c.paused,
                onEditSegment: c.connected ? (seg, t) => c.edit(seg, t) : null,
                onConfirm: c.connected ? c.confirm : null,
              ),
            ),
          ),
          _controls(),
        ],
      ),
    );
  }

  Widget _controls() {
    if (!c.connected) {
      return Container(
        color: Retro.panel,
        padding: const EdgeInsets.all(14),
        child: Text(
          'Not connected. Is your Wi-Fi on the host\'s hotspot? Retrying...',
          style: Retro.small(Retro.amber),
        ),
      );
    }
    if (!c.isController) {
      return Container(
        color: Retro.panel,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: Text('Long-press a word to fix it. ✓ = sentence is right.',
                  style: Retro.small()),
            ),
            RetroButton(
              label: 'Be controller',
              small: true,
              face: Retro.panelHi,
              side: Retro.greenDeep,
              textColor: Retro.glow,
              onTap: c.claimController,
            ),
          ],
        ),
      );
    }
    return Container(
      color: Retro.panel,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RetroButton(
                label: c.live ? 'Stop' : 'Start',
                small: true,
                icon: c.live ? Icons.stop : Icons.fiber_manual_record,
                face: c.live ? Retro.red : Retro.green,
                side: c.live ? const Color(0xFF6A1A1A) : Retro.greenDark,
                onTap: () async {
                  if (c.live) {
                    if (await askConfirm(
                        context, 'Stop lecture', 'End this lecture?')) {
                      c.stopLecture();
                    }
                  } else {
                    c.startLecture();
                  }
                },
              ),
              const SizedBox(height: 6),
              GestureDetector(
                onTap: c.releaseController,
                child: Text('give up control', style: Retro.small()),
              ),
            ],
          ),
          Transform.scale(
            scale: 0.8,
            child: HoldPauseButton(
              enabled: c.live,
              paused: c.paused,
              onPause: c.pause,
              onResume: c.resume,
            ),
          ),
        ],
      ),
    );
  }
}
