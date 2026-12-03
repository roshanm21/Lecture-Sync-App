import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/models.dart';
import '../core/services.dart';
import 'group_net.dart';

/// A student's phone following the host. Every segment received is also
/// saved locally, so notes stay readable offline after class.
class ClientSession extends ChangeNotifier {
  ClientSession(this.s, this.hosts, this.port, this.name);

  final Services s;
  final List<String> hosts;
  final int port;
  final String name;

  late final GroupConnection _conn = GroupConnection(hosts, port);

  bool connected = false;
  String hostState = 'idle';
  bool paused = false;
  String? teacherName;
  String? myId;
  String? controllerId;
  Lecture? lecture;
  final List<Segment> segments = [];
  String partial = '';
  Future<void> _chain = Future.value();

  bool get isController => myId != null && myId == controllerId;
  bool get live => hostState == 'live';

  void start() {
    _conn.onStatus = (c) {
      connected = c;
      if (c) _conn.send({'t': 'join', 'name': name});
      notifyListeners();
    };
    // handle messages one at a time, in order
    _conn.onMessage = (m) => _chain = _chain.then((_) => _onMsg(m)).catchError((_) {});
    unawaited(_conn.connect());
  }

  Future<void> _onMsg(Msg m) async {
    switch (m['t']) {
      case 'hello':
        if (m['you'] != null) myId = m['you'] as String;
        _applyState(m);
        partial = (m['partial'] as String?) ?? '';
        final lj = m['lecture'] as Map<String, dynamic>?;
        if (lj != null) {
          await _setLecture(lj);
          final segs = (m['segments'] as List)
              .map((e) => Segment.fromJson(e as Map<String, dynamic>))
              .toList();
          segments
            ..clear()
            ..addAll(segs);
          for (final x in segs) {
            await s.db.upsertSegment(x);
          }
        }
        break;
      case 'state':
        _applyState(m);
        break;
      case 'partial':
        partial = (m['text'] as String?) ?? '';
        break;
      case 'segment':
        final seg = Segment.fromJson(m['seg'] as Map<String, dynamic>);
        if (lecture == null || seg.lectureUid != lecture!.uid) break;
        final i = segments.indexWhere((x) => x.idx == seg.idx);
        if (i >= 0) {
          segments[i] = seg;
        } else {
          segments.add(seg);
          segments.sort((a, b) => a.idx.compareTo(b.idx));
        }
        await s.db.upsertSegment(seg);
        break;
      case 'end':
        partial = '';
        break;
    }
    notifyListeners();
  }

  void _applyState(Msg m) {
    hostState = (m['state'] as String?) ?? hostState;
    paused = (m['paused'] as bool?) ?? false;
    teacherName = m['teacher'] as String?;
    controllerId = m['controller'] as String?;
  }

  Future<void> _setLecture(Map<String, dynamic> j) async {
    final uid = j['uid'] as String;
    if (lecture?.uid == uid) return;
    lecture = Lecture(
      uid: uid,
      title: j['title'] as String,
      teacherName: j['teacherName'] as String,
      startedAt: DateTime.fromMillisecondsSinceEpoch(j['startedAt'] as int),
      isHost: false,
    );
    segments.clear();
    final existing = await s.db.lecture(uid);
    if (existing == null) await s.db.upsertLecture(lecture!);
  }

  // ------------------------------------------------------------ actions
  void claimController() => _conn.send({'t': 'claim'});
  void releaseController() => _conn.send({'t': 'release'});
  void pause() => _conn.send({'t': 'pause'});
  void resume() => _conn.send({'t': 'resume'});
  void startLecture() => _conn.send({'t': 'start'});
  void stopLecture() => _conn.send({'t': 'stop'});

  /// Edits go to the host, which learns from them and sends the
  /// corrected sentence back to everyone.
  void edit(Segment seg, String text) {
    if (!connected) return;
    _conn.send({'t': 'edit', 'uid': seg.lectureUid, 'idx': seg.idx, 'text': text});
  }

  void confirm(Segment seg) {
    if (!connected) return;
    _conn.send({'t': 'confirm', 'uid': seg.lectureUid, 'idx': seg.idx});
  }

  Future<void> close() => _conn.close();
}
