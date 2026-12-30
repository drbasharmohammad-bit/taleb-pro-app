import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../core/models.dart';
import 'contracts.dart';

/// إنشاء مخزن الطالب المناسب للمنصة.
///
/// على المنصات الأصلية SQLite عبر sqflite (مصدر الحقيقة الدائم).
/// على الويب sqflite لا يعمل، فنستخدم تنفيذ ذاكرة بنفس الواجهة
/// للمعاينة فقط — بياناته تضيع عند إغلاق الصفحة، وليس بديلًا عن القاعدة.
UserStore createUserStore() => kIsWeb ? MemoryUserStore() : SqliteUserStore();

int _nowMs() => DateTime.now().millisecondsSinceEpoch;

String _snapshot(QuestionItem q) => jsonEncode(q.toJson());

QuestionItem _fromSnapshot(String json) =>
    QuestionItem.fromJson(jsonDecode(json) as Map<String, dynamic>);

/// تنفيذ [UserStore] على SQLite.
///
/// كل كتابة مهمة (تقدم، مفضلة، ملاحظة، نقطة ذهبية، امتحان، إعداد)
/// تُسجَّل في نفس المعاملة كعملية معلّقة في `pending_ops` جاهزة لمزامنة
/// مستقبلية. الجلسات (حالة مؤقتة كامتحان جارٍ) محلية عابرة فلا تُسجَّل.
///
/// الأسئلة في «أخطائي» والمفضلة والملاحظات تُعاد من `snapshot_json`
/// المحفوظة وقت الكتابة، فتبقى قابلة للعرض حتى قبل تحميل فرعها.
class SqliteUserStore implements UserStore {
  Database? _db;
  Future<void>? _initFuture;

  @override
  Future<void> init() async {
    final existing = _initFuture;
    if (existing != null) return existing;
    final future = _open();
    _initFuture = future;
    try {
      await future;
    } catch (_) {
      // فشل الفتح لا يُحبس للأبد: المحاولة التالية تعيد المحاولة.
      if (identical(_initFuture, future)) _initFuture = null;
      rethrow;
    }
  }

  Future<void> _open() async {
    final dir = await getDatabasesPath();
    _db = await openDatabase(
      p.join(dir, 'taleb_pro.db'),
      version: 1,
      onCreate: (db, version) async {
        final batch = db.batch();
        batch.execute(
          'CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
        );
        batch.execute(
          'CREATE TABLE sessions (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
        );
        batch.execute(
          'CREATE TABLE progress ('
          'question_key TEXT PRIMARY KEY, '
          'branch TEXT NOT NULL, '
          'category_id INTEGER NOT NULL, '
          'correct INTEGER NOT NULL, '
          'times INTEGER NOT NULL, '
          'answered_at INTEGER NOT NULL, '
          'snapshot_json TEXT NOT NULL)',
        );
        batch.execute(
          'CREATE TABLE favorites ('
          'question_key TEXT PRIMARY KEY, '
          'branch TEXT NOT NULL, '
          'created_at INTEGER NOT NULL, '
          'snapshot_json TEXT NOT NULL)',
        );
        batch.execute(
          'CREATE TABLE notes ('
          'question_key TEXT PRIMARY KEY, '
          'branch TEXT NOT NULL, '
          'note TEXT NOT NULL, '
          'updated_at INTEGER NOT NULL, '
          'snapshot_json TEXT NOT NULL)',
        );
        batch.execute(
          'CREATE TABLE golden ('
          'question_key TEXT PRIMARY KEY, '
          'branch TEXT NOT NULL, '
          'subject_name TEXT NOT NULL, '
          'lesson_name TEXT NOT NULL, '
          'title TEXT NOT NULL, '
          'body TEXT NOT NULL, '
          'created_at INTEGER NOT NULL, '
          'derived INTEGER NOT NULL)',
        );
        batch.execute(
          'CREATE TABLE attempts ('
          'id INTEGER PRIMARY KEY AUTOINCREMENT, '
          'branch TEXT NOT NULL, '
          'category_id INTEGER NOT NULL, '
          'title TEXT NOT NULL, '
          'total INTEGER NOT NULL, '
          'correct INTEGER NOT NULL, '
          'started_at INTEGER NOT NULL, '
          'finished_at INTEGER NOT NULL, '
          'duration_seconds INTEGER NOT NULL, '
          'answers_json TEXT NOT NULL)',
        );
        batch.execute(
          'CREATE TABLE pending_ops ('
          'id INTEGER PRIMARY KEY AUTOINCREMENT, '
          'op_type TEXT NOT NULL, '
          'entity_key TEXT NOT NULL, '
          'payload_json TEXT NOT NULL, '
          'created_at INTEGER NOT NULL)',
        );
        batch.execute(
          'CREATE INDEX idx_progress_branch ON progress (branch, correct)',
        );
        batch.execute(
          'CREATE INDEX idx_favorites_branch ON favorites (branch)',
        );
        batch.execute('CREATE INDEX idx_notes_branch ON notes (branch)');
        batch.execute('CREATE INDEX idx_golden_branch ON golden (branch)');
        batch.execute(
          'CREATE INDEX idx_attempts_branch ON attempts (branch, finished_at)',
        );
        await batch.commit(noResult: true);
      },
    );
  }

