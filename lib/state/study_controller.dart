import 'package:flutter/material.dart';

import '../data/db/storage_exception.dart';
import '../data/study_repository.dart';
import '../logic/academics.dart';
import '../models/study_data.dart';
import '../util/format.dart';

class StudyController extends ChangeNotifier {
  StudyController(this._repository);

  final StudyRepository _repository;

  var _subjects = <Subject>[];
  var _lessons = <Lesson>[];
  var _notes = <StudyNote>[];
  var _resources = <StudyResource>[];
  var _homework = <HomeworkItem>[];
  var _exams = <ExamItem>[];
  var _grades = <GradeItem>[];
  ThemeMode themeMode = ThemeMode.system;

  /// Ում պլանն է բեռնված (մուտք գործած սովորողը)։ `null`՝ ոչ ոքինը։
  String? get userId => _userId;
  String? _userId;

  /// `true`՝ քանի դեռ պլանը բեռնվում է բազայից։
  bool get loading => _loading;
  var _loading = false;

  /// Վերջին բեռնման սխալը (`null`՝ սխալ չկա)։
  String? get loadError => _loadError;
  String? _loadError;

  /// Զուգահեռ բեռնումներից հաշվի է առնվում միայն վերջինը։
  var _loadGeneration = 0;

  List<Subject> get subjects {
    final copy = [..._subjects];
    copy.sort((a, b) => a.name.compareTo(b.name));
    return copy;
  }

  List<Lesson> get lessons {
    final copy = [..._lessons];
    copy.sort((a, b) => b.date.compareTo(a.date));
    return copy;
  }

  List<StudyNote> get notes {
    final copy = [..._notes];
    copy.sort((a, b) => a.title.compareTo(b.title));
    return copy;
  }

  List<StudyResource> get resources {
    final copy = [..._resources];
    copy.sort((a, b) => a.title.compareTo(b.title));
    return copy;
  }

  List<HomeworkItem> get homework {
    final copy = [..._homework];
    copy.sort((a, b) {
      if (a.done != b.done) return a.done ? 1 : -1;
      final byDue = a.due.compareTo(b.due);
      if (byDue != 0) return byDue;
      return b.priority.index.compareTo(a.priority.index);
    });
    return copy;
  }

  List<ExamItem> get exams {
    final copy = [..._exams];
    copy.sort((a, b) => a.when.compareTo(b.when));
    return copy;
  }

  List<GradeItem> get grades {
    final copy = [..._grades];
    copy.sort((a, b) => b.date.compareTo(a.date));
    return copy;
  }

  Subject? subjectById(String id) {
    for (final subject in _subjects) {
      if (subject.id == id) return subject;
    }
    return null;
  }

  List<Lesson> lessonsFor(String subjectId) =>
      lessons.where((item) => item.subjectId == subjectId).toList();

  List<Lesson> lessonsOn(DateTime date) =>
      lessons.where((item) => sameDay(item.date, date)).toList();

  List<StudyNote> notesFor(String subjectId) =>
      notes.where((item) => item.subjectId == subjectId).toList();

  List<StudyResource> resourcesFor(String subjectId) =>
      resources.where((item) => item.subjectId == subjectId).toList();

  List<HomeworkItem> homeworkFor(String subjectId) =>
      homework.where((item) => item.subjectId == subjectId).toList();

  List<HomeworkItem> homeworkOn(DateTime date) =>
      homework.where((item) => sameDay(item.due, date)).toList();

  List<ExamItem> examsFor(String subjectId) =>
      exams.where((item) => item.subjectId == subjectId).toList();

  List<ExamItem> examsOn(DateTime date) =>
      exams.where((item) => sameDay(item.when, date)).toList();

  List<GradeItem> gradesFor(String subjectId) =>
      grades.where((item) => item.subjectId == subjectId).toList();

  List<HomeworkItem> get openHomework =>
      homework.where((item) => !item.done).toList();

  List<ExamItem> get upcomingExams =>
      exams.where((exam) => !exam.when.isBefore(DateTime.now())).toList();

  double? get overallAverage => Academics.overallAverage(_subjects, _grades);

