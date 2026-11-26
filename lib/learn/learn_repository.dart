import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;

import '../data/db/account_dao.dart';
import '../data/db/app_database.dart';
import '../data/db/content_dao.dart';
import '../data/db/legacy_json_import.dart';
import '../data/db/profile_dao.dart';
import '../data/db/storage_exception.dart';
import 'learn_catalog.dart';
import 'learn_models.dart';
import 'question_bank.dart';

/// Բազայից բեռնված ուսումնական նյութերը։
typedef LearnContent = ({
  List<LearnSubject> subjects,
  List<Question> questions,
  bool customized,
});

/// Հաշիվների, ուսումնական նյութերի և առաջընթացի պահոց՝ SQL բազայի վրա։
///
/// Բոլոր գրող մեթոդները սխալի դեպքում գցում են [StorageException]՝
/// օգտատիրոջը ցույց տալու հաղորդագրությամբ։ Ընթերցող մեթոդները սխալի
/// դեպքում վերադարձնում են անվտանգ դատարկ արժեք։
class LearnRepository {
  LearnRepository({Directory? directory}) : _directory = directory; // ignore: prefer_initializing_formals

  final Directory? _directory;
  Future<AppDatabase>? _db;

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

  Future<void> _write(String error, void Function(AppDatabase db) body) async {
    try {
      body(await _database);
    } on StorageException {
      rethrow;
    } catch (e) {
      debugPrint('LearnRepository write failed: $e');
      throw StorageException(error, e);
    }
  }

  // ----------------------------- Հաշիվներ -----------------------------

  static const _accountsError = 'Չհաջողվեց պահել հաշիվները։';

  Future<({List<LearnAccount> accounts, String? currentId, bool adminOnly})> loadAccounts() async {
    try {
      final dao = AccountDao(await _database);
      return (
        accounts: dao.readAll(),
        currentId: dao.currentUserId,
        adminOnly: dao.adminOnly,
      );
    } catch (e) {
      debugPrint('LearnRepository.loadAccounts failed: $e');
      return (accounts: <LearnAccount>[], currentId: null, adminOnly: false);
    }
  }

  /// Փոխարինում է ամբողջ ցանկը։ Ընթացիկ փոփոխությունների համար նախընտրելի են
  /// [addAccount], [setCurrentUser] և [setAdminOnly]։
  Future<void> saveAccounts(
    List<LearnAccount> accounts,
    String? currentId, {
    bool adminOnly = false,
  }) => _write(
    _accountsError,
    (db) => AccountDao(db).replaceAll(accounts, currentId: currentId, adminOnly: adminOnly),
  );

  Future<void> addAccount(LearnAccount account) =>
      _write(_accountsError, (db) => AccountDao(db).upsert(account));

  /// Գրանցում՝ հաշիվը, նրա առաջընթացը և «ով է մուտք գործած» նշումը մեկ
  /// տրանզակցիայով, որ ձախողման դեպքում կիսատ հաշիվ չմնա։
  Future<void> createAccount(LearnAccount account, LearnProfile profile) => _write(
    _accountsError,
    (db) => db.transaction(() {
      AccountDao(db).upsert(account);
      ProfileDao(db).write(profile);
      AccountDao(db).setCurrentUser(account.id);
    }),
  );

  /// Հիշում է, թե ով է մուտք գործած (`null`՝ ոչ ոք)։
  Future<void> setCurrentUser(String? id) =>
      _write(_accountsError, (db) => AccountDao(db).setCurrentUser(id));

  Future<void> setAdminOnly(bool value) =>
      _write(_accountsError, (db) => AccountDao(db).setAdminOnly(value));

  // ----------------------------- Նյութեր -----------------------------

  static const _contentError = 'Չհաջողվեց պահել ուսումնական նյութերը։';

  /// Ընթացիկ նյութերը բազայից։ Եթե ադմինը դեռ ոչինչ չի փոխել, աղյուսակները
  /// նախ թարմացվում են ներկառուցված կատալոգից (նոր տարբերակի նյութերը
  /// այդպես հասնում են օգտատիրոջը)։ `null`՝ բազան անհասանելի է։
  Future<LearnContent?> loadContent() async {
    try {
      final dao = ContentDao(await _database);
      if (!dao.customized) {
        dao.replaceAll(builtinSubjects, QuestionBank.all, customized: false);
      }
      final data = dao.readAll();
      return (subjects: data.subjects, questions: data.questions, customized: dao.customized);
    } catch (e) {
      debugPrint('LearnRepository.loadContent failed: $e');
      return null;
    }
  }

  /// `true`, եթե ադմինը փոխել է նյութերը։
  Future<bool> hasCustomContent() async {
    try {
      return ContentDao(await _database).customized;
    } catch (_) {
      return false;
    }
  }

  /// Վերադարձնում է ներկառուցված կատալոգը՝ ջնջելով ադմինի բոլոր փոփոխությունները։
  Future<void> resetContent() => _write(
    'Չհաջողվեց վերականգնել նյութերը։',
    (db) => ContentDao(db).replaceAll(builtinSubjects, QuestionBank.all, customized: false),
  );

  Future<void> upsertSubject(LearnSubject subject) =>
      _write(_contentError, (db) => ContentDao(db).upsertSubject(subject));

  Future<void> deleteSubject(String id) =>
      _write(_contentError, (db) => ContentDao(db).deleteSubject(id));

  Future<void> upsertTopic(Topic topic) =>
      _write(_contentError, (db) => ContentDao(db).upsertTopic(topic));

  Future<void> deleteTopic(String id) =>
      _write(_contentError, (db) => ContentDao(db).deleteTopic(id));

  Future<void> reorderTopics(String subjectId, List<String> orderedIds) =>
      _write(_contentError, (db) => ContentDao(db).reorderTopics(subjectId, orderedIds));

  Future<void> upsertQuestion(Question question) =>
      _write(_contentError, (db) => ContentDao(db).upsertQuestion(question));

  Future<void> deleteQuestion(String id) =>
      _write(_contentError, (db) => ContentDao(db).deleteQuestion(id));

  // ----------------------------- Առաջընթաց -----------------------------

  Future<LearnProfile> loadProfile(String userId) async {
    try {
      return ProfileDao(await _database).read(userId) ?? LearnProfile(userId: userId);
    } catch (e) {
      debugPrint('LearnRepository.loadProfile failed: $e');
      return LearnProfile(userId: userId);
    }
  }

  Future<void> saveProfile(LearnProfile profile) =>
      _write('Չհաջողվեց պահել առաջընթացը։', (db) => ProfileDao(db).write(profile));
}