  Future<Database> _database() async {
    await init();
    return _db!;
  }

  Future<void> _addOp(
    DatabaseExecutor ex,
    String opType,
    String entityKey,
    Map<String, dynamic> payload,
  ) {
    return ex.insert('pending_ops', {
      'op_type': opType,
      'entity_key': entityKey,
      'payload_json': jsonEncode(payload),
      'created_at': _nowMs(),
    });
  }

  // -- الإعدادات والجلسة -----------------------------------------------------

  @override
  Future<String?> getSetting(String key) async {
    final db = await _database();
    final rows = await db.query(
      'settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  @override
  Future<void> setSetting(String key, String value) async {
    final db = await _database();
    await db.transaction((txn) async {
      await txn.insert(
        'settings',
        {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await _addOp(txn, 'setting_set', key, {'key': key, 'value': value});
    });
  }

  @override
  Future<Map<String, dynamic>?> getSession(String key) async {
    final db = await _database();
    final rows = await db.query(
      'sessions',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final decoded = jsonDecode(rows.first['value'] as String);
    return decoded is Map<String, dynamic> ? decoded : null;
  }

  @override
  Future<void> setSession(String key, Map<String, dynamic> value) async {
    final db = await _database();
    await db.insert(
      'sessions',
      {'key': key, 'value': jsonEncode(value)},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> clearSession(String key) async {
    final db = await _database();
    await db.delete('sessions', where: 'key = ?', whereArgs: [key]);
  }

  // -- التقدم وأخطائي --------------------------------------------------------

  @override
  Future<void> recordAnswer(QuestionItem q, {required bool correct}) async {
    final db = await _database();
    final now = _nowMs();
    await db.transaction((txn) async {
      final existing = await txn.query(
        'progress',
        columns: ['times'],
        where: 'question_key = ?',
        whereArgs: [q.key],
        limit: 1,
      );
      final times =
          existing.isEmpty ? 1 : (existing.first['times'] as int) + 1;
      await txn.insert(
        'progress',
        {
          'question_key': q.key,
          'branch': q.branch.id,
          'category_id': q.categoryId,
          // آخر إجابة هي الحاكمة: من أخطأ ثم أصاب يخرج من «أخطائي».
          'correct': correct ? 1 : 0,
          'times': times,
          'answered_at': now,
          'snapshot_json': _snapshot(q),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await _addOp(txn, 'answer_recorded', q.key, {
        'questionKey': q.key,
        'branch': q.branch.id,
        'categoryId': q.categoryId,
        'correct': correct,
        'times': times,
        'answeredAt': now,
      });
    });
  }

  @override
  Future<Set<String>> answeredKeys(Branch branch) async {
    final db = await _database();
    final rows = await db.query(
      'progress',
      columns: ['question_key'],
      where: 'branch = ?',
      whereArgs: [branch.id],
    );
    return rows.map((r) => r['question_key'] as String).toSet();
  }

  @override
  Future<List<QuestionItem>> wrongQuestions(Branch branch) async {
    final db = await _database();
    final rows = await db.query(
      'progress',
      columns: ['snapshot_json'],
      where: 'branch = ? AND correct = 0',
      whereArgs: [branch.id],
      orderBy: 'answered_at DESC',
    );
    return rows
        .map((r) => _fromSnapshot(r['snapshot_json'] as String))
        .toList(growable: false);
  }

  @override
  Future<int> answeredCountInCategory(Branch branch, int categoryId) async {
    final db = await _database();
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS c FROM progress WHERE branch = ? AND category_id = ?',
      [branch.id, categoryId],
    );
    return (rows.first['c'] as int?) ?? 0;
  }

  // -- المفضلة والملاحظات ----------------------------------------------------

  @override
  Future<bool> isFavorite(String questionKey) async {
    final db = await _database();
    final rows = await db.query(
      'favorites',
      columns: ['question_key'],
      where: 'question_key = ?',
      whereArgs: [questionKey],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  @override
  Future<void> toggleFavorite(QuestionItem q) async {
    final db = await _database();
    await db.transaction((txn) async {
      final existing = await txn.query(
        'favorites',
        columns: ['question_key'],
        where: 'question_key = ?',
        whereArgs: [q.key],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        await txn.delete(
          'favorites',
          where: 'question_key = ?',
          whereArgs: [q.key],
        );
        await _addOp(txn, 'favorite_removed', q.key, {'questionKey': q.key});
      } else {
        await txn.insert('favorites', {
          'question_key': q.key,
          'branch': q.branch.id,
          'created_at': _nowMs(),
          'snapshot_json': _snapshot(q),
        });
        await _addOp(txn, 'favorite_added', q.key, {
          'questionKey': q.key,
          'branch': q.branch.id,
        });
      }
    });
  }

  @override
  Future<List<QuestionItem>> favorites(Branch branch) async {
    final db = await _database();
    final rows = await db.query(
      'favorites',
      columns: ['snapshot_json'],
      where: 'branch = ?',
      whereArgs: [branch.id],
      orderBy: 'created_at DESC',
    );
    return rows
        .map((r) => _fromSnapshot(r['snapshot_json'] as String))
        .toList(growable: false);
  }

  @override
  Future<String?> noteFor(String questionKey) async {
    final db = await _database();
    final rows = await db.query(
      'notes',
      columns: ['note'],
      where: 'question_key = ?',
      whereArgs: [questionKey],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['note'] as String?;
  }

  @override
  Future<void> saveNote(QuestionItem q, String note) async {
    final db = await _database();
    final trimmed = note.trim();
    await db.transaction((txn) async {
      if (trimmed.isEmpty) {
        // ملاحظة فارغة تعني حذفها.
        await txn.delete('notes', where: 'question_key = ?', whereArgs: [q.key]);
        await _addOp(txn, 'note_deleted', q.key, {'questionKey': q.key});
      } else {
        await txn.insert(
          'notes',
          {
            'question_key': q.key,
            'branch': q.branch.id,
            'note': trimmed,
            'updated_at': _nowMs(),
            'snapshot_json': _snapshot(q),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        await _addOp(txn, 'note_saved', q.key, {
          'questionKey': q.key,
          'branch': q.branch.id,
          'note': trimmed,
        });
      }
    });
  }

  @override
  Future<List<(QuestionItem, String)>> notes(Branch branch) async {
    final db = await _database();
    final rows = await db.query(
      'notes',
      columns: ['snapshot_json', 'note'],
      where: 'branch = ?',
      whereArgs: [branch.id],
      orderBy: 'updated_at DESC',
    );
    return rows
        .map(
          (r) => (
            _fromSnapshot(r['snapshot_json'] as String),
            r['note'] as String,
          ),
        )
        .toList(growable: false);
  }

  // -- النقاط الذهبية --------------------------------------------------------

  @override
  Future<void> saveGolden(GoldenCard card) async {
    final db = await _database();
    await db.transaction((txn) async {
      await txn.insert(
        'golden',
        {
          'question_key': card.questionKey,
          'branch': card.branch.id,
          'subject_name': card.subjectName,
          'lesson_name': card.lessonName,
          'title': card.title,
          'body': card.body,
          'created_at': card.createdAt.millisecondsSinceEpoch,
          'derived': card.derived ? 1 : 0,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await _addOp(txn, 'golden_saved', card.questionKey, {
        'questionKey': card.questionKey,
        'branch': card.branch.id,
        'subjectName': card.subjectName,
        'lessonName': card.lessonName,
        'title': card.title,
        'body': card.body,
        'createdAt': card.createdAt.millisecondsSinceEpoch,
        'derived': card.derived,
      });
    });
  }

  @override
  Future<void> deleteGolden(String questionKey) async {
    final db = await _database();
    await db.transaction((txn) async {
      await txn.delete(
        'golden',
        where: 'question_key = ?',
        whereArgs: [questionKey],
      );
      await _addOp(txn, 'golden_deleted', questionKey, {
        'questionKey': questionKey,
      });
    });
  }

  @override
  Future<List<GoldenCard>> savedGolden(Branch branch) async {
    final db = await _database();
    final rows = await db.query(
      'golden',
      where: 'branch = ?',
      whereArgs: [branch.id],
      orderBy: 'created_at DESC',
    );
    return rows.map(_goldenFromRow).toList(growable: false);
  }

  GoldenCard _goldenFromRow(Map<String, Object?> row) => GoldenCard(
        questionKey: row['question_key'] as String,
        branch: Branch.fromId(row['branch'] as String),
        subjectName: row['subject_name'] as String,
        lessonName: row['lesson_name'] as String,
        title: row['title'] as String,
        body: row['body'] as String,
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
        derived: (row['derived'] as int) == 1,
      );

  // -- الامتحانات ------------------------------------------------------------

  @override
  Future<int> saveAttempt(ExamAttempt attempt) async {
    final db = await _database();
    return db.transaction((txn) async {
      final id = await txn.insert('attempts', {
        'branch': attempt.branch.id,
        'category_id': attempt.categoryId,
        'title': attempt.title,
        'total': attempt.total,
        'correct': attempt.correct,
        'started_at': attempt.startedAt.millisecondsSinceEpoch,
        'finished_at': attempt.finishedAt.millisecondsSinceEpoch,
        'duration_seconds': attempt.durationSeconds,
        'answers_json': jsonEncode(attempt.answers),
      });
      await _addOp(txn, 'attempt_saved', '$id', {
        'attemptId': id,
        'branch': attempt.branch.id,
        'categoryId': attempt.categoryId,
        'title': attempt.title,
        'total': attempt.total,
        'correct': attempt.correct,
        'startedAt': attempt.startedAt.millisecondsSinceEpoch,
        'finishedAt': attempt.finishedAt.millisecondsSinceEpoch,
        'durationSeconds': attempt.durationSeconds,
        'answers': attempt.answers,
      });
      return id;
    });
  }

  @override
  Future<List<ExamAttempt>> attempts(Branch branch, {int limit = 50}) async {
    final db = await _database();
    final rows = await db.query(
      'attempts',
      where: 'branch = ?',
      whereArgs: [branch.id],
      orderBy: 'finished_at DESC, id DESC',
      limit: limit,
    );
    return rows.map(_attemptFromRow).toList(growable: false);
  }

  @override
  Future<ExamAttempt?> attemptById(int id) async {
    final db = await _database();
    final rows = await db.query(
      'attempts',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : _attemptFromRow(rows.first);
  }

  ExamAttempt _attemptFromRow(Map<String, Object?> row) {
    final rawAnswers = jsonDecode(row['answers_json'] as String);
    final answers = <String, int>{};
    if (rawAnswers is Map) {
      for (final entry in rawAnswers.entries) {
        answers['${entry.key}'] = (entry.value as num).toInt();
      }
    }
    return ExamAttempt(
      id: row['id'] as int,
      branch: Branch.fromId(row['branch'] as String),
      categoryId: row['category_id'] as int,
      title: row['title'] as String,
      total: row['total'] as int,
      correct: row['correct'] as int,
      startedAt: DateTime.fromMillisecondsSinceEpoch(row['started_at'] as int),
      finishedAt:
          DateTime.fromMillisecondsSinceEpoch(row['finished_at'] as int),
      durationSeconds: row['duration_seconds'] as int,
      answers: answers,
    );
  }

  // -- إحصاءات وعمليات معلّقة ------------------------------------------------

  @override
  Future<StudyStats> stats(Branch branch) async {
    final db = await _database();
    final rows = await db.rawQuery(
      'SELECT '
      '(SELECT COUNT(*) FROM progress WHERE branch = ?) AS answered, '
      '(SELECT COUNT(*) FROM progress WHERE branch = ? AND correct = 1) AS correct, '
      '(SELECT COUNT(*) FROM progress WHERE branch = ? AND correct = 0) AS wrong, '
      '(SELECT COUNT(*) FROM favorites WHERE branch = ?) AS favorites, '
      '(SELECT COUNT(*) FROM notes WHERE branch = ?) AS notes, '
      '(SELECT COUNT(*) FROM attempts WHERE branch = ?) AS exams, '
      '(SELECT MAX(CAST(correct AS REAL) / total) FROM attempts '
      ' WHERE branch = ? AND total > 0) AS best',
      List.filled(7, branch.id),
    );
    final row = rows.first;
    int count(String name) => (row[name] as int?) ?? 0;
    return StudyStats(
      answered: count('answered'),
      correct: count('correct'),
      wrong: count('wrong'),
      favorites: count('favorites'),
      notes: count('notes'),
      exams: count('exams'),
      bestExamPercent: (row['best'] as num?)?.toDouble() ?? 0,
    );
  }

  @override
  Future<int> pendingOpsCount() async {
    final db = await _database();
    final rows = await db.rawQuery('SELECT COUNT(*) AS c FROM pending_ops');
    return (rows.first['c'] as int?) ?? 0;
  }
}

/// تنفيذ ذاكرة بنفس واجهة [UserStore] لمعاينة الويب فقط.
///
/// صراحةً: sqflite لا يعمل على الويب، وهذا البديل لا يحفظ شيئًا بعد
/// إغلاق الصفحة. على المنصات الأصلية يُستخدم [SqliteUserStore] دائمًا.
class MemoryUserStore implements UserStore {
  final Map<String, String> _settings = {};
  final Map<String, Map<String, dynamic>> _sessions = {};
  final Map<String, _MemoryProgress> _progress = {};
  final Map<String, (QuestionItem, int)> _favorites = {};
  final Map<String, (QuestionItem, String, int)> _notes = {};
  final Map<String, GoldenCard> _golden = {};
  final List<ExamAttempt> _attempts = [];
  int _nextAttemptId = 1;
  int _pendingOps = 0;

  @override
  Future<void> init() async {}

  @override
  Future<String?> getSetting(String key) async => _settings[key];

  @override
  Future<void> setSetting(String key, String value) async {
    _settings[key] = value;
    _pendingOps++;
  }

  @override
  Future<Map<String, dynamic>?> getSession(String key) async => _sessions[key];

  @override
  Future<void> setSession(String key, Map<String, dynamic> value) async {
    _sessions[key] = value;
  }

  @override
  Future<void> clearSession(String key) async {
    _sessions.remove(key);
  }

  @override
  Future<void> recordAnswer(QuestionItem q, {required bool correct}) async {
    final previous = _progress[q.key];
    _progress[q.key] = _MemoryProgress(
      question: q,
      correct: correct,
      times: (previous?.times ?? 0) + 1,
      answeredAt: _nowMs(),
    );
    _pendingOps++;
  }

  @override
  Future<Set<String>> answeredKeys(Branch branch) async => _progress.values
      .where((e) => e.question.branch == branch)
      .map((e) => e.question.key)
      .toSet();

  @override
  Future<List<QuestionItem>> wrongQuestions(Branch branch) async {
    final wrong = _progress.values
        .where((e) => e.question.branch == branch && !e.correct)
        .toList()
      ..sort((a, b) => b.answeredAt.compareTo(a.answeredAt));
    return wrong.map((e) => e.question).toList(growable: false);
  }

  @override
  Future<int> answeredCountInCategory(Branch branch, int categoryId) async =>
      _progress.values
          .where(
            (e) =>
                e.question.branch == branch &&
                e.question.categoryId == categoryId,
          )
          .length;

  @override
  Future<bool> isFavorite(String questionKey) async =>
      _favorites.containsKey(questionKey);

  @override
  Future<void> toggleFavorite(QuestionItem q) async {
    if (_favorites.remove(q.key) == null) {
      _favorites[q.key] = (q, _nowMs());
    }
    _pendingOps++;
  }

  @override
  Future<List<QuestionItem>> favorites(Branch branch) async {
    final entries = _favorites.values
        .where((e) => e.$1.branch == branch)
        .toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));
    return entries.map((e) => e.$1).toList(growable: false);
  }

  @override
  Future<String?> noteFor(String questionKey) async => _notes[questionKey]?.$2;

  @override
  Future<void> saveNote(QuestionItem q, String note) async {
    final trimmed = note.trim();
    if (trimmed.isEmpty) {
      _notes.remove(q.key);
    } else {
      _notes[q.key] = (q, trimmed, _nowMs());
    }
    _pendingOps++;
  }

  @override
  Future<List<(QuestionItem, String)>> notes(Branch branch) async {
    final entries = _notes.values.where((e) => e.$1.branch == branch).toList()
      ..sort((a, b) => b.$3.compareTo(a.$3));
    return entries.map((e) => (e.$1, e.$2)).toList(growable: false);
  }

  @override
  Future<void> saveGolden(GoldenCard card) async {
    _golden[card.questionKey] = card;
    _pendingOps++;
  }

  @override
  Future<void> deleteGolden(String questionKey) async {
    _golden.remove(questionKey);
    _pendingOps++;
  }

  @override
  Future<List<GoldenCard>> savedGolden(Branch branch) async {
    final cards = _golden.values.where((c) => c.branch == branch).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return cards;
  }

  @override
  Future<int> saveAttempt(ExamAttempt attempt) async {
    final id = _nextAttemptId++;
    _attempts.add(
      ExamAttempt(
        id: id,
        branch: attempt.branch,
        categoryId: attempt.categoryId,
        title: attempt.title,
        total: attempt.total,
        correct: attempt.correct,
        startedAt: attempt.startedAt,
        finishedAt: attempt.finishedAt,
        durationSeconds: attempt.durationSeconds,
        answers: attempt.answers,
      ),
    );
    _pendingOps++;
    return id;
  }

  @override
  Future<List<ExamAttempt>> attempts(Branch branch, {int limit = 50}) async {
    final list = _attempts.where((a) => a.branch == branch).toList()
      ..sort((a, b) => b.finishedAt.compareTo(a.finishedAt));
    return list.take(limit).toList(growable: false);
  }

  @override
  Future<ExamAttempt?> attemptById(int id) async {
    for (final attempt in _attempts) {
      if (attempt.id == id) return attempt;
    }
    return null;
  }

  @override
  Future<StudyStats> stats(Branch branch) async {
    final progress =
        _progress.values.where((e) => e.question.branch == branch).toList();
    final exams = _attempts.where((a) => a.branch == branch).toList();
    var best = 0.0;
    for (final exam in exams) {
      if (exam.percent > best) best = exam.percent;
    }
    return StudyStats(
      answered: progress.length,
      correct: progress.where((e) => e.correct).length,
      wrong: progress.where((e) => !e.correct).length,
      favorites: _favorites.values.where((e) => e.$1.branch == branch).length,
      notes: _notes.values.where((e) => e.$1.branch == branch).length,
      exams: exams.length,
      bestExamPercent: best,
    );
  }

  @override
  Future<int> pendingOpsCount() async => _pendingOps;
}

class _MemoryProgress {
  const _MemoryProgress({
    required this.question,
    required this.correct,
    required this.times,
    required this.answeredAt,
  });

  final QuestionItem question;
  final bool correct;
  final int times;
  final int answeredAt;
}
