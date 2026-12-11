import 'dart:convert';

/// One recognised word with its timing.
class Word {
  Word({
    required this.text,
    required this.start,
    required this.end,
    this.edited = false,
  });

  String text;

  /// Seconds from the start of its segment.
  double start;
  double end;
  bool edited;

  Map<String, dynamic> toJson() => {
        'w': text,
        's': double.parse(start.toStringAsFixed(2)),
        'e': double.parse(end.toStringAsFixed(2)),
        if (edited) 'x': 1,
      };

  factory Word.fromJson(Map<String, dynamic> j) => Word(
        text: j['w'] as String,
        start: (j['s'] as num).toDouble(),
        end: (j['e'] as num).toDouble(),
        edited: j['x'] == 1,
      );
}

/// A continuous stretch of speech (between pauses / silences).
class Segment {
  Segment({
    required this.lectureUid,
    required this.idx,
    required this.lStart,
    required this.lEnd,
    required this.aStart,
    required this.aEnd,
    required this.words,
    this.confirmed = false,
    this.edited = false,
  });

  final String lectureUid;
  final int idx;

  /// Lecture clock (seconds since the lecture started, pauses included).
  double lStart;
  double lEnd;

  /// Position inside the full saved lecture audio file, in seconds.
  double aStart;
  double aEnd;

  List<Word> words;
  bool confirmed;
  bool edited;

  String get text => words.map((w) => w.text).join(' ');

  Map<String, dynamic> toJson() => {
        'u': lectureUid,
        'i': idx,
        'ls': lStart,
        'le': lEnd,
        'as': aStart,
        'ae': aEnd,
        'w': words.map((w) => w.toJson()).toList(),
        'c': confirmed ? 1 : 0,
        'x': edited ? 1 : 0,
      };

  factory Segment.fromJson(Map<String, dynamic> j) => Segment(
        lectureUid: j['u'] as String,
        idx: j['i'] as int,
        lStart: (j['ls'] as num).toDouble(),
        lEnd: (j['le'] as num).toDouble(),
        aStart: (j['as'] as num).toDouble(),
        aEnd: (j['ae'] as num).toDouble(),
        words: (j['w'] as List)
            .map((e) => Word.fromJson(e as Map<String, dynamic>))
            .toList(),
        confirmed: j['c'] == 1,
        edited: j['x'] == 1,
      );

  Map<String, Object?> toRow() => {
        'lectureUid': lectureUid,
        'idx': idx,
        'lStart': lStart,
        'lEnd': lEnd,
        'aStart': aStart,
        'aEnd': aEnd,
        'wordsJson': jsonEncode(words.map((w) => w.toJson()).toList()),
        'confirmed': confirmed ? 1 : 0,
        'edited': edited ? 1 : 0,
      };

  factory Segment.fromRow(Map<String, Object?> r) => Segment(
        lectureUid: r['lectureUid'] as String,
        idx: r['idx'] as int,
        lStart: (r['lStart'] as num).toDouble(),
        lEnd: (r['lEnd'] as num).toDouble(),
        aStart: (r['aStart'] as num).toDouble(),
        aEnd: (r['aEnd'] as num).toDouble(),
        words: (jsonDecode(r['wordsJson'] as String) as List)
            .map((e) => Word.fromJson(e as Map<String, dynamic>))
            .toList(),
        confirmed: r['confirmed'] == 1,
        edited: r['edited'] == 1,
      );
}

class Lecture {
  Lecture({
    required this.uid,
    required this.title,
    required this.teacherName,
    required this.startedAt,
    required this.isHost,
    this.teacherId,
    this.audioPath,
    this.durationSec = 0,
  });

  final String uid;
  String title;
  final int? teacherId;
  final String teacherName;
  final DateTime startedAt;
  final bool isHost;
  String? audioPath;
  double durationSec;

  Map<String, Object?> toRow() => {
        'uid': uid,
        'title': title,
        'teacherId': teacherId,
        'teacherName': teacherName,
        'startedAt': startedAt.millisecondsSinceEpoch,
        'isHost': isHost ? 1 : 0,
        'audioPath': audioPath,
        'durationSec': durationSec,
      };

  factory Lecture.fromRow(Map<String, Object?> r) => Lecture(
        uid: r['uid'] as String,
        title: r['title'] as String,
        teacherId: r['teacherId'] as int?,
        teacherName: r['teacherName'] as String,
        startedAt:
            DateTime.fromMillisecondsSinceEpoch(r['startedAt'] as int),
        isHost: r['isHost'] == 1,
        audioPath: r['audioPath'] as String?,
        durationSec: (r['durationSec'] as num?)?.toDouble() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'title': title,
        'teacherName': teacherName,
        'startedAt': startedAt.millisecondsSinceEpoch,
      };
}

class Teacher {
  Teacher({
    required this.id,
    required this.name,
    this.modelId,
    this.hotwords = const [],
  });

  final int id;
  String name;

  /// Installed model used for this teacher (null = default model).
  String? modelId;

  /// Words boosted while decoding (UPPERCASE, as the model's vocabulary).
  List<String> hotwords;

  factory Teacher.fromRow(Map<String, Object?> r) => Teacher(
        id: r['id'] as int,
        name: r['name'] as String,
        modelId: r['modelId'] as String?,
        hotwords: ((r['hotwords'] as String?) ?? '')
            .split('\n')
            .where((s) => s.trim().isNotEmpty)
            .toList(),
      );
}

/// Auto-correction learned from repeated edits.
class Rule {
  Rule({
    required this.id,
    required this.teacherId,
    required this.wrong,
    required this.right,
    required this.count,
  });

  final int id;
  final int teacherId;
  final String wrong; // lowercase, space separated
  final String right;
  final int count;

  factory Rule.fromRow(Map<String, Object?> r) => Rule(
        id: r['id'] as int,
        teacherId: r['teacherId'] as int,
        wrong: r['wrong'] as String,
        right: r['right'] as String,
        count: r['count'] as int,
      );
}

String fmtClock(double seconds) {
  final s = seconds.round();
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final sec = s % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
}
