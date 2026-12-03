import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:io';

import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../net/host_session.dart';
import 'audio_store.dart';
import 'db.dart';
import 'learning.dart';
import 'model_manager.dart';
import 'models.dart';

class Settings {
  String? defaultModelId;
  int threads = 2;
  bool lookBack = true; // 2 s delay buffer, dropped when pause is pressed
  double hotwordScore = 2.0;
  int ruleThreshold = 2; // same correction this many times -> auto-fix
  int port = 8765;
  String userName = '';

  Map<String, dynamic> toJson() => {
        'defaultModelId': defaultModelId,
        'threads': threads,
        'lookBack': lookBack,
        'hotwordScore': hotwordScore,
        'ruleThreshold': ruleThreshold,
        'port': port,
        'userName': userName,
      };

  void load(Map<String, dynamic> j) {
    defaultModelId = j['defaultModelId'] as String?;
    threads = (j['threads'] as num?)?.toInt() ?? threads;
    lookBack = (j['lookBack'] as bool?) ?? lookBack;
    hotwordScore = (j['hotwordScore'] as num?)?.toDouble() ?? hotwordScore;
    ruleThreshold = (j['ruleThreshold'] as num?)?.toInt() ?? ruleThreshold;
    port = (j['port'] as num?)?.toInt() ?? port;
    userName = (j['userName'] as String?) ?? userName;
  }
}

/// App-wide services. Everything is local; nothing needs internet except the
/// one-time model download.
class Services {
  Services._(this.db, this.models, this.support, this.docs);

  static late Services I;

  final AppDb db;
  final ModelManager models;
  final Directory support;
  final Directory docs;
  final Settings settings = Settings();
  final AudioPlayer player = AudioPlayer();
  late final HostSession host = HostSession(this);

  static Future<void> init() async {
    final db = await AppDb.open();
    final models = await ModelManager.create();
    final support = await getApplicationSupportDirectory();
    final docs = await getApplicationDocumentsDirectory();
    I = Services._(db, models, support, docs);
    await I._loadSettings();
    await I.cleanupOldAudio();
  }

  File get _settingsFile => File(p.join(support.path, 'settings.json'));

  Future<void> _loadSettings() async {
    try {
      if (await _settingsFile.exists()) {
        settings.load(jsonDecode(await _settingsFile.readAsString())
            as Map<String, dynamic>);
      }
    } catch (_) {}
  }

  Future<void> saveSettings() =>
      _settingsFile.writeAsString(jsonEncode(settings.toJson()));

  String audioPathFor(String uid) => p.join(docs.path, 'audio', '$uid.ulaw');
  Directory get trainingDir => Directory(p.join(docs.path, 'training'));

  /// Lecture audio is deleted the day after it was recorded.
  /// Training clips (confirmed / corrected sentences) are kept separately.
  Future<void> cleanupOldAudio() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (final l in await db.lectures()) {
      if (l.audioPath == null) continue;
      if (l.startedAt.isBefore(today) && !(host.isLiveLecture(l.uid))) {
        final f = File(l.audioPath!);
        if (await f.exists()) await f.delete();
        l.audioPath = null;
        await db.upsertLecture(l);
      }
    }
  }

  /// Rewrites one segment, learns from the differences and stores a
  /// training clip. Used by the host live screen, remote edits and the
  /// lecture review screen.
  Future<List<Correction>> editSegment(
      Lecture lec, Segment seg, String newText) async {
    final cs = realignSegment(seg, newText);
    await db.upsertSegment(seg);
    final tid = lec.teacherId;
    if (tid != null && cs.isNotEmpty) {
      for (final c in cs) {
        await db.bumpRule(tid, c.wrong, c.right);
      }
      final t = await db.teacher(tid);
      if (t != null) {
        final hw = {...t.hotwords, ...hotwordsFrom(cs)}.toList();
        // keep the list small; newest last
        t.hotwords = hw.length > 300 ? hw.sublist(hw.length - 300) : hw;
        await db.updateTeacher(t);
      }
    }
    await saveClip(lec, seg);
    return cs;
  }

  Future<void> confirmSegment(Lecture lec, Segment seg) async {
    seg.confirmed = true;
    await db.upsertSegment(seg);
    await saveClip(lec, seg);
  }

  /// Saves the segment's audio + corrected text for teacher training.
  Future<void> saveClip(Lecture lec, Segment seg) async {
    final tid = lec.teacherId;
    final audio = lec.audioPath;
    if (tid == null || audio == null) return;
    if (seg.words.isEmpty) return;
    final out = p.join(trainingDir.path, 't$tid', '${lec.uid}_${seg.idx}.wav');
    final f = await AudioStore.extractWav(audio, seg.aStart, seg.aEnd, out);
    if (f == null) return;
    await db.upsertClip(
      teacherId: tid,
      lectureUid: lec.uid,
      idx: seg.idx,
      path: f.path,
      text: seg.text.toUpperCase(),
    );
  }

  /// Plays the lecture audio from a word for a few seconds.
  /// Returns false when the audio no longer exists.
  Future<bool> playFrom(Lecture lec, Segment seg, Word w) async {
    final audio = lec.audioPath;
    if (audio == null || !await File(audio).exists()) return false;
    final from = math.max(0.0, seg.aStart + w.start - 0.3);
    final to = math.max(from + 0.5, math.min(from + 8.3, seg.aEnd + 0.5));
    final tmp = await getTemporaryDirectory();
    final out = p.join(tmp.path,
        'replay_${DateTime.now().millisecondsSinceEpoch % 100000}.wav');
    final f = await AudioStore.extractWav(audio, from, to, out);
    if (f == null) return false;
    await player.stop();
    await player.setFilePath(f.path);
    unawaited(player.play()); // play() completes only when playback ends
    return true;
  }
}