  double? averageFor(String subjectId) {
    return Academics.weightedAverage(
      _grades.where((grade) => grade.subjectId == subjectId).toList(),
    );
  }

  /// Բեռնում է ընդհանուր կարգավորումները (թեման)։ Պլանը բեռնվում է մուտքից
  /// հետո՝ [switchUser]-ով։ Նոր սովորողի պլանը դատարկ է. օրինակելի կամ
  /// արհեստական տվյալներ չեն ավելացվում։
  Future<void> init() async {
    themeMode = await _repository.loadThemeMode();
    notifyListeners();
  }

  /// Փոխում է պլանի տիրոջը (մուտք / ելք / այլ սովորող)։
  Future<void> switchUser(String? userId) async {
    if (userId == _userId && _loadError == null) return;
    _userId = userId;
    _repository.ownerId = userId;
    _apply(StudyData.empty(themeMode: themeMode));
    if (userId == null) {
      _loadGeneration++;
      _loading = false;
      _loadError = null;
      notifyListeners();
      return;
    }
    await reload();
  }

  /// Նորից կարդում է ընթացիկ սովորողի պլանը բազայից։
  Future<void> reload() async {
    final userId = _userId;
    if (userId == null) return;
    final generation = ++_loadGeneration;
    _loading = true;
    _loadError = null;
    notifyListeners();
    try {
      final data = await _repository.loadFor(userId);
      if (generation != _loadGeneration) return;
      _apply(StudyData(
        subjects: data.subjects,
        lessons: data.lessons,
        notes: data.notes,
        resources: data.resources,
        homework: data.homework,
        exams: data.exams,
        grades: data.grades,
        themeMode: themeMode,
      ));
    } catch (e) {
      if (generation != _loadGeneration) return;
      _loadError = e is StorageException ? e.message : 'Չհաջողվեց բեռնել ուսումնական պլանը։';
    }
    _loading = false;
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    notifyListeners();
    await _persist(() => _repository.saveThemeMode(mode));
  }

  Future<String?> saveSubject(Subject subject) async {
    final name = subject.name.trim();
    if (name.isEmpty) return 'Գրեք առարկայի անունը։';
    final next = subject.copyWith(name: name);
    return _upsert(_subjects, next, (item) => item.id, () => _repository.upsertSubject(next));
  }

  Future<String?> deleteSubject(String id) async {
    _subjects.removeWhere((item) => item.id == id);
    _lessons.removeWhere((item) => item.subjectId == id);
    _notes.removeWhere((item) => item.subjectId == id);
    _resources.removeWhere((item) => item.subjectId == id);
    _homework.removeWhere((item) => item.subjectId == id);
    _exams.removeWhere((item) => item.subjectId == id);
    _grades.removeWhere((item) => item.subjectId == id);
    notifyListeners();
    // Բազայում կապված տողերը ջնջվում են կասկադով։
    return _persist(() => _repository.deleteSubject(id));
  }

  Future<String?> saveLesson(Lesson lesson) async {
    if (lesson.title.trim().isEmpty) return 'Գրեք դասի թեման։';
    if (subjectById(lesson.subjectId) == null) return 'Ընտրեք առարկա։';
    return _upsert(_lessons, lesson, (item) => item.id, () => _repository.upsertLesson(lesson));
  }

  Future<String?> deleteLesson(String id) =>
      _remove(_lessons, id, (item) => item.id, () => _repository.deleteLesson(id));

  Future<String?> saveNote(StudyNote note) async {
    if (note.title.trim().isEmpty) return 'Գրեք նշման վերնագիրը։';
    if (subjectById(note.subjectId) == null) return 'Ընտրեք առարկա։';
    return _upsert(_notes, note, (item) => item.id, () => _repository.upsertNote(note));
  }

  Future<String?> deleteNote(String id) =>
      _remove(_notes, id, (item) => item.id, () => _repository.deleteNote(id));

