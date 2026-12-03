import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'models.dart';

/// All local storage (SQLite). Works fully offline.
class AppDb {
  AppDb._(this.db);
  final Database db;

  static Future<AppDb> open() async {
    final dir = await getDatabasesPath();
    final db = await openDatabase(
      p.join(dir, 'lecture_sync.db'),
      version: 1,
      onCreate: (db, v) async {
        await db.execute('''
          CREATE TABLE teachers(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            modelId TEXT,
            hotwords TEXT NOT NULL DEFAULT ''
          )''');
        await db.execute('''
          CREATE TABLE rules(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            teacherId INTEGER NOT NULL,
            wrong TEXT NOT NULL,
            right TEXT NOT NULL,
            count INTEGER NOT NULL DEFAULT 1,
            UNIQUE(teacherId, wrong, right)
          )''');
        await db.execute('''
          CREATE TABLE lectures(
            uid TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            teacherId INTEGER,
            teacherName TEXT NOT NULL,
            startedAt INTEGER NOT NULL,
            isHost INTEGER NOT NULL,
            audioPath TEXT,
            durationSec REAL NOT NULL DEFAULT 0
          )''');
        await db.execute('''
          CREATE TABLE segments(
            lectureUid TEXT NOT NULL,
            idx INTEGER NOT NULL,
            lStart REAL, lEnd REAL, aStart REAL, aEnd REAL,
            wordsJson TEXT NOT NULL,
            confirmed INTEGER NOT NULL DEFAULT 0,
            edited INTEGER NOT NULL DEFAULT 0,
            PRIMARY KEY(lectureUid, idx)
          )''');
        await db.execute('''
          CREATE TABLE clips(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            teacherId INTEGER NOT NULL,
            lectureUid TEXT NOT NULL,
            idx INTEGER NOT NULL,
            path TEXT NOT NULL,
            text TEXT NOT NULL,
            exported INTEGER NOT NULL DEFAULT 0,
            UNIQUE(lectureUid, idx)
          )''');
        // 7 empty teacher slots to start with; rename them in the app.
        for (var i = 1; i <= 7; i++) {
          await db.insert('teachers', {'name': 'Teacher $i', 'hotwords': ''});
        }
      },
    );
    return AppDb._(db);
  }

  // ---------- teachers ----------
  Future<List<Teacher>> teachers() async =>
      (await db.query('teachers', orderBy: 'id')).map(Teacher.fromRow).toList();

  Future<Teacher?> teacher(int id) async {
    final r = await db.query('teachers', where: 'id=?', whereArgs: [id]);
    return r.isEmpty ? null : Teacher.fromRow(r.first);
  }

  Future<int> addTeacher(String name) =>
      db.insert('teachers', {'name': name, 'hotwords': ''});

  Future<void> updateTeacher(Teacher t) => db.update(
        'teachers',
        {
          'name': t.name,
          'modelId': t.modelId,
          'hotwords': t.hotwords.join('\n'),
        },
        where: 'id=?',
        whereArgs: [t.id],
      );

  Future<void> deleteTeacher(int id) async {
    await db.delete('teachers', where: 'id=?', whereArgs: [id]);
    await db.delete('rules', where: 'teacherId=?', whereArgs: [id]);
  }

  // ---------- rules ----------
  Future<List<Rule>> rules(int teacherId, {int minCount = 1}) async =>
      (await db.query('rules',
              where: 'teacherId=? AND count>=?',
              whereArgs: [teacherId, minCount],
              orderBy: 'count DESC'))
          .map(Rule.fromRow)
          .toList();

  /// Records one correction; returns how many times it has been seen.
  Future<int> bumpRule(int teacherId, String wrong, String right) async {
    final ex = await db.query('rules',
        where: 'teacherId=? AND wrong=? AND right=?',
        whereArgs: [teacherId, wrong, right]);
    if (ex.isEmpty) {
      await db.insert('rules',
          {'teacherId': teacherId, 'wrong': wrong, 'right': right, 'count': 1});
      return 1;
    }
    final c = (ex.first['count'] as int) + 1;
    await db.update('rules', {'count': c},
        where: 'id=?', whereArgs: [ex.first['id']]);
    return c;
  }

  Future<void> deleteRule(int id) =>
      db.delete('rules', where: 'id=?', whereArgs: [id]);

  // ---------- lectures ----------
  Future<void> upsertLecture(Lecture l) =>
      db.insert('lectures', l.toRow(),
          conflictAlgorithm: ConflictAlgorithm.replace);

  Future<List<Lecture>> lectures() async =>
      (await db.query('lectures', orderBy: 'startedAt DESC'))
          .map(Lecture.fromRow)
          .toList();

  Future<Lecture?> lecture(String uid) async {
    final r = await db.query('lectures', where: 'uid=?', whereArgs: [uid]);
    return r.isEmpty ? null : Lecture.fromRow(r.first);
  }

  Future<void> deleteLecture(String uid) async {
    await db.delete('lectures', where: 'uid=?', whereArgs: [uid]);
    await db.delete('segments', where: 'lectureUid=?', whereArgs: [uid]);
  }

  // ---------- segments ----------
  Future<void> upsertSegment(Segment s) => db.insert('segments', s.toRow(),
      conflictAlgorithm: ConflictAlgorithm.replace);

  Future<List<Segment>> segments(String lectureUid) async =>
      (await db.query('segments',
              where: 'lectureUid=?',
              whereArgs: [lectureUid],
              orderBy: 'idx'))
          .map(Segment.fromRow)
          .toList();

  // ---------- training clips ----------
  Future<void> upsertClip({
    required int teacherId,
    required String lectureUid,
    required int idx,
    required String path,
    required String text,
  }) =>
      db.insert(
        'clips',
        {
          'teacherId': teacherId,
          'lectureUid': lectureUid,
          'idx': idx,
          'path': path,
          'text': text,
          'exported': 0,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  Future<List<Map<String, Object?>>> clips(int teacherId,
          {bool onlyNew = false}) =>
      db.query('clips',
          where: onlyNew ? 'teacherId=? AND exported=0' : 'teacherId=?',
          whereArgs: [teacherId],
          orderBy: 'id');

  Future<Map<int, int>> clipCounts() async {
    final rows = await db.rawQuery(
        'SELECT teacherId, COUNT(*) c FROM clips GROUP BY teacherId');
    return {for (final r in rows) r['teacherId'] as int: r['c'] as int};
  }

  Future<void> markExported(List<int> ids) async {
    if (ids.isEmpty) return;
    await db.update('clips', {'exported': 1},
        where: 'id IN (${List.filled(ids.length, '?').join(',')})',
        whereArgs: ids);
  }

  Future<List<Map<String, Object?>>> exportedClips() =>
      db.query('clips', where: 'exported=1');

  Future<void> deleteClips(List<int> ids) async {
    if (ids.isEmpty) return;
    await db.delete('clips',
        where: 'id IN (${List.filled(ids.length, '?').join(',')})',
        whereArgs: ids);
  }
}
