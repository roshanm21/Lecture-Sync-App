import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/asr_engine.dart';
import '../core/audio_store.dart';
import '../core/learning.dart';
import '../core/models.dart';
import '../core/services.dart';
import '../core/text_cleanup.dart';
import 'group_net.dart';

enum HostState { idle, starting, standby, live }

class _Chunk {
  _Chunk(this.pcm, this.at);
  final Int16List pcm;
  final double at; // lecture clock when captured
}

/// Runs on the phone under the teacher's desk: records, transcribes,
/// stores and broadcasts to every phone in the group.
class HostSession extends ChangeNotifier {
  HostSession(this.s);
  final Services s;

  HostState state = HostState.idle;
  bool paused = false;
  String? error;

  Teacher? teacher;
  Lecture? lecture;
  final List<Segment> segments = [];
  List<Word> partial = [];

  final GroupServer server = GroupServer();
  List<String> ips = [];
  String? controllerId;

  AsrEngine? _engine;
  AudioStore? _audio;
  AudioRecorder? _rec;
  StreamSubscription<Uint8List>? _micSub;
  final Stopwatch _clock = Stopwatch();
  Future<void> _pendingFinishes = Future<void>.value();
  List<Rule> _rules = [];
  int _nextIdx = 0;
  double? _segLStart;
  double _segAStart = 0;
  String _lastPartial = '';
  DateTime _lastNotify = DateTime.fromMillisecondsSinceEpoch(0);

  bool isLiveLecture(String uid) =>
      state == HostState.live && lecture?.uid == uid;

  int get clients => server.count;
  String get controllerName =>
      controllerId == null ? '-' : (server.names[controllerId] ?? controllerId!);
  double get elapsed => _clock.elapsedMilliseconds / 1000.0;

  // ---------------------------------------------------------------- setup
  /// Loads the teacher's model and opens the group server ("desk mode").
  Future<void> openStandby(Teacher t) async {
    error = null;
    state = HostState.starting;
    notifyListeners();
    try {
      final modelId = t.modelId ??
          (s.settings.offlineModelId.isNotEmpty
              ? s.settings.offlineModelId
              : s.settings.defaultModelId);
      final m = await s.models.get(modelId);
      if (m == null) {
        throw Exception('No speech model installed. Open MODELS first.');
      }
      _engine?.dispose();
      _engine = AsrEngine.create(m,
          threads: s.settings.threads,
          hotwordScore: s.settings.hotwordScore,
          onlineModelEndpoint: s.settings.onlineModelEndpoint,
          offlineModelId: m.spec.id);
      teacher = t;
      _rules = await s.db.rules(t.id, minCount: s.settings.ruleThreshold);
      _engine!.setHotwords(t.hotwords);
      _engine!.newStream();

      server.onMessage = _onClientMessage;
      server.onLeave = (id) {
        if (controllerId == id) controllerId = null;
        notifyListeners();
      };
      await server.start(s.settings.port);
      ips = await GroupServer.localIps();
      await WakelockPlus.enable();
      state = HostState.standby;
    } catch (e) {
      error = '$e';
      state = HostState.idle;
    }
    notifyListeners();
  }

  Future<void> refreshIps() async {
    ips = await GroupServer.localIps();
    notifyListeners();
  }

  // ------------------------------------------------------------- lecture
  Future<void> startLecture({String? title}) async {
    if (state != HostState.standby || teacher == null) return;
    error = null;
    final rec = AudioRecorder();
    if (!await rec.hasPermission()) {
      error = 'Microphone permission denied';
      notifyListeners();
      await rec.dispose();
      return;
    }
    final now = DateTime.now();
    final uid =
        '${now.millisecondsSinceEpoch.toRadixString(36)}${math.Random().nextInt(1 << 20).toRadixString(36)}';
    final t = teacher!;
    lecture = Lecture(
      uid: uid,
      title: (title == null || title.isEmpty)
          ? '${t.name} · ${_fmtDate(now)}'
          : title,
      teacherId: t.id,
      teacherName: t.name,
      startedAt: now,
      isHost: true,
      audioPath: s.audioPathFor(uid),
    );
    await s.db.upsertLecture(lecture!);
    segments.clear();
    partial = [];
    _nextIdx = 0;
    _segLStart = null;
    _pendingFinishes = Future<void>.value();
    paused = false;
    _rules = await s.db.rules(t.id, minCount: s.settings.ruleThreshold);
    _engine!.setHotwords((await s.db.teacher(t.id))?.hotwords ?? t.hotwords);
    _engine!.newStream();

    _audio = AudioStore(lecture!.audioPath!);
    await _audio!.open();

    _clock
      ..reset()
      ..start();
    final stream = await rec.startStream(const RecordConfig(
      encoder: AudioEncoder.pcm16bits,
      sampleRate: 16000,
      numChannels: 1,
    ));
    _rec = rec;
    _micSub = stream.listen(_onMic);
    state = HostState.live;
    server.broadcast(_helloMsg());
    notifyListeners();
  }

