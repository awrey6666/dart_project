import 'package:flutter/material.dart' show ThemeMode;
import 'package:sqlite3/sqlite3.dart' show Row;

import '../../models/study_data.dart';
import 'app_database.dart';
import 'storage_exception.dart';

/// Ուսումնական պլանի աղյուսակների հասանելիություն (SQL)։
///
/// Պլանը պատկանում է մեկ հաշվի ([ownerId])։ Առարկան ունի `owner_id`, իսկ դասերը,
/// աշխատանքները, գնահատականները և այլն պատկանում են առարկային, ուստի բոլոր
/// հարցումները սահմանափակվում են այդ սեփականատիրոջ առարկաներով։ Ուրիշի տողը
/// կարդալ, փոխել կամ ջնջել հնարավոր չէ։
///
/// Յուրաքանչյուր փոփոխություն գրվում է առանձին տողով՝ `upsert*` / `delete*`,
/// իսկ [replaceAll]-ը օգտագործվում է միայն սկզբնական լցման և տեղափոխման համար։
class StudyDao {
  const StudyDao(this._db, [this.ownerId]);

  static const _savedKey = 'study.saved';
  static const _themeKey = 'study.themeMode';
  static const _notOwned = 'Այս տվյալը ձեր պլանում չէ։';

  final AppDatabase _db;

  /// Պլանի տերը (`accounts.id`)։ `null`՝ դեռ ոչ մեկին չպատկանող (հին) տողեր։
  final String? ownerId;

  /// `true`, եթե պլանի տվյալները գոնե մեկ անգամ պահվել են այս սարքում։
  bool get hasData => _db.getFlag(_savedKey);

  ThemeMode get themeMode {
    final themeName = _db.getMeta(_themeKey);
    return ThemeMode.values.firstWhere(
      (mode) => mode.name == themeName,
      orElse: () => ThemeMode.system,
    );
  }

  // ----------------------------- Ընթերցում -----------------------------

  StudyData readAll() {
    return StudyData(
      subjects: [
        for (final row in _db.select(
          'SELECT * FROM study_subjects WHERE owner_id IS ? ORDER BY position, rowid',
          [ownerId],
        ))
          _subject(row),
      ],
      lessons: _rows('study_lessons', _lesson),
      notes: _rows('study_notes', _note),
      resources: _rows('study_resources', _resource),
      homework: _rows('study_homework', _homework),
      exams: _rows('study_exams', _exam),
      grades: _rows('study_grades', _grade),
      themeMode: themeMode,
    );
  }

  /// Մեկ հարցում աղյուսակի համար (առանց N+1)՝ միայն տիրոջ առարկաների տողերը։
  List<T> _rows<T>(String table, T Function(Row row) map) => [
    for (final row in _db.select(
      'SELECT t.* FROM $table t JOIN study_subjects s ON s.id = t.subject_id '
      'WHERE s.owner_id IS ? ORDER BY t.rowid',
      [ownerId],
    ))
      map(row),
  ];

  static DateTime _date(Object? value) => DateTime.parse(value as String);

  static Subject _subject(Row r) => Subject(
    id: r['id'] as String,
    name: r['name'] as String,
    teacher: r['teacher'] as String,
    room: r['room'] as String,
    colorValue: r['color'] as int,
    credits: (r['credits'] as num).toDouble(),
  );

  static Lesson _lesson(Row r) => Lesson(
    id: r['id'] as String,
    subjectId: r['subject_id'] as String,
    title: r['title'] as String,
    date: _date(r['date']),
    summary: r['summary'] as String,
  );

  static StudyNote _note(Row r) => StudyNote(
    id: r['id'] as String,
    subjectId: r['subject_id'] as String,
    title: r['title'] as String,
    body: r['body'] as String,
  );

  static StudyResource _resource(Row r) => StudyResource(
    id: r['id'] as String,
    subjectId: r['subject_id'] as String,
    title: r['title'] as String,
    detail: r['detail'] as String,
  );

  static HomeworkItem _homework(Row r) => HomeworkItem(
    id: r['id'] as String,
    subjectId: r['subject_id'] as String,
    title: r['title'] as String,
    notes: r['notes'] as String,
    due: _date(r['due']),
    priority: TaskPriority.values.firstWhere(
      (p) => p.name == r['priority'],
      orElse: () => TaskPriority.medium,
    ),
    status: TaskStatus.values.firstWhere(
      (s) => s.name == r['status'],
      orElse: () => TaskStatus.todo,
    ),
  );

  static ExamItem _exam(Row r) => ExamItem(
    id: r['id'] as String,
    subjectId: r['subject_id'] as String,
    title: r['title'] as String,
    when: _date(r['when_at']),
    location: r['location'] as String,
    notes: r['notes'] as String,
  );

