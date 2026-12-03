import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../core/models.dart';
import '../core/services.dart';
import '../ui/theme.dart';
import '../ui/transcript_view.dart';
import '../ui/widgets.dart';

class LecturesScreen extends StatefulWidget {
  const LecturesScreen({super.key});

  @override
  State<LecturesScreen> createState() => _LecturesScreenState();
}

class _LecturesScreenState extends State<LecturesScreen> {
  final s = Services.I;
  List<Lecture> _all = [];
  String _q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final l = await s.db.lectures();
    if (mounted) setState(() => _all = l);
  }

  @override
  Widget build(BuildContext context) {
    final list = _q.isEmpty
        ? _all
        : _all
            .where((l) =>
                l.title.toLowerCase().contains(_q) ||
                l.teacherName.toLowerCase().contains(_q))
            .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('MY LECTURES')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              style: Retro.body(),
              decoration: const InputDecoration(
                hintText: 'search title / teacher',
                prefixIcon: Icon(Icons.search, color: Retro.dim),
              ),
              onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? Center(child: Text('NOTHING YET', style: Retro.h2(Retro.dim)))
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final l = list[i];
                      return GestureDetector(
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => LectureScreen(lecture: l)),
                          );
                          _load();
                        },
                        child: RetroPanel(
                          child: Row(
                            children: [
                              Icon(l.isHost ? Icons.mic : Icons.wifi,
                                  color: Retro.green),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(l.title, style: Retro.body()),
                                    Text(
                                      '${l.teacherName} · ${fmtClock(l.durationSec)}'
                                      '${l.audioPath != null ? ' · audio' : ''}',
                                      style: Retro.small(),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Read, replay, correct and export one saved lecture (works offline).
class LectureScreen extends StatefulWidget {
  const LectureScreen({super.key, required this.lecture});
  final Lecture lecture;

  @override
  State<LectureScreen> createState() => _LectureScreenState();
}

class _LectureScreenState extends State<LectureScreen> {
  final s = Services.I;
  List<Segment> _segs = [];

  Lecture get l => widget.lecture;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final x = await s.db.segments(l.uid);
    if (mounted) setState(() => _segs = x);
  }

  bool get _isLiveHere => s.host.isLiveLecture(l.uid);

  Future<void> _edit(Segment seg, String text) async {
    if (_isLiveHere || s.host.lecture?.uid == l.uid) {
      await s.host.editSegment(seg.idx, text);
    } else {
      await s.editSegment(l, seg, text);
    }
    await _load();
  }

  Future<void> _confirm(Segment seg) async {
    if (s.host.lecture?.uid == l.uid) {
      await s.host.confirmSegment(seg.idx);
    } else {
      await s.confirmSegment(l, seg);
    }
    await _load();
  }

  String _asText() {
    final b = StringBuffer('${l.title}\n${l.teacherName}\n\n');
    for (final seg in _segs) {
      final t = seg.text;
      if (t.isEmpty) continue;
      b.writeln('[${fmtClock(seg.lStart)}] ${t[0].toUpperCase()}${t.substring(1)}.');
    }
    return b.toString();
  }

  Future<void> _rename() async {
    final t = await askText(context, title: 'Rename', initial: l.title);
    if (t == null || t.isEmpty) return;
    l.title = t;
    await s.db.upsertLecture(l);
    setState(() {});
  }

  Future<void> _delete() async {
    if (!await askConfirm(context, 'Delete', 'Delete this lecture?')) return;
    await s.db.deleteLecture(l.uid);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    // Only the host phone can learn from edits (it has the teacher + audio).
    final canLearn = l.isHost;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.title.toUpperCase()),
        actions: [
          IconButton(
            tooltip: 'Share notes',
            icon: const Icon(Icons.share),
            onPressed: () => Share.share(_asText(), subject: l.title),
          ),
          PopupMenuButton<String>(
            color: Retro.panel,
            onSelected: (v) {
              if (v == 'rename') _rename();
              if (v == 'delete') _delete();
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                  value: 'rename', child: Text('Rename', style: Retro.body())),
              PopupMenuItem(
                  value: 'delete', child: Text('Delete', style: Retro.body())),
            ],
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
            child: Text(
              l.audioPath != null
                  ? 'Tap a word to hear it. Audio is deleted tomorrow.'
                  : canLearn
                      ? 'Audio deleted. Corrections still update the text.'
                      : 'Text copy from the host. Edits here stay on this phone.',
              style: Retro.small(),
            ),
          ),
          Expanded(
            child: TranscriptView(
              segments: _segs,
              onWordTap: (seg, w) async {
                final ok = await s.playFrom(l, seg, w);
                if (!ok && mounted) toast(context, 'Audio not available');
              },
              onEditSegment: (seg, t) => _edit(seg, t),
              onConfirm: canLearn ? _confirm : null,
            ),
          ),
        ],
      ),
    );
  }
}
