import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart' show ThemeMode;

import '../models/study_data.dart';
import 'db/app_database.dart';
import 'db/legacy_json_import.dart';
import 'db/storage_exception.dart';
import 'db/study_dao.dart';

/// Ուսումնական պլանի պահոց՝ SQL բազայի վրա (տե՛ս [AppDatabase], [StudyDao])։
///
/// Յուրաքանչյուր փոփոխություն (առարկա, դաս, տնային և այլն) գրվում է բազա
/// անմիջապես՝ առանձին հարցումով։ Բոլոր մեթոդները սխալի դեպքում գցում են
/// [StorageException]՝ օգտատիրոջը ցույց տալու հաղորդագրությամբ։
class StudyRepository {
  StudyRepository({Directory? directory}) : _directory = directory; // ignore: prefer_initializing_formals

  static const _saveError = 'Չհաջողվեց պահել փոփոխությունը այս սարքում։';

  final Directory? _directory;
  Future<StudyDao>? _dao;

  Future<StudyDao> get _studyDao => _dao ??= _openDao();

  Future<StudyDao> _openDao() async {
    try {
      final db = await AppDatabase.open(directory: _directory);
      LegacyJsonImport(db).runOnce();
      return StudyDao(db);
    } catch (e) {
      _dao = null; // հաջորդ անգամ նորից փորձել
      rethrow;
    }
  }

  /// Բոլոր տվյալները, կամ `null`, եթե բազան դեռ դատարկ է։
  Future<StudyData?> load() async {
    try {
      final dao = await _studyDao;
      return dao.hasData ? dao.readAll() : null;
    } catch (e) {
      debugPrint('StudyRepository.load failed: $e');
      return null;
    }
  }

  /// Պահում է ամբողջ պլանը (սկզբնական լցում)։
  Future<void> saveAll(StudyData data) => _run((dao) => dao.replaceAll(data));

  Future<void> saveThemeMode(ThemeMode mode) => _run((dao) => dao.saveThemeMode(mode));

  Future<void> upsertSubject(Subject subject) => _run((dao) => dao.upsertSubject(subject));
  Future<void> deleteSubject(String id) => _run((dao) => dao.deleteSubject(id));

  Future<void> upsertLesson(Lesson lesson) => _run((dao) => dao.upsertLesson(lesson));
  Future<void> deleteLesson(String id) => _run((dao) => dao.deleteLesson(id));

  Future<void> upsertNote(StudyNote note) => _run((dao) => dao.upsertNote(note));
  Future<void> deleteNote(String id) => _run((dao) => dao.deleteNote(id));

  Future<void> upsertResource(StudyResource resource) =>
      _run((dao) => dao.upsertResource(resource));
  Future<void> deleteResource(String id) => _run((dao) => dao.deleteResource(id));

  Future<void> upsertHomework(HomeworkItem item) => _run((dao) => dao.upsertHomework(item));
  Future<void> deleteHomework(String id) => _run((dao) => dao.deleteHomework(id));

  Future<void> upsertExam(ExamItem item) => _run((dao) => dao.upsertExam(item));
  Future<void> deleteExam(String id) => _run((dao) => dao.deleteExam(id));

  Future<void> upsertGrade(GradeItem item) => _run((dao) => dao.upsertGrade(item));
  Future<void> deleteGrade(String id) => _run((dao) => dao.deleteGrade(id));

  Future<void> _run(void Function(StudyDao dao) body) async {
    try {
      body(await _studyDao);
    } on StorageException {
      rethrow;
    } catch (e) {
      debugPrint('StudyRepository write failed: $e');
      throw StorageException(_saveError, e);
    }
  }
}