  static GradeItem _grade(Row r) => GradeItem(
    id: r['id'] as String,
    subjectId: r['subject_id'] as String,
    title: r['title'] as String,
    score: (r['score'] as num).toDouble(),
    maxScore: (r['max_score'] as num).toDouble(),
    weight: (r['weight'] as num).toDouble(),
    date: _date(r['date']),
  );

  // ----------------------------- Գրառում -----------------------------

  static const _insertSubject =
      'INSERT INTO study_subjects(id, name, teacher, room, color, credits, position, owner_id) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET name = excluded.name, teacher = excluded.teacher, '
      'room = excluded.room, color = excluded.color, credits = excluded.credits';
  static const _insertLesson =
      'INSERT INTO study_lessons(id, subject_id, title, date, summary) '
      'VALUES (?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET subject_id = excluded.subject_id, '
      'title = excluded.title, date = excluded.date, summary = excluded.summary';
  static const _insertNote =
      'INSERT INTO study_notes(id, subject_id, title, body) VALUES (?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET subject_id = excluded.subject_id, '
      'title = excluded.title, body = excluded.body';
  static const _insertResource =
      'INSERT INTO study_resources(id, subject_id, title, detail) VALUES (?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET subject_id = excluded.subject_id, '
      'title = excluded.title, detail = excluded.detail';
  static const _insertHomework =
      'INSERT INTO study_homework(id, subject_id, title, notes, due, priority, status) '
      'VALUES (?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET subject_id = excluded.subject_id, '
      'title = excluded.title, notes = excluded.notes, due = excluded.due, '
      'priority = excluded.priority, status = excluded.status';
  static const _insertExam =
      'INSERT INTO study_exams(id, subject_id, title, when_at, location, notes) '
      'VALUES (?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET subject_id = excluded.subject_id, '
      'title = excluded.title, when_at = excluded.when_at, '
      'location = excluded.location, notes = excluded.notes';
  static const _insertGrade =
      'INSERT INTO study_grades(id, subject_id, title, score, max_score, weight, date) '
      'VALUES (?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET subject_id = excluded.subject_id, '
      'title = excluded.title, score = excluded.score, max_score = excluded.max_score, '
      'weight = excluded.weight, date = excluded.date';

  List<Object?> _subjectArgs(Subject s, int position) =>
      [s.id, s.name, s.teacher, s.room, s.colorValue, s.credits, position, ownerId];
  List<Object?> _lessonArgs(Lesson l) =>
      [l.id, l.subjectId, l.title, l.date.toIso8601String(), l.summary];
  List<Object?> _noteArgs(StudyNote n) => [n.id, n.subjectId, n.title, n.body];
  List<Object?> _resourceArgs(StudyResource r) => [r.id, r.subjectId, r.title, r.detail];
  List<Object?> _homeworkArgs(HomeworkItem h) => [
    h.id, h.subjectId, h.title, h.notes, h.due.toIso8601String(),
    h.priority.name, h.status.name,
  ];
  List<Object?> _examArgs(ExamItem e) =>
      [e.id, e.subjectId, e.title, e.when.toIso8601String(), e.location, e.notes];
  List<Object?> _gradeArgs(GradeItem g) =>
      [g.id, g.subjectId, g.title, g.score, g.maxScore, g.weight, g.date.toIso8601String()];

  void _markSaved() => _db.setFlag(_savedKey, true);

  /// Առարկան կա և պատկանում է ուրիշին։
  bool _foreignSubject(String subjectId) => _db.select(
    'SELECT 1 FROM study_subjects WHERE id = ? AND owner_id IS NOT ?',
    [subjectId, ownerId],
  ).isNotEmpty;

  /// Ենթատողը (դաս, աշխատանք...) կա և պատկանում է ուրիշի առարկային։
  bool _foreignRow(String table, String id) => _db.select(
    'SELECT 1 FROM $table t JOIN study_subjects s ON s.id = t.subject_id '
    'WHERE t.id = ? AND s.owner_id IS NOT ?',
    [id, ownerId],
  ).isNotEmpty;

  void saveThemeMode(ThemeMode mode) => _db.transaction(() {
    _db.setMeta(_themeKey, mode.name);
    _markSaved();
  });

  void upsertSubject(Subject subject) => _db.transaction(() {
    if (_foreignSubject(subject.id)) throw const StorageException(_notOwned);
    final position = _db.select(
      'SELECT COALESCE(MAX(position) + 1, 0) AS p FROM study_subjects WHERE owner_id IS ?',
      [ownerId],
    ).first['p'] as int;
    _db.execute(_insertSubject, _subjectArgs(subject, position));
    _markSaved();
  });

