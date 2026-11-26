import 'package:flutter/material.dart' show ThemeMode;
import 'package:sqlite3/sqlite3.dart' show Row;

import '../../models/study_data.dart';
import 'app_database.dart';

/// Ուսումնական պլանի աղյուսակների հասանելիություն (SQL)։
///
/// Յուրաքանչյուր փոփոխություն գրվում է առանձին տողով՝ `upsert*` / `delete*`,
/// իսկ [replaceAll]-ը օգտագործվում է միայն սկզբնական լցման և տեղափոխման համար։
class StudyDao {
  const StudyDao(this._db);

  static const _savedKey = 'study.saved';
  static const _themeKey = 'study.themeMode';

  final AppDatabase _db;

  /// `true`, եթե պլանի տվյալները գոնե մեկ անգամ պահվել են։
  bool get hasData => _db.getFlag(_savedKey);

  // ----------------------------- Ընթերցում -----------------------------

  StudyData readAll() {
    final themeName = _db.getMeta(_themeKey);
    return StudyData(
      subjects: _rows('study_subjects', 'position, rowid', _subject),
      lessons: _rows('study_lessons', 'rowid', _lesson),
      notes: _rows('study_notes', 'rowid', _note),
      resources: _rows('study_resources', 'rowid', _resource),
      homework: _rows('study_homework', 'rowid', _homework),
      exams: _rows('study_exams', 'rowid', _exam),
      grades: _rows('study_grades', 'rowid', _grade),
      themeMode: ThemeMode.values.firstWhere(
        (mode) => mode.name == themeName,
        orElse: () => ThemeMode.system,
      ),
    );
  }

  List<T> _rows<T>(String table, String order, T Function(Row row) map) =>
      [for (final row in _db.select('SELECT * FROM $table ORDER BY $order')) map(row)];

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
      'INSERT INTO study_subjects(id, name, teacher, room, color, credits, position) '
      'VALUES (?, ?, ?, ?, ?, ?, ?) '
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
      [s.id, s.name, s.teacher, s.room, s.colorValue, s.credits, position];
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

  void saveThemeMode(ThemeMode mode) => _db.transaction(() {
    _db.setMeta(_themeKey, mode.name);
    _markSaved();
  });

  void upsertSubject(Subject subject) => _db.transaction(() {
    final position = _db
        .select('SELECT COALESCE(MAX(position) + 1, 0) AS p FROM study_subjects')
        .first['p'] as int;
    _db.execute(_insertSubject, _subjectArgs(subject, position));
    _markSaved();
  });

  /// Առարկայի հետ ջնջվում են նաև նրա դասերը, նշումները, աշխատանքները և այլն (FK cascade)։
  void deleteSubject(String id) => _db.transaction(() {
    _db.execute('DELETE FROM study_subjects WHERE id = ?', [id]);
    _markSaved();
  });

  void upsertLesson(Lesson lesson) => _write(_insertLesson, _lessonArgs(lesson));
  void deleteLesson(String id) => _delete('study_lessons', id);

  void upsertNote(StudyNote note) => _write(_insertNote, _noteArgs(note));
  void deleteNote(String id) => _delete('study_notes', id);

  void upsertResource(StudyResource resource) =>
      _write(_insertResource, _resourceArgs(resource));
  void deleteResource(String id) => _delete('study_resources', id);

  void upsertHomework(HomeworkItem item) => _write(_insertHomework, _homeworkArgs(item));
  void deleteHomework(String id) => _delete('study_homework', id);

  void upsertExam(ExamItem item) => _write(_insertExam, _examArgs(item));
  void deleteExam(String id) => _delete('study_exams', id);

  void upsertGrade(GradeItem item) => _write(_insertGrade, _gradeArgs(item));
  void deleteGrade(String id) => _delete('study_grades', id);

  void _write(String sql, List<Object?> args) => _db.transaction(() {
    _db.execute(sql, args);
    _markSaved();
  });

  void _delete(String table, String id) => _db.transaction(() {
    _db.execute('DELETE FROM $table WHERE id = ?', [id]);
    _markSaved();
  });

  /// Փոխարինում է ամբողջ պլանը մեկ տրանզակցիայով (սկզբնական լցում, տեղափոխում)։
  void replaceAll(StudyData data) => _db.transaction(() {
    // Առարկաների ջնջումը կասկադով մաքրում է մնացած աղյուսակները։
    _db.execute('DELETE FROM study_subjects');

    var position = 0;
    _db.prepared(_insertSubject, (st) {
      for (final s in data.subjects) {
        st.execute(_subjectArgs(s, position++));
      }
    });
    final known = {for (final s in data.subjects) s.id};
    // Առանց առարկայի տողերը բազայում տեղ չունեն (FK)։
    _db.prepared(_insertLesson, (st) {
      for (final l in data.lessons) {
        if (known.contains(l.subjectId)) st.execute(_lessonArgs(l));
      }
    });
    _db.prepared(_insertNote, (st) {
      for (final n in data.notes) {
        if (known.contains(n.subjectId)) st.execute(_noteArgs(n));
      }
    });
    _db.prepared(_insertResource, (st) {
      for (final r in data.resources) {
        if (known.contains(r.subjectId)) st.execute(_resourceArgs(r));
      }
    });
    _db.prepared(_insertHomework, (st) {
      for (final h in data.homework) {
        if (known.contains(h.subjectId)) st.execute(_homeworkArgs(h));
      }
    });
    _db.prepared(_insertExam, (st) {
      for (final e in data.exams) {
        if (known.contains(e.subjectId)) st.execute(_examArgs(e));
      }
    });
    _db.prepared(_insertGrade, (st) {
      for (final g in data.grades) {
        if (known.contains(g.subjectId)) st.execute(_gradeArgs(g));
      }
    });
    _db.setMeta(_themeKey, data.themeMode.name);
    _markSaved();
  });
}