  Future<String?> saveResource(StudyResource resource) async {
    if (resource.title.trim().isEmpty) return 'Գրեք աղբյուրի անունը։';
    if (resource.detail.trim().isEmpty) return 'Գրեք հղում կամ կարճ բացատրություն։';
    if (subjectById(resource.subjectId) == null) return 'Ընտրեք առարկա։';
    return _upsert(
      _resources,
      resource,
      (item) => item.id,
      () => _repository.upsertResource(resource),
    );
  }

  Future<String?> deleteResource(String id) =>
      _remove(_resources, id, (item) => item.id, () => _repository.deleteResource(id));

  Future<String?> saveHomework(HomeworkItem item) async {
    if (item.title.trim().isEmpty) return 'Գրեք վերնագիր։';
    if (subjectById(item.subjectId) == null) return 'Ընտրեք առարկա։';
    return _upsert(_homework, item, (entry) => entry.id, () => _repository.upsertHomework(item));
  }

  Future<String?> setHomeworkStatus(String id, TaskStatus status) async {
    final index = _homework.indexWhere((item) => item.id == id);
    if (index < 0) return 'Այս աշխատանքն արդեն չկա։';
    final next = _homework[index].copyWith(status: status);
    _homework[index] = next;
    notifyListeners();
    return _persist(() => _repository.upsertHomework(next));
  }

  Future<String?> deleteHomework(String id) =>
      _remove(_homework, id, (item) => item.id, () => _repository.deleteHomework(id));

  Future<String?> saveExam(ExamItem item) async {
    if (item.title.trim().isEmpty) return 'Գրեք վերնագիր։';
    if (subjectById(item.subjectId) == null) return 'Ընտրեք առարկա։';
    return _upsert(_exams, item, (entry) => entry.id, () => _repository.upsertExam(item));
  }

  Future<String?> deleteExam(String id) =>
      _remove(_exams, id, (item) => item.id, () => _repository.deleteExam(id));

  Future<String?> saveGrade(GradeItem item) async {
    if (item.title.trim().isEmpty) return 'Գրեք վերնագիր։';
    if (subjectById(item.subjectId) == null) return 'Ընտրեք առարկա։';
    if (item.maxScore <= 0) return 'Առավելագույն միավորը պետք է մեծ լինի զրոյից։';
    if (item.score < 0 || item.score > item.maxScore) {
      return 'Ստացած միավորը պետք է լինի 0-ից մինչև առավելագույնը։';
    }
    if (item.weight <= 0) return 'Կարևորությունը պետք է մեծ լինի զրոյից։';
    return _upsert(_grades, item, (entry) => entry.id, () => _repository.upsertGrade(item));
  }

  Future<String?> deleteGrade(String id) =>
      _remove(_grades, id, (item) => item.id, () => _repository.deleteGrade(id));

  void _apply(StudyData data) {
    _subjects = [...data.subjects];
    _lessons = [...data.lessons];
    _notes = [...data.notes];
    _resources = [...data.resources];
    _homework = [...data.homework];
    _exams = [...data.exams];
    _grades = [...data.grades];
    themeMode = data.themeMode;
  }

  /// Թարմացնում է ցանկը հիշողության մեջ և գրում նույն տարրը բազա։
  Future<String?> _upsert<T>(
    List<T> items,
    T item,
    String Function(T item) idOf,
    Future<void> Function() write,
  ) {
    final index = items.indexWhere((entry) => idOf(entry) == idOf(item));
    if (index >= 0) {
      items[index] = item;
    } else {
      items.add(item);
    }
    notifyListeners();
    return _persist(write);
  }

  Future<String?> _remove<T>(
    List<T> items,
    String id,
    String Function(T item) idOf,
    Future<void> Function() write,
  ) {
    items.removeWhere((item) => idOf(item) == id);
    notifyListeners();
    return _persist(write);
  }

  /// Կատարում է բազայի գրառումը. սխալի դեպքում վերադարձնում է հաղորդագրությունը։
  Future<String?> _persist(Future<void> Function() write) async {
    try {
      await write();
      return null;
    } catch (e) {
      return e is StorageException ? e.message : 'Չհաջողվեց պահել փոփոխությունը այս սարքում։';
    }
  }
}
