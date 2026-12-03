import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/models.dart';
import '../core/services.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// Corrected / confirmed sentences per teacher, exported as a zip
/// (WAV files + transcripts.tsv) for training on a laptop or Colab.
class TrainingScreen extends StatefulWidget {
  const TrainingScreen({super.key});

  @override
  State<TrainingScreen> createState() => _TrainingScreenState();
}

class _TeacherStats {
  _TeacherStats(this.t, this.total, this.fresh, this.seconds);
  final Teacher t;
  final int total;
  final int fresh;
  final double seconds;
}

class _TrainingScreenState extends State<TrainingScreen> {
  final s = Services.I;
  List<_TeacherStats> _stats = [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final out = <_TeacherStats>[];
    for (final t in await s.db.teachers()) {
      final all = await s.db.clips(t.id);
      var secs = 0.0;
      var fresh = 0;
      for (final c in all) {
        final f = File(c['path'] as String);
        if (await f.exists()) secs += ((await f.length()) - 44) / 32000.0;
        if (c['exported'] == 0) fresh++;
      }
      out.add(_TeacherStats(t, all.length, fresh, secs));
    }
    if (mounted) setState(() => _stats = out);
  }

  Future<void> _export(_TeacherStats st) async {
    setState(() => _busy = true);
    try {
      final clips = await s.db.clips(st.t.id, onlyNew: true);
      if (clips.isEmpty) {
        if (mounted) toast(context, 'No new clips');
        return;
      }
      final tmp = await getTemporaryDirectory();
      final safe = st.t.name.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
      final stamp = DateTime.now().toIso8601String().substring(0, 10);
      final zipPath = p.join(tmp.path, 'train_${safe}_$stamp.zip');
      final tsv = StringBuffer();
      final enc = ZipFileEncoder()..create(zipPath);
      final ids = <int>[];
      for (final c in clips) {
        final f = File(c['path'] as String);
        if (!await f.exists()) continue;
        final name = p.basename(f.path);
        await enc.addFile(f, 'wavs/$name');
        tsv.writeln('wavs/$name\t${c['text']}');
        ids.add(c['id'] as int);
      }
      final tsvFile = File(p.join(tmp.path, 'transcripts.tsv'));
      await tsvFile.writeAsString(tsv.toString());
      await enc.addFile(tsvFile, 'transcripts.tsv');
      final info = File(p.join(tmp.path, 'teacher.txt'));
      await info.writeAsString(
          'teacher=${st.t.name}\nclips=${ids.length}\nsample_rate=16000\n'
          'format=wav pcm16 mono\ntext=uppercase\n');
      await enc.addFile(info, 'teacher.txt');
      await enc.close();

      final res = await Share.shareXFiles(
        [XFile(zipPath)],
        subject: 'Training data · ${st.t.name}',
      );
      if (res.status != ShareResultStatus.dismissed) {
        await s.db.markExported(ids);
      }
    } catch (e) {
      if (mounted) toast(context, 'Export failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
      await _load();
    }
  }

  Future<void> _cleanExported() async {
    if (!await askConfirm(context, 'Free space',
        'Delete clips that were already exported?')) {
      return;
    }
    final rows = await s.db.exportedClips();
    for (final r in rows) {
      final f = File(r['path'] as String);
      if (await f.exists()) await f.delete();
    }
    await s.db.deleteClips(rows.map((r) => r['id'] as int).toList());
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final st = s.settings;
    return Scaffold(
      appBar: AppBar(title: const Text('TRAINING')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Text(
            'Clips = sentences someone corrected or ticked ✓ on the host '
            'phone. Export them, train the teacher\'s model on your laptop, '
            'then install the new pack in MODELS.',
            style: Retro.small(),
          ),
          const SizedBox(height: 12),
          if (_busy) const LinearProgressIndicator(minHeight: 8),
          for (final x in _stats)
            RetroPanel(
              title: x.t.name,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${x.total} clips · ${fmtClock(x.seconds)} audio\n'
                      '${x.fresh} not exported',
                      style: Retro.body(Retro.glow, 20),
                    ),
                  ),
                  RetroButton(
                    label: 'Export',
                    small: true,
                    icon: Icons.ios_share,
                    onTap: _busy || x.fresh == 0 ? null : () => _export(x),
                  ),
                ],
              ),
            ),
          RetroButton(
            label: 'Delete exported clips',
            small: true,
            face: Retro.panelHi,
            side: Retro.greenDeep,
            textColor: Retro.glow,
            onTap: _cleanExported,
          ),
          const SizedBox(height: 24),
          RetroPanel(
            title: 'settings',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _switch('2 s look-back (pause also removes the last 2 s)',
                    st.lookBack, (v) => st.lookBack = v),
                _stepper('CPU threads', st.threads, 1, 4,
                    (v) => st.threads = v),
                _stepper('Auto-fix after N same corrections',
                    st.ruleThreshold, 1, 5, (v) => st.ruleThreshold = v),
                _stepper('Group port', st.port, 8000, 9000,
                    (v) => st.port = v,
                    step: 1),
                Text('Changes apply next time desk mode opens.',
                    style: Retro.small()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _switch(String label, bool v, void Function(bool) set) {
    return Row(
      children: [
        Expanded(child: Text(label, style: Retro.body(Retro.glow, 20))),
        Switch(
          value: v,
          onChanged: (nv) async {
            set(nv);
            await s.saveSettings();
            setState(() {});
          },
        ),
      ],
    );
  }

  Widget _stepper(String label, int v, int min, int max, void Function(int) set,
      {int step = 1}) {
    Future<void> change(int nv) async {
      if (nv < min || nv > max) return;
      set(nv);
      await s.saveSettings();
      setState(() {});
    }

    return Row(
      children: [
        Expanded(child: Text(label, style: Retro.body(Retro.glow, 20))),
        IconButton(
          icon: const Icon(Icons.remove, color: Retro.green),
          onPressed: () => change(v - step),
        ),
        Text('$v', style: Retro.body()),
        IconButton(
          icon: const Icon(Icons.add, color: Retro.green),
          onPressed: () => change(v + step),
        ),
      ],
    );
  }
}
