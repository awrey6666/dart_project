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
/// Յուրաքանչյուր սովորող ունի իր պլանը. բոլոր կարդացող և գրող մեթոդները
/// աշխատում են միայն [ownerId] հաշվի տվյալների հետ։ Յուրաքանչյուր փոփոխություն
/// (առարկա, դաս, տնային և այլն) գրվում է բազա անմիջապես՝ առանձին հարցումով։
/// Բոլոր մեթոդները սխալի դեպքում գցում են [StorageException]՝ օգտատիրոջը
/// ցույց տալու հաղորդագրությամբ։
class StudyRepository {
  StudyRepository({Directory? directory}) : _directory = directory; // ignore: prefer_initializing_formals

  static const _saveError = 'Չհաջողվեց պահել փոփոխությունը այս սարքում։';
  static const _loadError = 'Չհաջողվեց բեռնել ուսումնական պլանը։';
  static const _noOwner = 'Մուտք գործեք, որպեսզի պլանը պահվի ձեր հաշվում։';

  final Directory? _directory;
  Future<AppDatabase>? _db;

  /// Ընթացիկ պլանի տերը (մուտք գործած սովորողը)։ `null`՝ ոչ ոք։
  String? ownerId;

  Future<AppDatabase> get _database => _db ??= _open();

  Future<AppDatabase> _open() async {
    try {
      final db = await AppDatabase.open(directory: _directory);
      LegacyJsonImport(db).runOnce();
      return db;
    } catch (e) {
      _db = null; // հաջորդ անգամ նորից փորձել
      rethrow;
    }
  }

  Future<ThemeMode> loadThemeMode() async {
    try {
      return StudyDao(await _database).themeMode;
    } catch (e) {
      debugPrint('StudyRepository.loadThemeMode failed: $e');
      return ThemeMode.system;
    }
  }

  /// [owner]-ի ամբողջ պլանը։ Նոր սովորողի համար՝ դատարկ պլան։
  Future<StudyData> loadFor(String owner) async {
    try {
      return StudyDao(await _database, owner).readAll();
    } on StorageException {
      rethrow;
    } catch (e) {
      debugPrint('StudyRepository.loadFor failed: $e');
      throw StorageException(_loadError, e);
    }
  }

  /// Պահում է ընթացիկ տիրոջ ամբողջ պլանը (սկզբնական լցում)։
  Future<void> saveAll(StudyData data) => _run((dao) => dao.replaceAll(data));

  Future<void> saveThemeMode(ThemeMode mode) =>
      _run((dao) => dao.saveThemeMode(mode), needsOwner: false);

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

  Future<void> _run(void Function(StudyDao dao) body, {bool needsOwner = true}) async {
    final owner = ownerId;
    if (needsOwner && owner == null) throw const StorageException(_noOwner);
    try {
      body(StudyDao(await _database, owner));
    } on StorageException {
      rethrow;
    } catch (e) {
      debugPrint('StudyRepository write failed: $e');
      throw StorageException(_saveError, e);
    }
  }
}