  Future<void> stopLecture() async {
    if (state != HostState.live) return;
    await _micSub?.cancel();
    _micSub = null;
    try {
      await _rec?.stop();
    } catch (_) {}
    await _rec?.dispose();
    _rec = null;
    await _finishSegment();
    _clock.stop();
    await _audio?.close();
    _audio = null;
    final l = lecture!;
    l.durationSec = elapsed;
    await s.db.upsertLecture(l);
    paused = false;
    partial = [];
    state = HostState.standby;
    server.broadcast({'t': 'end', 'uid': l.uid});
    server.broadcast(_stateMsg());
    notifyListeners();
  }

  /// Hold-to-pause pressed: stop processing new audio and close the current
  /// sentence. Samples already received are retained.
  Future<void> pause() async {
    if (state != HostState.live || paused) return;
    paused = true;
    await _finishSegment();
    server.broadcast(_stateMsg());
    notifyListeners();
  }

  void resume() {
    if (state != HostState.live || !paused) return;
    paused = false;
    server.broadcast(_stateMsg());
    notifyListeners();
  }

  /// Closes desk mode completely.
  Future<void> close() async {
    if (state == HostState.live) await stopLecture();
    await server.stop();
    _engine?.dispose();
    _engine = null;
    teacher = null;
    controllerId = null;
    state = HostState.idle;
    await WakelockPlus.disable();
    notifyListeners();
  }

  // --------------------------------------------------------------- audio
  void _onMic(Uint8List data) {
    if (state != HostState.live || paused) return; // paused audio is thrown away
    final pcm = bytesToInt16(data);
    if (pcm.isEmpty) return;
    _process(_Chunk(pcm, elapsed - pcm.length / 16000.0));
  }

  void _process(_Chunk c) {
    final engine = _engine;
    final audio = _audio;
    if (engine == null || audio == null) return;
    if (_segLStart == null) {
      _segLStart = c.at;
      _segAStart = audio.seconds;
    }
    audio.add(c.pcm);
    final endpoint = engine.accept(int16ToFloat(c.pcm));
    if (endpoint) {
      final words = engine.currentWords();
      if (words.isEmpty) {
        // silence only: start a fresh segment window
        engine.endSegment();
        _segLStart = null;
        partial = [];
      } else {
        unawaited(_finishSegment());
      }
      return;
    }
    partial = engine.currentWords();
    final text = partial.map((w) => w.text).join(' ');
    if (text != _lastPartial) {
      _lastPartial = text;
      server.broadcast({'t': 'partial', 'text': text});
    }
    final now = DateTime.now();
    if (now.difference(_lastNotify).inMilliseconds > 120) {
      _lastNotify = now;
      notifyListeners();
    }
  }

  Future<void> _finishSegment() {
    final engine = _engine;
    final l = lecture;
    final lStart = _segLStart;
    if (engine == null || l == null) return _pendingFinishes;
    var words = engine.currentWords();
    engine.setHotwords(teacher?.hotwords ?? const []);
    engine.endSegment();
    _segLStart = null;
    partial = [];
    _lastPartial = '';
    final online = s.settings.onlineModelEndpoint.trim();
    if ((words.isEmpty && online.isEmpty) || lStart == null) {
      notifyListeners();
      return _pendingFinishes;
    }
    final aStart = _segAStart;
    final aEnd = _audio?.seconds ??
        (aStart + (words.isEmpty ? 0.0 : words.last.end));
    _pendingFinishes = _pendingFinishes.then((_) => _emitSegment(
          engine: engine,
          lecture: l,
          words: words,
          lStart: lStart,
          aStart: aStart,
          aEnd: aEnd,
          online: online,
        ));
    return _pendingFinishes;
  }