  /// Առարկայի հետ ջնջվում են նաև նրա դասերը, նշումները, աշխատանքները և այլն (FK cascade)։
  void deleteSubject(String id) => _db.transaction(() {
    _db.execute('DELETE FROM study_subjects WHERE id = ? AND owner_id IS ?', [id, ownerId]);
    _markSaved();
  });

  void upsertLesson(Lesson lesson) =>
      _write('study_lessons', lesson.id, lesson.subjectId, _insertLesson, _lessonArgs(lesson));
  void deleteLesson(String id) => _delete('study_lessons', id);

  void upsertNote(StudyNote note) =>
      _write('study_notes', note.id, note.subjectId, _insertNote, _noteArgs(note));
  void deleteNote(String id) => _delete('study_notes', id);

  void upsertResource(StudyResource resource) => _write(
    'study_resources', resource.id, resource.subjectId, _insertResource, _resourceArgs(resource),
  );
  void deleteResource(String id) => _delete('study_resources', id);

  void upsertHomework(HomeworkItem item) =>
      _write('study_homework', item.id, item.subjectId, _insertHomework, _homeworkArgs(item));
  void deleteHomework(String id) => _delete('study_homework', id);

  void upsertExam(ExamItem item) =>
      _write('study_exams', item.id, item.subjectId, _insertExam, _examArgs(item));
  void deleteExam(String id) => _delete('study_exams', id);

  void upsertGrade(GradeItem item) =>
      _write('study_grades', item.id, item.subjectId, _insertGrade, _gradeArgs(item));
  void deleteGrade(String id) => _delete('study_grades', id);

  void _write(String table, String id, String subjectId, String sql, List<Object?> args) =>
      _db.transaction(() {
        if (_foreignSubject(subjectId) || _foreignRow(table, id)) {
          throw const StorageException(_notOwned);
        }
        _db.execute(sql, args);
        _markSaved();
      });

  void _delete(String table, String id) => _db.transaction(() {
    _db.execute(
      'DELETE FROM $table WHERE id = ? AND subject_id IN '
      '(SELECT id FROM study_subjects WHERE owner_id IS ?)',
      [id, ownerId],
    );
    _markSaved();
  });

  /// Փոխարինում է տիրոջ ամբողջ պլանը մեկ տրանզակցիայով (սկզբնական լցում, տեղափոխում)։
  /// Ուրիշների պլանները չեն փոխվում։
  void replaceAll(StudyData data) => _db.transaction(() {
    // Առարկաների ջնջումը կասկադով մաքրում է մնացած աղյուսակները։
    _db.execute('DELETE FROM study_subjects WHERE owner_id IS ?', [ownerId]);
    final known = <String>{};
    for (final s in data.subjects) {
      if (!_foreignSubject(s.id)) known.add(s.id);
    }

    var position = 0;
    _db.prepared(_insertSubject, (st) {
      for (final s in data.subjects) {
        if (known.contains(s.id)) st.execute(_subjectArgs(s, position++));
      }
    });
    // Առանց (իր) առարկայի տողերը բազայում տեղ չունեն (FK), իսկ ուրիշի տողի
    // id-ով տողը չի գրվում նրա վրայից։
    void insert<T>(String table, String sql, List<T> items, List<Object?> Function(T) args) {
      _db.prepared(sql, (st) {
        for (final item in items) {
          final values = args(item);
          final id = values[0] as String;
          final subjectId = values[1] as String;
          if (known.contains(subjectId) && !_foreignRow(table, id)) st.execute(values);
        }
      });
    }

    insert('study_lessons', _insertLesson, data.lessons, _lessonArgs);
    insert('study_notes', _insertNote, data.notes, _noteArgs);
    insert('study_resources', _insertResource, data.resources, _resourceArgs);
    insert('study_homework', _insertHomework, data.homework, _homeworkArgs);
    insert('study_exams', _insertExam, data.exams, _examArgs);
    insert('study_grades', _insertGrade, data.grades, _gradeArgs);
    _db.setMeta(_themeKey, data.themeMode.name);
    _markSaved();
  });

  static const _pendingClaimKey = 'study.pendingClaim';

  /// Հին JSON-ից ներմուծված պլանը, որը ներմուծման պահին տեր չուներ, սպասում է
  /// առաջին ստեղծվող հաշվին ([claimPending])։
  static void markPendingClaim(AppDatabase db) => db.setFlag(_pendingClaimKey, true);

  /// Եթե կա սպասող հին պլան, տալիս է այն [owner]-ին (մեկ անգամ)։
  static void claimPending(AppDatabase db, String owner) {
    if (!db.getFlag(_pendingClaimKey)) return;
    db.execute('UPDATE study_subjects SET owner_id = ? WHERE owner_id IS NULL', [owner]);
    db.setMeta(_pendingClaimKey, null);
  }
}