  Future<void> _emitSegment({
    required AsrEngine engine,
    required Lecture lecture,
    required List<Word> words,
    required double lStart,
    required double aStart,
    required double aEnd,
    required String online,
  }) async {
    String transcript;
    try {
      if (online.isNotEmpty) {
        final audioPath = lecture.audioPath;
        if (audioPath == null) {
          throw StateError('Lecture audio file is unavailable');
        }
        final temp = await getTemporaryDirectory();
        final wav = await AudioStore.extractWav(
          audioPath,
          aStart,
          aEnd,
          p.join(temp.path, 'transcription_${lecture.uid}_$_nextIdx.wav'),
        );
        if (wav == null) {
          throw StateError('Could not prepare the audio for transcription');
        }
        try {
          transcript = await engine.transcribeOnline(await wav.readAsBytes());
        } finally {
          if (await wav.exists()) await wav.delete();
        }
      } else {
        words = applyRules(words, _rules);
        transcript = words.map((w) => w.text).join(' ');
      }
    } catch (e) {
      error = 'Transcription failed: $e';
      notifyListeners();
      return;
    }

    final sentences = cleanAndSplit(
      transcript,
      const CleanupOptions(
        splitSentences: true,
        removeRepeats: true,
        removeFillers: true,
      ),
      sourceWords: online.isEmpty ? words : const [],
      duration: aEnd - aStart,
    );
    for (final sentence in sentences) {
      if (online.isNotEmpty) {
        applyRules(sentence, _rules);
      }
      if (sentence.isEmpty) continue;
      final seg = Segment(
        lectureUid: lecture.uid,
        idx: _nextIdx++,
        lStart: lStart + sentence.first.start,
        lEnd: lStart + sentence.last.end,
        aStart: aStart,
        aEnd: aEnd,
        words: sentence,
      );
      segments.add(seg);
      server.broadcast({'t': 'segment', 'seg': seg.toJson()});
      try {
        await s.db.upsertSegment(seg);
      } catch (e) {
        error = 'Could not save transcript segment: $e';
        notifyListeners();
        return;
      }
    }
    error = null;
    server.broadcast({'t': 'partial', 'text': ''});
    notifyListeners();
  }

  // -------------------------------------------------------------- edits
  Segment? _seg(int idx) {
    for (final x in segments) {
      if (x.idx == idx) return x;
    }
    return null;
  }

  Future<void> editSegment(int idx, String newText) async {
    final seg = _seg(idx);
    final l = lecture;
    if (seg == null || l == null || newText.trim().isEmpty) return;
    await s.editSegment(l, seg, newText);
    await _reloadLearning();
    server.broadcast({'t': 'segment', 'seg': seg.toJson()});
    notifyListeners();
  }

  Future<void> confirmSegment(int idx) async {
    final seg = _seg(idx);
    final l = lecture;
    if (seg == null || l == null) return;
    await s.confirmSegment(l, seg);
    server.broadcast({'t': 'segment', 'seg': seg.toJson()});
    notifyListeners();
  }

  Future<void> _reloadLearning() async {
    final t = teacher;
    if (t == null) return;
    final fresh = await s.db.teacher(t.id);
    if (fresh != null) teacher = fresh;
    _rules = await s.db.rules(t.id, minCount: s.settings.ruleThreshold);
    // takes effect at the next sentence
    _engine?.setHotwords(teacher!.hotwords);
  }

  // ------------------------------------------------------------ network
  Map<String, dynamic> _stateMsg() => {
        't': 'state',
        'state': state.name,
        'paused': paused,
        'teacher': teacher?.name,
        'controller': controllerId,
      };

  Map<String, dynamic> _helloMsg() => {
        't': 'hello',
        'state': state.name,
        'paused': paused,
        'teacher': teacher?.name,
        'controller': controllerId,
        'lecture': state == HostState.live ? lecture?.toJson() : null,
        'segments': state == HostState.live
            ? segments.map((x) => x.toJson()).toList()
            : <dynamic>[],
        'partial': _lastPartial,
      };

  void _onClientMessage(String id, Msg m) {
    switch (m['t']) {
      case 'join':
        server.send(id, {..._helloMsg(), 'you': id});
        notifyListeners();
        break;
      case 'claim':
        controllerId = id;
        server.broadcast(_stateMsg());
        notifyListeners();
        break;
      case 'release':
        if (controllerId == id) controllerId = null;
        server.broadcast(_stateMsg());
        notifyListeners();
        break;
      case 'pause':
        if (id == controllerId) unawaited(pause());
        break;
      case 'resume':
        if (id == controllerId) resume();
        break;
      case 'start':
        if (id == controllerId) unawaited(startLecture());
        break;
      case 'stop':
        if (id == controllerId) unawaited(stopLecture());
        break;
      case 'edit':
        if (m['uid'] == lecture?.uid) {
          unawaited(editSegment(m['idx'] as int, m['text'] as String));
        }
        break;
      case 'confirm':
        if (m['uid'] == lecture?.uid) {
          unawaited(confirmSegment(m['idx'] as int));
        }
        break;
    }
  }

  static String _fmtDate(DateTime d) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)} ${two(d.hour)}:${two(d.minute)}';
  }
}
